# Starts the pretend TV (tests/fake_tv.py) with fresh certificates. Needs openssl, python3 and python's `cryptography`.
pre() {
    TVDIR=$(mktemp -d)
    export KINDLEOS_TV_DIR=$TVDIR KINDLEOS_TV_PAIR_PORT=16467 KINDLEOS_TV_API_PORT=16466
    if ! command -v openssl >/dev/null 2>&1 || ! python3 -c "import cryptography" >/dev/null 2>&1; then
        export KINDLEOS_TV_SKIP=1; echo "tv_flow: skipped (needs openssl and python3 with cryptography)"; return 0
    fi
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$TVDIR/srv.key" -out "$TVDIR/srv.pem" -days 2 -subj "/CN=faketv" >/dev/null 2>&1
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$TVDIR/cli.key" -out "$TVDIR/cli.pem" -days 2 -subj "/CN=kindleos" >/dev/null 2>&1
    chmod 600 "$TVDIR"/*.key
    python3 -I "$HERE/../fake_tv.py" --cert "$TVDIR/srv.pem" --key "$TVDIR/srv.key" --client-cert "$TVDIR/cli.pem" \
        --pair-port $KINDLEOS_TV_PAIR_PORT --api-port $KINDLEOS_TV_API_PORT --log "$TVDIR/tv.log" >"$TVDIR/tv.out" 2>&1 &
    TV_PID=$!
    for __ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do grep -q READY "$TVDIR/tv.log" 2>/dev/null && break; sleep 0.25; done
}
post() {
    kill "$TV_PID" 2>/dev/null
    if [ -z "${KINDLEOS_TV_SKIP:-}" ]; then cp "$TVDIR/tv.log" "$OUT/tv.log" 2>/dev/null; cp "$TVDIR/tv.out" "$OUT/tv.out" 2>/dev/null; fi
    rm -rf "$TVDIR"
}
