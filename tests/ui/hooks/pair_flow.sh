# A shared (open) website with no password, for the pairing test. Needs the website repo and node.
SITE_DIR=$("$HERE/../find_site.sh")
[ -n "$SITE_DIR" ] || { echo "website repo not found (set KINDLEOS_SITE_DIR)"; exit 1; }
pre() {
    OPEN_DATA=$(mktemp -d)
    KINDLEOS_DATA="$OPEN_DATA" KINDLEOS_OPEN=1 PORT=3058 node "$SITE_DIR/dev-server.js" > "$OPEN_DATA/server.log" 2>&1 &
    OPEN_PID=$!
    for i in $(seq 1 50); do curl -s -o /dev/null http://127.0.0.1:3058/ && break; sleep 0.1; done
    export KINDLEOS_OPEN_SITE=http://127.0.0.1:3058 KINDLEOS_OPEN_DATA="$OPEN_DATA"
}
post() {
    kill "$OPEN_PID" 2>/dev/null
    rm -rf "$OPEN_DATA"
}
