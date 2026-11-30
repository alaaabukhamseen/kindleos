#!/bin/sh
# Downloads KOReader for desktop Linux into dev/ (ONLY used to run the tests on a PC; it never goes on the Kindle).
# Source: the official release on github.com/koreader/koreader, checked against a fixed SHA-256.
set -eu
cd "$(dirname "$0")/.."
VERSION=v2026.07.1
FILE=koreader-linux-x86_64-$VERSION.tar.xz
SHA256=299aadb28147a25e9432ced1214ea444a4184393b5ae97cf42402c8a61b1a1b0
if [ -x dev/kr/lib/koreader/luajit ]; then echo "Already there: dev/kr"; exit 0; fi
mkdir -p dev/dl dev/kr
echo "Downloading $FILE (about 29 MB)..."
curl -fL -o "dev/dl/$FILE" "https://github.com/koreader/koreader/releases/download/$VERSION/$FILE"
echo "$SHA256  dev/dl/$FILE" | sha256sum -c -
tar -xJf "dev/dl/$FILE" -C dev/kr
echo "Done. Now run ./run_tests.sh"
