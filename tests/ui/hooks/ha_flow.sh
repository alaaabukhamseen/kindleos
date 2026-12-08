# Starts a pretend Home Assistant (tests/fake_ha.py) that only answers to the right token.
pre() {
    HADIR=$(mktemp -d)
    export KINDLEOS_HA_PORT=18123 KINDLEOS_HA_TOKEN=testtoken-0123456789abcdef KINDLEOS_HA_LOG="$HADIR/ha.log"
    python3 -I "$HERE/../fake_ha.py" "$KINDLEOS_HA_TOKEN" $KINDLEOS_HA_PORT "$KINDLEOS_HA_LOG" >"$HADIR/ha.out" 2>&1 &
    HA_PID=$!
    for __ in $(seq 1 40); do grep -q READY "$KINDLEOS_HA_LOG" 2>/dev/null && break; sleep 0.1; done
}
post() {
    kill "$HA_PID" 2>/dev/null
    cp "$KINDLEOS_HA_LOG" "$OUT/ha.log" 2>/dev/null
    rm -rf "$HADIR"
}
