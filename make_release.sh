#!/bin/sh
# Builds dist/alaaos-<version>.zip: everything needed to put Alaa OS on a Kindle (no tests, no test tools).
set -eu
cd "$(dirname "$0")"
VERSION=$(cat VERSION)
NAME=alaaos-$VERSION
STAGE=$(mktemp -d)
mkdir -p "$STAGE/$NAME/launcher" "$STAGE/$NAME/tools" dist
cp -r alaaos.koplugin "$STAGE/$NAME/"
cp launcher/AlaaOS.sh "$STAGE/$NAME/launcher/"
cp install_to_kindle.sh VERSION "$STAGE/$NAME/"
cp tools/make_wallpaper.py tools/send_wallpaper.sh "$STAGE/$NAME/tools/"
cat > "$STAGE/$NAME/INSTALL.txt" <<TXT
Alaa OS $VERSION

What this is: a KOReader plugin for a jailbroken Kindle (home screen, chess, wallpapers, sync with your website).

Install (once). You need: the Kindle and this computer on the same Wi-Fi, and Wi-Fi SSH switched on in Jobman.
  1. Unzip this folder on your computer.
  2. Open a terminal in it and run:   ./install_to_kindle.sh root@YOUR_KINDLE_IP
     It shows what it will add, asks y/N, then asks for the Kindle's SSH password (you type it).
  3. On the Kindle a book named "Alaa OS" appears on the home screen. Tap it.

After that, send wallpapers and books and change settings from your website; no cable or SSH needed.
Remove: delete koreader/plugins/alaaos.koplugin and documents/AlaaOS.sh on the Kindle.
TXT
rm -f "dist/$NAME.zip"
(cd "$STAGE" && zip -qr "$OLDPWD/dist/$NAME.zip" "$NAME")
rm -rf "$STAGE"
echo "Built dist/$NAME.zip"
sha256sum "dist/$NAME.zip"
