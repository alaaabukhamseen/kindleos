#!/bin/sh
# Builds dist/alaaos-<version>.zip: everything needed to put Alaa OS on a Kindle (no tests, no test tools).
set -eu
cd "$(dirname "$0")"
VERSION=$(cat VERSION)
INSIDE=$(sed -n 's/^return "\(.*\)"$/\1/p' alaaos.koplugin/alaaos/version.lua)
[ "$VERSION" = "$INSIDE" ] || { echo "VERSION ($VERSION) and alaaos.koplugin/alaaos/version.lua ($INSIDE) differ. Fix one of them first."; exit 1; }
NAME=alaaos-$VERSION
STAGE=$(mktemp -d)
mkdir -p "$STAGE/$NAME/launcher" "$STAGE/$NAME/tools" dist
cp -r alaaos.koplugin "$STAGE/$NAME/"
cp launcher/AlaaOS.sh "$STAGE/$NAME/launcher/"
cp install_to_kindle.sh VERSION "$STAGE/$NAME/"
cp tools/make_wallpaper.py tools/send_wallpaper.sh tools/sign_update.py "$STAGE/$NAME/tools/"
cat > "$STAGE/$NAME/INSTALL.txt" <<TXT
Alaa OS $VERSION

What this is: a KOReader plugin for a jailbroken Kindle (home screen, chess, wallpapers, sync with your website).

Install (once). You need: the Kindle and this computer on the same Wi-Fi, and Wi-Fi SSH switched on in Jobman.
  1. Unzip this folder on your computer.
  2. Open a terminal in it and run:   ./install_to_kindle.sh root@YOUR_KINDLE_IP
     It shows what it will add, asks y/N, then asks for the Kindle's SSH password (you type it).
  3. On the Kindle a book named "Alaa OS" appears on the home screen. Tap it.

The installer also makes your secret UPDATE KEY on this computer (~/.config/alaaos/update.key) and copies it to the Kindle.
Keep a backup of that file. Later updates only install on the Kindle if they are signed with it.

After that, send wallpapers and books and change settings from your website; no cable or SSH needed.
Updates: nothing updates by itself. When you want one, upload the signed files to your website's Updates tab and tap
"Update" in Alaa OS on the Kindle.
Remove: delete koreader/plugins/alaaos.koplugin and documents/AlaaOS.sh on the Kindle.
TXT
rm -f "dist/$NAME.zip"
(cd "$STAGE" && zip -qr "$OLDPWD/dist/$NAME.zip" "$NAME")
rm -rf "$STAGE"
echo "Built dist/$NAME.zip"
echo "To publish it as an update: python3 tools/sign_update.py sign dist/$NAME.zip --notes \"What is new\", then upload dist/$NAME.zip and dist/$NAME.json to the Updates tab of your website."
sha256sum "dist/$NAME.zip"
