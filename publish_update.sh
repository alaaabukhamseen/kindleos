#!/bin/sh
# Publish an KindleOS update on GitHub with ONE command:
#
#   ./publish_update.sh "What is new in this version"
#
# It builds the zip, signs it with your secret key (which never leaves this computer), and creates the GitHub release.
# Afterwards, on the Kindle: KindleOS > Update > Check for an update.
#
# Before you run it: raise the number in VERSION and in kindleos.koplugin/kindleos/version.lua, commit, and push.
set -eu
cd "$(dirname "$0")"

NOTES=${1:-}
VERSION=$(cat VERSION)
TAG="v$VERSION"
REPO=${KINDLEOS_REPO:-alaaabukhamseen/kindleos}

[ -z "$(git status --porcelain)" ] || { echo "You have changes that are not committed. Commit and push them first, then run this again."; exit 1; }
git fetch -q 2>/dev/null || true
if [ "$(git rev-parse HEAD)" != "$(git rev-parse '@{u}' 2>/dev/null || echo none)" ]; then
    echo "Your latest commits are not on GitHub yet. Run: git push   then run this again."; exit 1
fi
if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
    echo "$TAG is already released. Raise the number in VERSION and in kindleos.koplugin/kindleos/version.lua first."; exit 1
fi

if [ -z "${SKIP_TESTS:-}" ] && [ -x "${KOREADER_DESKTOP:-dev/kr}/lib/koreader/luajit" ]; then
    echo "== running the tests first"
    ./run_tests.sh > /tmp/kindleos_publish_tests.log 2>&1 || { tail -20 /tmp/kindleos_publish_tests.log; echo "The tests failed, so I did not publish. (Set SKIP_TESTS=1 to publish anyway.)"; exit 1; }
    echo "tests passed"
fi

echo "== building and signing $VERSION"
./make_release.sh > /dev/null
rm -f "dist/kindleos-$VERSION.json"
python3 -I tools/sign_update.py sign "dist/kindleos-$VERSION.zip" --notes "$NOTES"

echo "== publishing $TAG on GitHub"
gh release create "$TAG" "dist/kindleos-$VERSION.zip" "dist/kindleos-$VERSION.json" --repo "$REPO" --title "KindleOS $VERSION" --notes "${NOTES:-KindleOS $VERSION}"
echo "Done. On the Kindle: KindleOS > Update > Check for an update."
