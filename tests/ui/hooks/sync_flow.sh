# Sourced by run_ui_test.sh before/after KOReader starts: runs the real website code with test data.
SITE_DIR=$("$HERE/../find_site.sh")
[ -n "$SITE_DIR" ] || { echo "website repo not found (set KINDLEOS_SITE_DIR)"; exit 1; }
TOOL="$HERE/../../tools/make_wallpaper.py"
ADMIN_PW=test-password-123
DEVICE_PW=kindle-only-123

pre() {
    SITE_DATA=$(mktemp -d)
    mkdir -p "$SITE_DATA/wallpapers" "$SITE_DATA/books" "$SITE_DATA/manga" "$SITE_DATA/apps" "$SITE_DATA/misc"
    python3 -I "$TOOL" text ONE -o "$SITE_DATA/wallpapers/a_one.png" >/dev/null
    python3 -I "$TOOL" text TWO --invert -o "$SITE_DATA/wallpapers/b_two.png" >/dev/null
    printf 'epub-bytes-for-dune' > "$SITE_DATA/books/Dune.epub"
    printf 'cbz-chapter-one' > "$SITE_DATA/manga/One Piece ch1.cbz"
    printf 'zip' > "$SITE_DATA/apps/tool.zip"
    printf 'misc' > "$SITE_DATA/misc/notes.txt"
    KINDLEOS_DATA="$SITE_DATA" LIBRARY_PASSWORD=$ADMIN_PW LIBRARY_DEVICE_PASSWORD=$DEVICE_PW PORT=3055 \
        node "$SITE_DIR/dev-server.js" > "$SITE_DATA/server.log" 2>&1 &
    SITE_PID=$!
    EVIL_REPORT=$(mktemp)
    node "$HERE/evil_server.js" 3056 "$EVIL_REPORT" &
    EVIL_PID=$!
    for i in $(seq 1 50); do curl -s -o /dev/null http://127.0.0.1:3055/ && break; sleep 0.1; done
    curl -s -X PUT -u "kindle:$ADMIN_PW" -H 'Content-Type: application/json' http://127.0.0.1:3055/api/config -d '{
      "settings": {"night_mode": true, "full_refresh_count": 9, "copt_font_size": 28, "language": "ar", "auto_suspend_timeout_seconds": 1200, "kindleos_auto_sync": true, "screensaver_show_message": true},
      "wallpaper": {"mode": "single", "single": "b_two.png"}}' > "$SITE_DATA/seed-config.json"
    rm -f /tmp/kindleos_evil_probe
    export KINDLEOS_SITE=http://127.0.0.1:3055 KINDLEOS_EVIL=http://127.0.0.1:3056 KINDLEOS_SITE_DATA="$SITE_DATA" \
           KINDLEOS_ADMIN_PW=$ADMIN_PW KINDLEOS_DEVICE_PW=$DEVICE_PW KINDLEOS_EVIL_REPORT="$EVIL_REPORT"
}

post() {
    kill "$SITE_PID" "$EVIL_PID" 2>/dev/null
    [ -n "${KEEP_SITE_DATA:-}" ] || rm -rf "$SITE_DATA" "$EVIL_REPORT"
}
