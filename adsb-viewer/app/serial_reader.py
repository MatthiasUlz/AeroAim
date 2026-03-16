import serial
import asyncio
from app.websocket_manager import manager

COM_PORT = "COM3"
BAUDRATE = 115200

async def read_serial():
    with serial.Serial(COM_PORT, BAUDRATE, timeout=0.1) as ser:
        print(f"Verbunden mit {COM_PORT}")
        while True:
            data = await asyncio.to_thread(ser.readline)
            raw_string = data.decode('ascii', errors='ignore').strip()

            if not raw_string:
                continue

            await manager.broadcast({
                "icao": "TEST01",
                "lat": 47.0707,
                "lon": 15.4395,
                "call": raw_string[:8]
            })