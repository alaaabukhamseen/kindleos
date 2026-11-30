#!/bin/sh
# Name: Alaa OS
# Author: Alaa
# Opens KOReader straight into the Alaa OS home screen.
# 1) leave a one-time note for the Alaa OS plugin, 2) start KOReader the documented way (KPM).
touch /mnt/us/koreader/alaaos_open_home
/var/local/kmc/bin/kpm launch koreader
