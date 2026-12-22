#!/bin/sh
# Runs every UI test script, each in a fresh headless KOReader profile. Screenshots go to tests/ui/screenshots/.
# The sync test needs the website repo (see tests/find_site.sh) and is skipped without it.
cd "$(dirname "$0")" || exit 1
status=0
SITE=$(../find_site.sh)
for t in chess_flow.lua checkers_flow.lua hangman_flow.lua barra_flow.lua mafia_flow.lua chess_two_player.lua wallpapers_flow.lua sync_flow.lua home_flow.lua pair_flow.lua tools_flow.lua weather_flow.lua background_flow.lua battery_flow.lua tv_flow.lua download_flow.lua cancel_flow.lua bookmenu_flow.lua reader_flow.lua review_flow.lua bin_flow.lua extras_flow.lua notices_flow.lua kindleos_only_flow.lua safe_flow.lua pin_keypad_flow.lua everything_flow.lua dashboard_flow.lua stats_flow.lua ha_flow.lua terminal_flow.lua library_flow.lua notes_flow.lua update_flow.lua; do
    echo "== $t"
    if { [ "$t" = sync_flow.lua ] || [ "$t" = pair_flow.lua ] || [ "$t" = home_flow.lua ] || [ "$t" = notes_flow.lua ] || [ "$t" = update_flow.lua ]; } && [ -z "$SITE" ]; then echo "skipped (website repo not found; set KINDLEOS_SITE_DIR)"; continue; fi
    ./run_ui_test.sh "$t" > "/tmp/kindleos_ui_$t.log" 2>&1 && tail -1 "/tmp/kindleos_ui_$t.log" || { grep -v "^ok" "/tmp/kindleos_ui_$t.log"; status=1; }
    mkdir -p screenshots && cp out/*.png screenshots/ 2>/dev/null
done
exit $status
