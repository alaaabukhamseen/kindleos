#!/usr/bin/env python3
"""A pretend Android TV for testing the KindleOS remote. It speaks the same two protocols (pairing and remote) over TLS,
written separately from the Kindle code, straight from the protocol's .proto files, so a mistake would show up here.

  fake_tv.py --cert srv.pem --key srv.key --client-cert cli.pem --pair-port 16467 --api-port 16466 --log tv.log

It writes what it sees to the log, one line each: READY, CODE=xxxxxx, PAIRED, KEY <code> <direction>, PONG <n>, CLOSED ...
Needs the `cryptography` package (only for this test tool).
"""
import argparse
import hashlib
import socketserver
import ssl
import sys
import threading
import time

from cryptography import x509


# ---- protobuf, by hand ----
def varint(n):
    out = bytearray()
    while n >= 128:
        out.append(n % 128 + 128)
        n //= 128
    out.append(n)
    return bytes(out)


def read_varint(b, pos):
    value, shift = 0, 0
    while True:
        byte = b[pos]
        pos += 1
        value |= (byte & 0x7F) << shift
        if byte < 128:
            return value, pos
        shift += 7


def fvar(num, v):
    return varint(num << 3) + varint(v)


def fbytes(num, data):
    if isinstance(data, str):
        data = data.encode()
    return varint(num << 3 | 2) + varint(len(data)) + data


def decode(b):
    fields, pos = {}, 0
    while pos < len(b):
        key, pos = read_varint(b, pos)
        num, wire = key >> 3, key & 7
        if wire == 0:
            v, pos = read_varint(b, pos)
        elif wire == 2:
            n, pos = read_varint(b, pos)
            v, pos = b[pos:pos + n], pos + n
        else:
            raise ValueError("wire type %d" % wire)
        fields.setdefault(num, []).append(v)
    return fields


def read_frame(sock):
    length, shift = 0, 0
    while True:
        c = sock.recv(1)
        if not c:
            return None
        length |= (c[0] & 0x7F) << shift
        if c[0] < 128:
            break
        shift += 7
    data = b""
    while len(data) < length:
        chunk = sock.recv(length - len(data))
        if not chunk:
            return None
        data += chunk
    return data


def send_frame(sock, msg):
    sock.sendall(varint(len(msg)) + msg)


def rsa_bytes(cert_der):
    n = x509.load_der_x509_certificate(cert_der).public_key().public_numbers()
    return bytes.fromhex("%X" % n.n), bytes.fromhex("0%X" % n.e)


