# This test runs with "KindleOS only" on (what people get by default); the other tests keep KOReader visible.
pre() { sed -i 's/\["kindleos_only"\] = false/["kindleos_only"] = true/' "$KO_HOME/settings.reader.lua"; }
post() { :; }
