import serial
import serial.tools.list_ports
import asyncio
from app.websocket_manager import manager
from app.decoder import decoder

BAUDRATE = 2_000_000

class BeastParser:
    def __init__(self):
        self.buffer = bytearray()

    def add_chunk(self, chunk: bytes):
        if chunk:
            self.buffer.extend(chunk)

    def _get_len(self, mtype: int) -> int:
        return 16 if mtype == 0x32 else 23 if mtype == 0x33 else 11 if mtype == 0x31 else 0

    def _get_end(self, start: int, length: int) -> int:
        end = start + length
        return end + self.buffer[start+2:end].count(b'\x1a\x1a')

    def _parse_packet(self, start: int) -> str | None:
        mtype, length = self.buffer[start + 1], self._get_len(self.buffer[start + 1])
        if length == 0:
            del self.buffer[:start + 1]
            return None
        end = self._get_end(start, length)
        if end > len(self.buffer): return "INCOMPLETE"
        packet = self.buffer[start:end].replace(b'\x1a\x1a', b'\x1a')
        del self.buffer[:end]
        return packet[9:].hex().upper() if len(packet) == length and mtype in (0x32, 0x33) else None

    def extract_messages(self) -> list[str]:
        msgs = []
        while b'\x1a' in self.buffer:
            start = self.buffer.find(b'\x1a')
            if start + 1 >= len(self.buffer): break
            msg = self._parse_packet(start)
            if msg == "INCOMPLETE": break
            if msg: msgs.append(msg)
        return msgs

def get_first_port():
    ports = list(serial.tools.list_ports.comports())
    return ports[0].device if ports else None

async def _process_stream(ser: serial.Serial, parser: BeastParser):
    chunk = await asyncio.to_thread(ser.read, 1024)
    parser.add_chunk(chunk)
    for hex_msg in parser.extract_messages():
        data = decoder.process(hex_msg)
        if data:
            await manager.broadcast(data)

async def handle_serial_data(ser):
    parser = BeastParser()
    while True:
        await _process_stream(ser, parser)

async def _connect_and_read(port: str):
    try:
        with serial.Serial(port, BAUDRATE, timeout=0.1) as ser:
            print(f"Verbunden mit {port}")
            await handle_serial_data(ser)
    except serial.SerialException as e:
        print(f"Verbindungsfehler auf {port}: {e}")
        await asyncio.sleep(2)

async def read_serial():
    while True:
        port = get_first_port()
        if not port:
            print("Kein Port gefunden. Erneuter Versuch in 3s...")
            await asyncio.sleep(3)
            continue
        await _connect_and_read(port)