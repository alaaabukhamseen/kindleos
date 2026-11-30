#!/bin/sh
# Installs Alaa OS on a jailbroken Kindle over Wi-Fi (SSH).
#
#   ./install_to_kindle.sh root@KINDLE_IP_ADDRESS
#
# What it does (it asks before doing anything):
#   1. checks that KOReader, the documents folder and KPM are where they should be (read-only)
#   2. copies alaaos.koplugin  ->  /mnt/us/koreader/plugins/      (adds Alaa OS to KOReader)
#   3. copies launcher/AlaaOS.sh -> /mnt/us/documents/AlaaOS.sh   (the "Alaa OS" book)
#   4. puts your secret update key on the Kindle (made on this computer; see tools/sign_update.py). The Kindle
#      only installs Alaa OS updates that are signed with it. An existing key on the Kindle is never replaced.
# It only adds files. It does not delete or change any of your books, KOReader, or Kindle system files.
# You will be asked for the Kindle's SSH password by ssh itself; this script never sees it.
set -eu

HOST=${1:-}
[ -n "$HOST" ] || { echo "usage: $0 root@KINDLE_IP_ADDRESS"; exit 2; }

HERE=$(cd "$(dirname "$0")" && pwd)
SSH=${SSH_CMD:-ssh}
KOREADER_DIR=${KOREADER_DIR:-/mnt/us/koreader}
DOCS_DIR=${DOCS_DIR:-/mnt/us/documents}
KPM_BIN=${KPM_BIN:-/var/local/kmc/bin/kpm}

echo "Alaa OS installer for: $HOST"
echo "  will add: $KOREADER_DIR/plugins/alaaos.koplugin"
echo "  will add: $DOCS_DIR/AlaaOS.sh   (shows up as the book \"Alaa OS\")"
echo "  will add: $KOREADER_DIR/settings/alaaos_update.key   (your secret update key, so only YOUR updates install)"
printf "Continue? [y/N] "
read -r answer
case "$answer" in y|Y|yes|YES) ;; *) echo "Cancelled. Nothing was changed."; exit 0 ;; esac

command -v python3 >/dev/null 2>&1 || { echo "python3 is needed on this computer to make the update key."; exit 1; }
KEY_FILE=$(python3 -I "$HERE/tools/sign_update.py" --ensure-key) || exit 1

echo "== 1/4 checking the Kindle (read-only)"
$SSH "$HOST" "test -d '$KOREADER_DIR/plugins' || { echo 'KOREADER folder not found: $KOREADER_DIR/plugins'; exit 1; }
test -d '$DOCS_DIR' || { echo 'documents folder not found: $DOCS_DIR'; exit 1; }
test -x '$KPM_BIN' || { echo 'KPM not found at $KPM_BIN'; exit 1; }
command -v tar >/dev/null 2>&1 || { echo 'tar is not available on the Kindle'; exit 1; }
echo 'Kindle looks right.'"

echo "== 2/4 copying the plugin"
tar -C "$HERE" -cf - alaaos.koplugin | $SSH "$HOST" "tar -C '$KOREADER_DIR/plugins' -xf -"

echo "== 3/4 copying the launcher book"
sed "s|/mnt/us/koreader|$KOREADER_DIR|g" "$HERE/launcher/AlaaOS.sh" | $SSH "$HOST" "cat > '$DOCS_DIR/AlaaOS.sh' && chmod +x '$DOCS_DIR/AlaaOS.sh'"

echo "== 4/4 the update key"
KEY_REMOTE="$KOREADER_DIR/settings/alaaos_update.key"
if $SSH "$HOST" "test -e '$KEY_REMOTE'"; then
    if [ "$($SSH "$HOST" "cat '$KEY_REMOTE'")" = "$(cat "$KEY_FILE")" ]; then
        echo "The Kindle already has your update key."
    else
        echo "WARNING: the Kindle has a different update key than the one on this computer ($KEY_FILE)."
        echo "I did not replace it. Updates signed on this computer will be refused until you delete"
        echo "$KEY_REMOTE on the Kindle and run this installer again."
    fi
else
    $SSH "$HOST" "mkdir -p '$KOREADER_DIR/settings' && umask 077 && cat > '$KEY_REMOTE'" < "$KEY_FILE"
    echo "Update key copied to the Kindle. Your copy is at $KEY_FILE - keep a backup."
fi

echo "Done. On the Kindle home screen, look for the book \"Alaa OS\" (it can take a minute to appear)."
echo "To remove Alaa OS later, delete: $KOREADER_DIR/plugins/alaaos.koplugin and $DOCS_DIR/AlaaOS.sh"
