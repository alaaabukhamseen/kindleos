#!/bin/sh
# Runs the unit tests (rules, game, computer, sync safety) with the LuaJIT that ships with KOReader desktop,
# plus the wallpaper tool tests. KOReader desktop is only used for testing: get it with tools/get_test_koreader.sh
# (or point KOREADER_DESKTOP at an unpacked KOReader desktop folder).
cd "$(dirname "$0")" || exit 1
KR=${KOREADER_DESKTOP:-dev/kr}
LUAJIT=$KR/lib/koreader/luajit
[ -x "$LUAJIT" ] || { echo "Missing $LUAJIT. Run tools/get_test_koreader.sh first."; exit 1; }
status=0
for t in tests/*_test.lua; do
    echo "== $t"
    "$LUAJIT" "$t" || status=1
done
echo "== version number is the same in VERSION and in the plugin"
INSIDE=$(sed -n 's/^return "\(.*\)"$/\1/p' kindleos.koplugin/kindleos/version.lua)
[ "$(cat VERSION)" = "$INSIDE" ] && echo "same ($INSIDE)" || { echo "DIFFERENT: VERSION=$(cat VERSION) plugin=$INSIDE"; status=1; }
echo "== the list of settings is identical here and on the website"
SITE=$(tests/find_site.sh)
if [ -n "$SITE" ]; then
    cmp kindleos.koplugin/kindleos/settings_schema.json "$SITE/lib/settings-schema.json" && echo "identical" || status=1
else
    echo "skipped (website repo not found; set KINDLEOS_SITE_DIR)"
fi
for t in tests/wallpaper_tool_test.py tests/sign_update_test.py tests/publish_update_test.py; do
    echo "== $t"
    out=$(python3 -I "$t" 2>&1) || status=1
    echo "$out" | tail -3
done
exit $status
