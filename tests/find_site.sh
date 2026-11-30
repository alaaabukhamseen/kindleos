#!/bin/sh
# Prints the folder of the website repo (the Alaa OS control website) if it can be found, otherwise nothing.
# Looks at $ALAAOS_SITE_DIR first, then next to this repo: ../kindleos, ../kindleos-site.
here=$(cd "$(dirname "$0")/.." && pwd)
for d in "${ALAAOS_SITE_DIR:-}" "$here/../kindleos" "$here/../kindleos-site"; do
    [ -n "$d" ] && [ -f "$d/lib/settings-schema.json" ] && { (cd "$d" && pwd); exit 0; }
done
exit 0