# ---- the TV ----
class TV:
    def __init__(self, args):
        self.args = args
        self.log_lock = threading.Lock()
        self.paired = set()
        self.server_der = ssl.PEM_cert_to_DER_cert(open(args.cert).read())
        self.tail = bytes.fromhex(args.code_tail)

    def log(self, line):
        with self.log_lock:
            with open(self.args.log, "a") as f:
                f.write(line + "\n")

    def context(self):
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.load_cert_chain(self.args.cert, self.args.key)
        ctx.verify_mode = ssl.CERT_REQUIRED
        ctx.load_verify_locations(self.args.client_cert)
        return ctx

    def secret_for(self, client_der):
        cn, ce = rsa_bytes(client_der)
        sn, se = rsa_bytes(self.server_der)
        return hashlib.sha256(cn + ce + sn + se + self.tail).digest()

    # --- pairing (port 6467 on a real TV)
    def pairing(self, sock):
        client_der = sock.getpeercert(True)
        outer = lambda body: fvar(1, 2) + fvar(2, 200) + body
        msg = decode(read_frame(sock))
        assert 10 in msg, "expected pairing_request"
        req = decode(msg[10][0])
        assert req[1][0] == b"atvremote", "service name"
        self.log("PAIRING client=%s" % req[2][0].decode())
        send_frame(sock, outer(fbytes(11, fbytes(1, "FakeTV"))))
        msg = decode(read_frame(sock))
        assert 20 in msg, "expected options"
        opts = decode(msg[20][0])
        enc = decode(opts[1][0])
        assert enc[1][0] == 3 and enc[2][0] == 6, "hex, 6 symbols"
        assert opts[3][0] == 1, "role input"
        send_frame(sock, outer(fbytes(20, fbytes(2, fvar(1, 3) + fvar(2, 6)) + fvar(3, 2))))
        msg = decode(read_frame(sock))
        assert 30 in msg, "expected configuration"
        conf = decode(msg[30][0])
        assert decode(conf[1][0])[1][0] == 3 and conf[2][0] == 1
        send_frame(sock, outer(fbytes(31, b"")))
        secret = self.secret_for(client_der)
        code = "%02X%s" % (secret[0], self.tail.hex().upper())
        self.log("CODE=" + code)
        while True:
            raw = read_frame(sock)
            if raw is None:
                self.log("CLOSED pairing")
                return
            msg = decode(raw)
            if 40 not in msg:
                continue
            got = decode(msg[40][0])[1][0]
            if got == secret:
                self.paired.add(client_der)
                self.log("PAIRED")
                send_frame(sock, outer(fbytes(41, fbytes(1, got))))
            else:
                self.log("BAD_SECRET")
                send_frame(sock, fvar(1, 2) + fvar(2, 402))
            return

    # --- remote (port 6466)
    def remote(self, sock):
        client_der = sock.getpeercert(True)
        if client_der not in self.paired:
            self.log("REFUSED unpaired client")
            return
        features = 1 + 2 + 4 + 32 + 64 + 512
        info = fbytes(1, "FakeTV") + fbytes(2, "Test") + fbytes(5, "fake.tv") + fbytes(6, "9.9")
        send_frame(sock, fbytes(1, fvar(1, features) + fbytes(2, info)))
        msg = decode(read_frame(sock))
        assert 1 in msg, "expected remote_configure"
        conf = decode(msg[1][0])
        self.log("CONFIGURE features=%d" % conf[1][0])
        send_frame(sock, fbytes(2, fvar(1, 622)))
        msg = decode(read_frame(sock))
        assert 2 in msg, "expected remote_set_active"
        self.log("ACTIVE %d" % decode(msg[2][0])[1][0])
        send_frame(sock, fbytes(40, fvar(1, 1)))
        send_frame(sock, fbytes(50, fbytes(3, "player") + fvar(6, 100) + fvar(7, 25)))  # a volume message the client must ignore
        self.log("STARTED")
        send_frame(sock, fbytes(8, fvar(1, 7)))  # ping
        sock.settimeout(self.args.idle)
        while True:
            try:
                raw = read_frame(sock)
            except (socket_timeout, ssl.SSLError):
                self.log("IDLE")
                return
            if raw is None:
                self.log("CLOSED remote")
                return
            msg = decode(raw)
            if 10 in msg:
                key = decode(msg[10][0])
                self.log("KEY %d %d" % (key.get(1, [0])[0], key.get(2, [0])[0]))
            elif 9 in msg:
                body = decode(msg[9][0])
                self.log("PONG %d" % body.get(1, [0])[0])
            else:
                self.log("OTHER %s" % sorted(msg))


socket_timeout = TimeoutError


def serve(tv, port, handler):
    ctx = tv.context()

    class H(socketserver.BaseRequestHandler):
        def handle(self):
            try:
                with ctx.wrap_socket(self.request, server_side=True) as s:
                    handler(s)
            except Exception as e:  # a failed handshake or a wrong message: say so, keep serving
                tv.log("ERROR %s: %s" % (type(e).__name__, e))

    class S(socketserver.ThreadingTCPServer):
        allow_reuse_address = True
        daemon_threads = True

    server = S(("127.0.0.1", port), H)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--cert", required=True)
    p.add_argument("--key", required=True)
    p.add_argument("--client-cert", required=True)
    p.add_argument("--pair-port", type=int, required=True)
    p.add_argument("--api-port", type=int, required=True)
    p.add_argument("--log", required=True)
    p.add_argument("--code-tail", default="BEEF")
    p.add_argument("--idle", type=float, default=30)
    args = p.parse_args()
    tv = TV(args)
    serve(tv, args.pair_port, tv.pairing)
    serve(tv, args.api_port, tv.remote)
    tv.log("READY")
    while True:
        time.sleep(1)


if __name__ == "__main__":
    main()
