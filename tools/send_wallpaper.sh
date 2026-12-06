#!/bin/sh
# Sends wallpaper pictures to the Kindle over Wi-Fi (SSH). Adds files only.
#
#   ./send_wallpaper.sh root@KINDLE_IP_ADDRESS wallpapers/*.png
#
# They go to /mnt/us/koreader/kindleos/wallpapers/ . A file with the same name that is already
# on the Kindle is skipped (never overwritten) unless you add --force as the first argument.
# ssh asks for the Kindle password itself; this script never sees it.
set -eu

FORCE=0
if [ "${1:-}" = "--force" ]; then FORCE=1; shift; fi
HOST=${1:-}
[ -n "$HOST" ] && [ $# -ge 2 ] || { echo "usage: $0 [--force] root@KINDLE_IP picture.png [more pictures...]"; exit 2; }
shift

SSH=${SSH_CMD:-ssh}
DEST=${WALLPAPER_DIR:-/mnt/us/koreader/kindleos/wallpapers}

# check every file first, so nothing is half-sent
for f in "$@"; do
    [ -f "$f" ] || { echo "Not a file: $f"; exit 1; }
    case "$f" in *.png|*.PNG|*.jpg|*.JPG|*.jpeg|*.JPEG) ;; *) echo "Only .png and .jpg pictures: $f"; exit 1 ;; esac
    case "$(basename "$f")" in *[\'\"\\\$\`\;]*) echo "Please rename (no quotes or special characters in the name): $f"; exit 1 ;; esac
done

$SSH "$HOST" "mkdir -p '$DEST'"
sent=0; skipped=0
for f in "$@"; do
    name=$(basename "$f")
    if [ "$FORCE" -eq 0 ] && $SSH "$HOST" "test -e '$DEST/$name'"; then
        echo "skipped (already on the Kindle): $name"; skipped=$((skipped + 1)); continue
    fi
    $SSH "$HOST" "cat > '$DEST/$name'" < "$f"
    echo "sent: $name"; sent=$((sent + 1))
done
echo "Done: $sent sent, $skipped skipped. On the Kindle: KindleOS > Wallpapers."
