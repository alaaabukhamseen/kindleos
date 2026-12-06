# Sourced by run_ui_test.sh: the real website code, a fake GitHub (no internet needed) and a COPY of the plugin (an update replaces the plugin folder,
# so it must never be the symlink to the source tree).
COPY_PLUGIN=1
SITE_DIR=$("$HERE/../find_site.sh")
[ -n "$SITE_DIR" ] || { echo "website repo not found (set KINDLEOS_SITE_DIR)"; exit 1; }
ADMIN_PW=test-password-123
DEVICE_PW=kindle-only-123

pre() {
    SITE_DATA=$(mktemp -d)
    KEYDIR=$(mktemp -d)
    export KINDLEOS_KEY_FILE="$KEYDIR/update.key"
    python3 -I "$HERE/../../tools/sign_update.py" --ensure-key >/dev/null
    KINDLEOS_DATA="$SITE_DATA" LIBRARY_PASSWORD=$ADMIN_PW LIBRARY_DEVICE_PASSWORD=$DEVICE_PW PORT=3057 LOG_REQUESTS=1 \
        node "$SITE_DIR/dev-server.js" > "$SITE_DATA/server.log" 2>&1 &
    SITE_PID=$!
    GH_DIR=$(mktemp -d); GH_LOG="$GH_DIR.log"; : > "$GH_LOG"
    node "$HERE/mock_github.js" 3058 "$GH_DIR" "$GH_LOG" &
    GH_PID=$!
    for i in $(seq 1 50); do curl -s -o /dev/null http://127.0.0.1:3057/ && curl -s -o /dev/null http://127.0.0.1:3058/x; [ $? = 0 ] && break; sleep 0.1; done
    rm -f /tmp/kindleos_update_probe
    export KINDLEOS_SITE=http://127.0.0.1:3057 KINDLEOS_SITE_DATA="$SITE_DATA" KINDLEOS_DEVICE_PW=$DEVICE_PW \
           KINDLEOS_TEST_KEY_FILE="$KINDLEOS_KEY_FILE" KINDLEOS_PLUGIN_SRC="$HERE/../../kindleos.koplugin" \
           KINDLEOS_PUBLISH="$HERE/make_test_update.py" \
           KINDLEOS_UPDATE_API=http://127.0.0.1:3058 KINDLEOS_GH_DIR="$GH_DIR" KINDLEOS_GH_LOG="$GH_LOG"
}

post() {
    kill "$SITE_PID" "$GH_PID" 2>/dev/null
    [ -n "${KEEP_SITE_DATA:-}" ] || rm -rf "$SITE_DATA" "$KEYDIR" "$GH_DIR" "$GH_LOG"
}
