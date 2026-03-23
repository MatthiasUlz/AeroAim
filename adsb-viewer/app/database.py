import sqlite3
import urllib.request
import json
import asyncio

DB_PATH = "icao_meta.db"

def init_db():
    with sqlite3.connect(DB_PATH) as conn:
        conn.execute("""
            CREATE TABLE IF NOT EXISTS aircraft (
                icao TEXT PRIMARY KEY,
                registration TEXT,
                typecode TEXT,
                operator TEXT
            )
        """)

def get_metadata(icao: str) -> dict | None:
    with sqlite3.connect(DB_PATH) as conn:
        cur = conn.execute("SELECT registration, typecode, operator FROM aircraft WHERE icao = ?", (icao,))
        row = cur.fetchone()
        if row:
            return {"registration": row[0], "typecode": row[1], "operator": row[2]}
    return None

def _fetch_api_sync(icao: str):
    url = f"https://hexdb.io/api/v1/aircraft/{icao}"
    try:
        req = urllib.request.Request(url, headers={'User-Agent': 'AeroAim/1.0'})
        with urllib.request.urlopen(req, timeout=3) as response:
            if response.status == 200:
                data = json.loads(response.read().decode())
                reg = data.get("Registration", "")
                tc = data.get("Type", "")
                op = data.get("OperatorFlagCode", "")
                
                with sqlite3.connect(DB_PATH) as conn:
                    conn.execute(
                        "INSERT OR REPLACE INTO aircraft (icao, registration, typecode, operator) VALUES (?, ?, ?, ?)",
                        (icao, reg, tc, op)
                    )
    except Exception as e:
        print(f"API Lookup fehlgeschlagen fuer {icao}: {e}")
        # Dummy-Eintrag erstellen, um ständige Neuabfragen bei unbekannten Codes zu verhindern
        with sqlite3.connect(DB_PATH) as conn:
            conn.execute(
                "INSERT OR IGNORE INTO aircraft (icao, registration, typecode, operator) VALUES (?, ?, ?, ?)",
                (icao, "N/A", "N/A", "N/A")
            )

async def fetch_and_store(icao: str):
    await asyncio.to_thread(_fetch_api_sync, icao)

# Initialisiert die Tabelle beim Import
init_db()