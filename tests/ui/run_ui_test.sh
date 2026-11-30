#!/bin/sh
# Starts KOReader headless (no window), opens Alaa OS the way the launcher book will, plays chess
# through the real widgets, and saves screenshots + report.txt into tests/ui/out/.
cd "$(dirname "$0")" || exit 1
HERE=$(pwd)
KR=${KOREADER_DESKTOP:-$HERE/../../dev/kr}
[ -x "$KR/bin/koreader" ] || { echo "KOReader desktop not found in $KR. Run tools/get_test_koreader.sh first."; exit 1; }
OUT=$HERE/out; rm -rf "$OUT"; mkdir -p "$OUT"
export KO_HOME=$(mktemp -d)
mkdir -p "$KO_HOME/plugins" "$KO_HOME/cache"
printf 'return {\n    ["quickstart_shown_version"] = 2026070100,\n    ["start_with"] = "filemanager",\n}\n' > "$KO_HOME/settings.reader.lua"
HOOK="$HERE/hooks/$(basename "${1:-chess_flow.lua}" .lua).sh"
[ -f "$HOOK" ] && . "$HOOK"   # defines pre/post and may set COPY_PLUGIN=1
if [ "${COPY_PLUGIN:-}" = 1 ]; then
    cp -r "$HERE/../../alaaos.koplugin" "$KO_HOME/plugins/alaaos.koplugin"
else
    ln -s "$HERE/../../alaaos.koplugin" "$KO_HOME/plugins/alaaos.koplugin"
fi
ln -s "$HERE/alaaosdev.koplugin" "$KO_HOME/plugins/alaaosdev.koplugin"
touch "$KO_HOME/alaaos_open_home"          # what the launcher book does
export ALAAOS_DEVTEST=$HERE/${1:-chess_flow.lua} ALAAOS_SHOTS=$OUT ALAAOS_UI_DIR=$HERE
export EMULATE_READER_W=1072 EMULATE_READER_H=1448 EMULATE_READER_DPI=300 SDL_VIDEO_DRIVER=dummy
[ -f "$HOOK" ] && pre
timeout 180 "$KR/bin/koreader" > "$OUT/koreader.log" 2>&1
echo "koreader exit: $?" >> "$OUT/koreader.log"
[ -f "$HOOK" ] && post
rm -rf "$KO_HOME"
cat "$OUT/report.txt" 2>/dev/null || { echo "no report written"; tail -20 "$OUT/koreader.log"; exit 1; }
grep -q "^ALL OK" "$OUT/report.txt"
