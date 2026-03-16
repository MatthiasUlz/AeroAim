from contextlib import asynccontextmanager
from fastapi import FastAPI, WebSocket, WebSocketDisconnect
from fastapi.staticfiles import StaticFiles
from fastapi.responses import FileResponse
from app.websocket_manager import manager
from app.serial_reader import read_serial
import asyncio

@asynccontextmanager
async def lifespan(app: FastAPI):
    # Startet den Serial-Reader im Hintergrund beim Serverstart
    task = asyncio.create_task(read_serial())
    yield
    # Beendet den Task sauber beim Herunterfahren des Servers
    task.cancel()

app = FastAPI(lifespan=lifespan)

app.mount("/static", StaticFiles(directory="static"), name="static")

@app.get("/")
async def root():
    return FileResponse("static/index.html")

@app.websocket("/ws")
async def websocket_endpoint(websocket: WebSocket):
    await manager.connect(websocket)
    try:
        while True:
            await websocket.receive_text()
    except WebSocketDisconnect:
        manager.disconnect(websocket)