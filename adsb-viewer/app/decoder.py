import pyModeS as pms
import time

class ADSBDecoder:
    def __init__(self):
        self.aircraft = {}
        self.ref_lat = 47.0707
        self.ref_lon = 15.4395

    def set_location(self, lat: float, lon: float):
        self.ref_lat = lat
        self.ref_lon = lon

    def _is_valid(self, msg: str) -> bool:
        if len(msg) not in (14, 28): return False
        if pms.df(msg) != 17: return False
        return bool(pms.icao(msg))

    def _get_aircraft(self, icao: str) -> dict:
        if icao not in self.aircraft:
            self.aircraft[icao] = {"icao": icao, 
                                   "call": icao, 
                                   "lat": None, 
                                   "lon": None, 
                                   "t0": None, 
                                   "t1": None, 
                                   "alt": None,
                                   "msg0": None, 
                                   "msg1": None, 
                                   "heading": None, 
                                   "speed": None, 
                                   "last_seen": time.time()}
        return self.aircraft[icao]

    def _update_callsign(self, ac: dict, msg: str) -> bool:
        ac["call"] = pms.adsb.callsign(msg).strip('_')
        return True

    def _store_position_msg(self, ac: dict, msg: str):
        if pms.adsb.oe_flag(msg) == 0:
            ac["msg0"], ac["t0"] = msg, time.time()
        else:
            ac["msg1"], ac["t1"] = msg, time.time()

    def _calc_position(self, ac: dict) -> bool:
        if not (ac["msg0"] and ac["msg1"] and abs(ac["t0"] - ac["t1"]) < 10):
            return False
        pos = pms.adsb.position(ac["msg0"], ac["msg1"], ac["t0"], ac["t1"], self.ref_lat, self.ref_lon)
        if pos:
            ac["lat"], ac["lon"] = pos
            return True
        return False

    def _update_position(self, ac: dict, msg: str) -> bool:
        self._store_position_msg(ac, msg)
        return self._calc_position(ac)

    def _update_velocity(self, ac: dict, msg: str) -> bool:
        vel = pms.adsb.velocity(msg)
        if vel and len(vel) >= 2:
            ac["speed"] = vel[0]
            ac["heading"] = vel[1]
            return True
        return False
    
    def _update_altitude(self, ac: dict, msg: str):
        # Extrahiert die Hoehe in Fuss (ft)
        alt = pms.adsb.altitude(msg)
        if alt is not None:
            ac["alt"] = alt

    def _handle_message(self, ac: dict, msg: str) -> bool:
        tc = pms.typecode(msg)
        ac["last_seen"] = time.time()
        if 1 <= tc <= 4:
            return self._update_callsign(ac, msg)
        if 9 <= tc <= 18:
            self._update_altitude(ac, msg)
            return self._update_position(ac, msg)
        if tc == 19:
            return self._update_velocity(ac, msg)
        return False

    def _format_result(self, ac: dict, updated: bool) -> dict | None:
        if updated and ac["lat"] and ac["lon"]:
            return {"icao": ac["icao"], 
                    "lat": ac["lat"], 
                    "lon": ac["lon"], 
                    "call": ac["call"], 
                    "heading": ac["heading"], 
                    "speed": ac["speed"],
                    "alt": ac["alt"]}
        return None

    def process(self, msg: str) -> dict | None:
        try:
            if not self._is_valid(msg): return None
            ac = self._get_aircraft(pms.icao(msg))
            updated = self._handle_message(ac, msg)
            return self._format_result(ac, updated)
        except Exception:
            return None
        
    def remove_stale(self, timeout: int = 60) -> list[str]:
        now = time.time()
        stale = [icao for icao, ac in self.aircraft.items() if now - ac["last_seen"] > timeout]
        for icao in stale:
            del self.aircraft[icao]
        return stale

decoder = ADSBDecoder()