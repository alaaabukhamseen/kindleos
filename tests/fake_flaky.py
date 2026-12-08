"""A pretend website that cuts a big download short, then lets the Kindle ask for the rest (Range)."""
import sys, hashlib
from http.server import BaseHTTPRequestHandler, HTTPServer
PORT, MODE = int(sys.argv[1]), sys.argv[2]   # MODE: cut (drop connection at 40%, again at 70%), whole (ignores Range)
DATA = bytes((i * 31 + 7) % 256 for i in range(3_000_000))
cuts = {"n": 0}
class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def do_GET(self):
        rng = self.headers.get("Range")
        start = int(rng.split("=")[1].split("-")[0]) if rng and MODE == "cut" else 0
        body = DATA[start:]
        self.send_response(206 if start else 200)
        if start: self.send_header("Content-Range", "bytes %d-%d/%d" % (start, len(DATA) - 1, len(DATA)))
        self.send_header("Content-Length", str(len(body))); self.end_headers()
        if MODE == "cut" and cuts["n"] < 2:
            frac = 0.4 if cuts["n"] == 0 else 0.5
            cuts["n"] += 1
            self.wfile.write(body[: int(len(body) * frac)]); self.wfile.flush()
            self.close_connection = True
            self.connection.close()
            return
        self.wfile.write(body)
print("READY", hashlib.sha256(DATA).hexdigest(), flush=True)
HTTPServer(("127.0.0.1", PORT), H).serve_forever()
