# Starts KOReader the way the "KindleOS Safe Mode" book does (it leaves the safe-mode note), with KindleOS only on.
pre() {
    touch "$KO_HOME/kindleos_safe_mode"
    sed -i 's/\["kindleos_only"\] = false/["kindleos_only"] = true/' "$KO_HOME/settings.reader.lua"
}
post() { :; }
