#!/bin/sh
# Installs KindleOS on a jailbroken Kindle over Wi-Fi (SSH).
#
#   ./install_to_kindle.sh root@KINDLE_IP_ADDRESS
#
# What it does (it asks before doing anything):
#   1. checks that KOReader, the documents folder and KPM are where they should be (read-only)
#   2. copies kindleos.koplugin  ->  /mnt/us/koreader/plugins/      (adds KindleOS to KOReader)
#   3. copies launcher/KindleOS.sh -> /mnt/us/documents/KindleOS.sh   (the "KindleOS" book)
#   4. puts your secret update key on the Kindle (made on this computer; see tools/sign_update.py). The Kindle
#      only installs KindleOS updates that are signed with it. An existing key on the Kindle is never replaced.
#      Also makes a certificate for the TV remote (needs openssl here) and copies it the same way.
# It only adds files. It does not delete or change any of your books, KOReader, or Kindle system files.
# One exception, and only if you say yes: if an older install called "Alaa OS" is found, it can move its saved
# data to the new KindleOS names and remove the old plugin and the old "Alaa OS" book (see step 5).
# You will be asked for the Kindle's SSH password by ssh itself; this script never sees it.
set -eu

HOST=${1:-}
[ -n "$HOST" ] || { echo "usage: $0 root@KINDLE_IP_ADDRESS"; exit 2; }

HERE=$(cd "$(dirname "$0")" && pwd)
SSH=${SSH_CMD:-ssh}
KOREADER_DIR=${KOREADER_DIR:-/mnt/us/koreader}
DOCS_DIR=${DOCS_DIR:-/mnt/us/documents}
KPM_BIN=${KPM_BIN:-/var/local/kmc/bin/kpm}

echo "KindleOS installer for: $HOST"
echo "  will add: $KOREADER_DIR/plugins/kindleos.koplugin"
echo "  will add: $DOCS_DIR/KindleOS.sh   (shows up as the book \"KindleOS\")"
echo "  will add: $DOCS_DIR/KindleOS Safe Mode.sh   (the book \"KindleOS Safe Mode\": plain KOReader, for when KindleOS has a problem)"
echo "  will add: $KOREADER_DIR/settings/kindleos_update.key   (your secret update key, so only YOUR updates install)"
printf "Continue? [y/N] "
read -r answer
case "$answer" in y|Y|yes|YES) ;; *) echo "Cancelled. Nothing was changed."; exit 0 ;; esac

command -v python3 >/dev/null 2>&1 || { echo "python3 is needed on this computer to make the update key."; exit 1; }
KEY_FILE=$(python3 -I "$HERE/tools/sign_update.py" --ensure-key) || exit 1

echo "== 1/5 checking the Kindle (read-only)"
$SSH "$HOST" "test -d '$KOREADER_DIR/plugins' || { echo 'KOREADER folder not found: $KOREADER_DIR/plugins'; exit 1; }
test -d '$DOCS_DIR' || { echo 'documents folder not found: $DOCS_DIR'; exit 1; }
test -x '$KPM_BIN' || { echo 'KPM not found at $KPM_BIN'; exit 1; }
command -v tar >/dev/null 2>&1 || { echo 'tar is not available on the Kindle'; exit 1; }
echo 'Kindle looks right.'"

echo "== 2/5 copying the plugin"
tar -C "$HERE" -cf - kindleos.koplugin | $SSH "$HOST" "tar -C '$KOREADER_DIR/plugins' -xf -"

echo "== 3/5 copying the launcher book"
sed "s|/mnt/us/koreader|$KOREADER_DIR|g" "$HERE/launcher/KindleOS.sh" | $SSH "$HOST" "cat > '$DOCS_DIR/KindleOS.sh' && chmod +x '$DOCS_DIR/KindleOS.sh'"
sed "s|/mnt/us/koreader|$KOREADER_DIR|g" "$HERE/launcher/KindleOS Safe Mode.sh" | $SSH "$HOST" "cat > '$DOCS_DIR/KindleOS Safe Mode.sh' && chmod +x '$DOCS_DIR/KindleOS Safe Mode.sh'"

echo "== 4/5 the update key"
KEY_REMOTE="$KOREADER_DIR/settings/kindleos_update.key"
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

