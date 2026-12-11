"""A pretend website that cuts a big download short, then lets the Kindle ask for the rest (Range)."""
import sys, hashlib, time
from http.server import BaseHTTPRequestHandler, HTTPServer
PORT, MODE = int(sys.argv[1]), sys.argv[2]   # MODE: cut (drop connection at 40%, again at 70%), whole (ignores Range),
# pieces (/piece/N serves a third of the file and drops the first try; /bad answers 400; logs any login it gets)
DATA = bytes((i * 31 + 7) % 256 for i in range(3_000_000))
cuts = {"n": 0}
class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def do_GET(self):
        if MODE == "slow":  # sends the file slowly (about 1 MB/s), Range supported: time to press Cancel
            rng = self.headers.get("Range")
            start = int(rng.split("=")[1].split("-")[0]) if rng else 0
            body = DATA[start:]
            self.send_response(206 if start else 200)
            if start: self.send_header("Content-Range", "bytes %d-%d/%d" % (start, len(DATA) - 1, len(DATA)))
            self.send_header("Content-Length", str(len(body))); self.end_headers()
            try:
                for i in range(0, len(body), 32768):
                    self.wfile.write(body[i:i + 32768]); self.wfile.flush(); time.sleep(0.03)
            except (BrokenPipeError, ConnectionResetError):
                pass
            return
        if MODE == "pieces":
            return self.pieces()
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
    def pieces(self):
        if self.headers.get("Authorization"):
            sys.stderr.write("LOGIN SENT TO " + self.path + "\n"); sys.stderr.flush()
        if self.path.startswith("/bad"):
            body = b"token expired"
            self.send_response(400); self.send_header("Content-Length", str(len(body))); self.end_headers()
            self.wfile.write(body); return
        if self.path.startswith("/piece/"):
            n = int(self.path.split("/")[2])
            data = DATA[n * 1_000_000:(n + 1) * 1_000_000]
        else:
            data = DATA  # the website's own address
        rng = self.headers.get("Range")
        start = int(rng.split("=")[1].split("-")[0]) if rng else 0
        body = data[start:]
        self.send_response(206 if start else 200)
        if start: self.send_header("Content-Range", "bytes %d-%d/%d" % (start, len(data) - 1, len(data)))
        self.send_header("Content-Length", str(len(body))); self.end_headers()
        if self.path.startswith("/piece/1") and cuts["n"] < 1:
            cuts["n"] += 1
            self.wfile.write(body[:300_000]); self.wfile.flush()
            self.close_connection = True
            self.connection.close()
            return
        self.wfile.write(body)
print("READY", hashlib.sha256(DATA).hexdigest(), flush=True)
HTTPServer(("127.0.0.1", PORT), H).serve_forever()
