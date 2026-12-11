#!/bin/sh
# Builds dist/kindleos-<version>.zip: everything needed to put KindleOS on a Kindle (no tests, no test tools).
set -eu
cd "$(dirname "$0")"
VERSION=$(cat VERSION)
INSIDE=$(sed -n 's/^return "\(.*\)"$/\1/p' kindleos.koplugin/kindleos/version.lua)
[ "$VERSION" = "$INSIDE" ] || { echo "VERSION ($VERSION) and kindleos.koplugin/kindleos/version.lua ($INSIDE) differ. Fix one of them first." >&2; exit 1; }
NAME=kindleos-$VERSION
STAGE=$(mktemp -d)
mkdir -p "$STAGE/$NAME/launcher" "$STAGE/$NAME/tools" dist
cp -r kindleos.koplugin "$STAGE/$NAME/"
cp launcher/KindleOS.sh "launcher/KindleOS Safe Mode.sh" "$STAGE/$NAME/launcher/"
cp install_to_kindle.sh VERSION "$STAGE/$NAME/"
cp tools/make_wallpaper.py tools/send_wallpaper.sh tools/sign_update.py "$STAGE/$NAME/tools/"
cat > "$STAGE/$NAME/INSTALL.txt" <<TXT
KindleOS $VERSION

What this is: a KOReader plugin for a jailbroken Kindle (home screen, library, games, terminal, tools, wallpapers, optional sync with your own website).

Install (once). You need: the Kindle and this computer on the same Wi-Fi, and Wi-Fi SSH switched on in Jobman.
  1. Unzip this folder on your computer.
  2. Open a terminal in it and run:   ./install_to_kindle.sh root@YOUR_KINDLE_IP
     It shows what it will add, asks y/N, then asks for the Kindle's SSH password (you type it).
  3. On the Kindle a book named "KindleOS" appears on the home screen. Tap it.

The installer also makes your secret UPDATE KEY on this computer (~/.config/kindleos/update.key) and copies it to the Kindle.
Keep a backup of that file. Later updates only install on the Kindle if they are signed with it.

To update later: download the newest zip from https://github.com/alaaabukhamseen/kindleos/releases/latest and run the same installer again.
Nothing updates by itself. (The Update button inside KindleOS only installs releases signed with the key on your Kindle,
so it is meant for people who build and sign their own releases.)
TXT
rm -f "dist/$NAME.zip"
(cd "$STAGE" && zip -qr "$OLDPWD/dist/$NAME.zip" "$NAME")
rm -rf "$STAGE"
echo "Built dist/$NAME.zip"
echo "To publish it as an update, use ./publish_update.sh \"What is new\" (it builds, signs and creates the GitHub release)."
sha256sum "dist/$NAME.zip"
