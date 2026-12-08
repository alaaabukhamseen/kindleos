"""Pretend Home Assistant for the Smart home test: checks the Bearer token, serves /api/states and runs services."""
import json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer

TOKEN, PORT, LOG = sys.argv[1], int(sys.argv[2]), sys.argv[3]
STATES = {
    "light.kitchen": {"state": "off", "attributes": {"friendly_name": "Kitchen light"}},
    "light.bedroom": {"state": "on", "attributes": {"friendly_name": "Bedroom light"}},
    "switch.fan": {"state": "off", "attributes": {"friendly_name": "Desk fan"}},
    "lock.door": {"state": "locked", "attributes": {"friendly_name": "Front door"}},
    "scene.movie": {"state": "scening", "attributes": {"friendly_name": "Movie time"}},
    "sensor.temp": {"state": "21.5", "attributes": {"friendly_name": "Living room", "unit_of_measurement": "°C"}},
    "camera.porch": {"state": "idle", "attributes": {"friendly_name": "Porch camera"}},
}

def log(line):
    with open(LOG, "a") as f: f.write(line + "\n")

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def send(self, code, obj=None):
        body = json.dumps(obj).encode() if obj is not None else b""
        self.send_response(code); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def authed(self):
        if self.headers.get("Authorization") != "Bearer " + TOKEN:
            log("REFUSED " + self.path); self.send(401, {"message": "401: Unauthorized"}); return False
        return True
    def do_GET(self):
        if not self.authed(): return
        if self.path == "/api/states":
            return self.send(200, [dict(entity_id=k, **v) for k, v in STATES.items()])
        if self.path.startswith("/api/states/"):
            k = self.path[len("/api/states/"):]
            return self.send(200, dict(entity_id=k, **STATES[k])) if k in STATES else self.send(404, {})
        self.send(404, {})
    def do_POST(self):
        if not self.authed(): return
        n = int(self.headers.get("Content-Length") or 0)
        body = json.loads(self.rfile.read(n) or b"{}")
        if self.path.startswith("/api/services/"):
            svc, eid = self.path[len("/api/services/"):], body.get("entity_id")
            log("CALL %s %s" % (svc, eid))
            if eid in STATES:
                s = STATES[eid]
                if svc in ("homeassistant/toggle", "cover/toggle"): s["state"] = "off" if s["state"] == "on" else "on"
                elif svc == "lock/unlock": s["state"] = "unlocked"
                elif svc == "lock/lock": s["state"] = "locked"
            return self.send(200, [])
        self.send(404, {})

log("READY")
HTTPServer(("127.0.0.1", PORT), H).serve_forever()