# the TV remote needs a certificate to introduce this Kindle to your TV. It is made here (the Kindle has no openssl)
# and an existing one on the Kindle is never replaced.
echo "== 4b/5 the TV remote certificate"
TV_CERT_REMOTE="$KOREADER_DIR/settings/kindleos_tv_cert.pem"
TV_KEY_REMOTE="$KOREADER_DIR/settings/kindleos_tv_key.pem"
if $SSH "$HOST" "test -e '$TV_CERT_REMOTE' && test -e '$TV_KEY_REMOTE'"; then
    echo "The Kindle already has a TV certificate."
elif ! command -v openssl >/dev/null 2>&1; then
    echo "openssl is not on this computer, so the TV remote was skipped. Install openssl and run this installer again to get it."
else
    TV_DIR="$(dirname "$KEY_FILE")"
    TV_CERT="$TV_DIR/tv-client.pem"; TV_KEY="$TV_DIR/tv-client.key"
    if [ ! -s "$TV_CERT" ] || [ ! -s "$TV_KEY" ]; then
        (umask 077 && openssl req -x509 -newkey rsa:2048 -nodes -keyout "$TV_KEY" -out "$TV_CERT" -days 36500 -subj "/CN=KindleOS" >/dev/null 2>&1) \
            || { echo "Could not make the TV certificate; the TV remote was skipped."; TV_CERT=""; }
    fi
    if [ -n "$TV_CERT" ]; then
        $SSH "$HOST" "mkdir -p '$KOREADER_DIR/settings' && umask 077 && cat > '$TV_CERT_REMOTE'" < "$TV_CERT"
        $SSH "$HOST" "umask 077 && cat > '$TV_KEY_REMOTE'" < "$TV_KEY"
        echo "TV certificate copied to the Kindle (your copy: $TV_CERT)."
    fi
fi

echo "== 5/5 looking for an older install (it used to be called Alaa OS)"
HOME_DIR=${KINDLE_HOME_DIR:-/mnt/us}
FOUND=$($SSH "$HOST" "cd '$KOREADER_DIR' 2>/dev/null && ls -d plugins/alaaos.koplugin plugins/alaaos.koplugin.old alaaos settings/alaaos_* 2>/dev/null; ls -d '$DOCS_DIR/AlaaOS.sh' '$HOME_DIR/Alaa Library' 2>/dev/null; true")
if [ -z "$FOUND" ]; then
    echo "None found."
else
    echo "Found the old Alaa OS:"; echo "$FOUND" | sed 's/^/  /'
    echo "I can (1) copy its saved settings, notes and update key to the new KindleOS names (the old files stay),"
    echo "(2) rename its wallpaper folder and the 'Alaa Library' folder to the new names (nothing is copied, so books stay put),"
    echo "(3) delete the old plugin and the old 'Alaa OS' book. Without (3) both would show up."
    printf "Do all three? [y/N] "
    read -r answer
    case "$answer" in
    y|Y|yes|YES)
        $SSH "$HOST" sh -s <<REMOTE
set -u
cd '$KOREADER_DIR/settings' 2>/dev/null && for f in alaaos_*; do
    [ -e "\$f" ] || continue
    n="kindleos_\${f#alaaos_}"
    [ -e "\$n" ] || cp "\$f" "\$n"
done
cd /
if [ -d '$KOREADER_DIR/alaaos' ] && [ ! -e '$KOREADER_DIR/kindleos' ]; then mv '$KOREADER_DIR/alaaos' '$KOREADER_DIR/kindleos'; fi
if [ -d '$HOME_DIR/Alaa Library' ] && [ ! -e '$HOME_DIR/KindleOS Library' ]; then mv '$HOME_DIR/Alaa Library' '$HOME_DIR/KindleOS Library'; fi
rm -rf '$KOREADER_DIR/plugins/alaaos.koplugin' '$KOREADER_DIR/plugins/alaaos.koplugin.old'
rm -f '$DOCS_DIR/AlaaOS.sh'
echo "Old Alaa OS moved to KindleOS."
REMOTE
        ;;
    *) echo "Left the old Alaa OS as it is. Remove it yourself later, or it will show up next to KindleOS." ;;
    esac
fi

echo "Done. On the Kindle home screen, look for the book \"KindleOS\" (it can take a minute to appear)."
echo "To remove KindleOS later, delete: $KOREADER_DIR/plugins/kindleos.koplugin, $DOCS_DIR/KindleOS.sh and $DOCS_DIR/KindleOS Safe Mode.sh"
