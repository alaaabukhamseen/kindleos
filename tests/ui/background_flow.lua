-- Runs inside headless KOReader. Automatic sync: when it is due, and when it must stay quiet.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local B = require("kindleos.background")
local Sync = require("kindleos.sync")
local S = G_reader_settings

H.step(0.3, function()
    H.dismiss_popups()
    H.check("default is every 3 hours", B.hours(), 3)
    H.check("due when never synced", B.due(1000, nil, 3), true)
    H.check("not due after 1 hour of 3", B.due(1000 + 3600, 1000, 3), false)
    H.check("due after 3 hours", B.due(1000 + 3 * 3600, 1000, 3), true)
    H.check("never due when off", B.due(1e9, nil, 0), false)
    H.check("labels", B.label(0) .. "|" .. B.label(1) .. "|" .. B.label(6), "off|every hour|every 6 hours")
    B.set_hours(3)
    local seen = {}
    for _ = 1, 5 do local n = B.next_choice(); seen[#seen + 1] = n; B.set_hours(n) end
    H.check("the button cycles 6,12,off,1,3", table.concat(seen, ","), "6,12,0,1,3")
    -- not connected to a website: stays quiet
    local ran = 0
    local function try(opts) opts.run = function() ran = ran + 1 end; return B.maybe_sync(opts) end
    H.check("not connected: nothing happens", try({ online = true }), false)
    Sync.set_credentials("http://127.0.0.1:1", string.rep("a", 64))
    H.check("connected and due: it syncs", try({ online = true }), true)
    H.check("offline: stays quiet (never turns Wi-Fi on)", try({ online = false }), false)
    S:saveSetting("kindleos_auto_sync", false)
    H.check("auto sync switched off: stays quiet", try({ online = true }), false)
    S:saveSetting("kindleos_auto_sync", true)
    B.set_hours(0)
    H.check("background off: stays quiet", try({ online = true }), false)
    B.set_hours(3)
    H.check("only the one real sync ran", ran, 1)
end)
H.run()
