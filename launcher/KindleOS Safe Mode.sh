#!/bin/sh
# Name: KindleOS Safe Mode
# Author: KindleOS
# Opens plain KOReader with KindleOS switched off this once (for when KindleOS has a problem).
touch /mnt/us/koreader/kindleos_safe_mode
/var/local/kmc/bin/kpm launch koreader
