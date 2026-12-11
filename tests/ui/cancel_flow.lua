-- Runs inside headless KOReader: the ✕ Cancel button really stops a download that is running. The tap goes through
-- the same path as on the Kindle (the touch screen is read while the download runs, the dialog's button reacts);
-- only the touch screen itself is pretend. The unfinished part is kept, and the next try continues it to a whole,
-- correct file.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local Busy = require("kindleos.busy")
local Sync = require("kindleos.sync")
local lfs = require("libs/libkoreader-lfs")
local time = require("ui/time")
local dir = os.getenv("KO_HOME") .. "/dl"
os.execute("mkdir -p '" .. dir .. "'")
local cfg = { server = "http://127.0.0.1:18204", password = "x" }
local item = { shelf = "books", name = "big.epub", size = 3000000, sha256 = os.getenv("KINDLEOS_FLAKY_SHA") }
local dest = dir .. "/big.epub"

-- the on-screen Cancel button of the busy dialog (searched in its widget tree)
local function find_button(w, seen)
    seen = seen or {}
    if type(w) ~= "table" or seen[w] then return end
    seen[w] = true
    if type(w.text) == "string" and w.text:find("Cancel") and w.dimen and w.callback then return w end
    for k, v in pairs(w) do
        if type(v) == "table" and k ~= "parent" and k ~= "show_parent" then
            local b = find_button(v, seen)
            if b then return b end
        end
    end
end

H.step(0.3, function()
    H.dismiss_popups()
    -- a pretend finger: 0.8 s into the download, it taps the middle of the Cancel button
    local input = Device.input
    local real_wait = input.waitEvent
    local started, tapped, looks, part_at_tap = time.now(), false, 0, nil
    input.waitEvent = function(self, now, deadline)
        looks = looks + 1
        if not tapped and time.since(started) > time.s(0.8) then
            local busy = H.find("kindleos_busy")
            local b = busy and find_button(busy)
            if b then
                tapped = true
                H.shot("cancel_dialog")
                part_at_tap = lfs.attributes(dest .. ".part", "size") or 0
                local d = b.dimen
                local pos = Geom:new{ x = d.x + d.w / 2, y = d.y + d.h / 2, w = 0, h = 0 }
                return { Event:new("Gesture", { ges = "tap", pos = pos, time = time.now() }) }
            end
        end
        return real_wait(self, now, now) -- never wait: this is the dialog peeking at the touch screen
    end
    local result
    Busy.run("Downloading...", function(job)
        return { Sync.download(cfg, item, dest, job:poller()) }
    end, function(ran, r, cancelled) result = { ran = ran, r = r, cancelled = cancelled } end)
    input.waitEvent = real_wait

    H.check("the touch screen was looked at during the download", looks >= 2, true)
    H.check("the Cancel button was on screen and got tapped", tapped, true)
    H.check("at the tap the download was half way", part_at_tap and part_at_tap > 0 and part_at_tap < item.size, true)
    H.check("the job ended as cancelled", result and result.cancelled, true)
    H.check("the download says so", result and result.r and result.r[2], Sync.CANCELLED)
    H.check("it stopped soon after the tap", time.to_s(time.since(started)) < 3, true)
    H.check("no file is made from half a download", lfs.attributes(dest) == nil, true)
    local part = lfs.attributes(dest .. ".part", "size") or 0
    H.check("what arrived is kept for next time", part > 0 and part < item.size, true)
    H.check("the dialog is gone", H.find("kindleos_busy"), nil)
    H.check("the read step size is back to normal", require("socket").BLOCKSIZE, 2048)
end)
H.step(1.5, function() -- (the pretend website finishes the old, cancelled answer first)
    local ok, err = Sync.download(cfg, item, dest)
    H.check("the next try finishes it (" .. tostring(err) .. ")", ok, true)
    H.check("and the file is whole and correct", lfs.attributes(dest, "size"), item.size)
end)
H.run()
