from contextlib import asynccontextmanager
from fastapi import FastAPI, WebSocket, WebSocketDisconnect
from fastapi.staticfiles import StaticFiles
from fastapi.responses import FileResponse
from pydantic import BaseModel
from app.websocket_manager import manager
from app.serial_reader import read_serial
from app.decoder import decoder
import asyncio

class LocationUpdate(BaseModel):
    lat: float
    lon: float

async def cleanup_task():
    while True:
        await asyncio.sleep(10)
        for icao in decoder.remove_stale(timeout=60):
            await manager.broadcast({"icao": icao, "action": "delete"})

@asynccontextmanager
async def lifespan(app: FastAPI):
    # Startet den Serial-Reader im Hintergrund beim Serverstart
    serialTask = asyncio.create_task(read_serial())
    cleanTask = asyncio.create_task(cleanup_task())
    yield
    # Beendet den Task sauber beim Herunterfahren des Servers
    serialTask.cancel()
    cleanTask.cancel()

app = FastAPI(lifespan=lifespan)

app.mount("/static", StaticFiles(directory="static"), name="static")

@app.get("/")
async def root():
    return FileResponse("static/index.html")

@app.post("/api/location")
async def update_location(loc: LocationUpdate):
    decoder.set_location(loc.lat, loc.lon)
    return {"status": "success"}

@app.websocket("/ws")
async def websocket_endpoint(websocket: WebSocket):
    await manager.connect(websocket)
    try:
        while True:
            await websocket.receive_text()
    except WebSocketDisconnect:
        manager.disconnect(websocket)