#!/bin/sh
# Name: KindleOS
# Author: KindleOS
# Opens KOReader straight into the KindleOS home screen.
# 1) leave a one-time note for the KindleOS plugin, 2) start KOReader the documented way (KPM).
touch /mnt/us/koreader/kindleos_open_home
/var/local/kmc/bin/kpm launch koreader
