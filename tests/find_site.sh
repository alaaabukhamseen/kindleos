#!/bin/sh
# Prints the folder of the website repo (the KindleOS control website) if it can be found, otherwise nothing.
# Looks at $KINDLEOS_SITE_DIR first, then next to this repo: ../kindleos-website, ../kindleos-site.
here=$(cd "$(dirname "$0")/.." && pwd)
for d in "${KINDLEOS_SITE_DIR:-}" "$here/../kindleos-website" "$here/../kindleos-site"; do
    [ -n "$d" ] && [ -f "$d/lib/settings-schema.json" ] && { (cd "$d" && pwd); exit 0; }
done
exit 0
