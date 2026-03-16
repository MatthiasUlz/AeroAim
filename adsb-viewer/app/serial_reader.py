import serial
import serial.tools.list_ports
import asyncio
from app.websocket_manager import manager

BAUDRATE = 2_000_000

def get_first_port():
    ports = list(serial.tools.list_ports.comports())
    return ports[0].device if ports else None

async def handle_serial_data(ser):
    while True:
        data = await asyncio.to_thread(ser.readline)
        raw_string = data.decode('ascii', errors='ignore').strip()

        if raw_string:
            await manager.broadcast({
                "icao": "TEST01",
                "lat": 47.0707,
                "lon": 15.4395,
                "call": raw_string[:8]
            })

async def read_serial():
    while True:
        port = get_first_port()
        
        if not port:
            print("Kein Port gefunden. Erneuter Versuch in 3s...")
            await asyncio.sleep(3)
            continue

        try:
            with serial.Serial(port, BAUDRATE, timeout=0.1) as ser:
                print(f"Verbunden mit {port}")
                await handle_serial_data(ser)
        except serial.SerialException as e:
            print(f"Verbindungsfehler auf {port}: {e}")
            await asyncio.sleep(2)