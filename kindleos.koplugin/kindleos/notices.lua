-- Two small notices on the KindleOS home screen:
--   * "KindleOS X is out": at most once a day, only when Wi-Fi is already on. It only tells you; installing is
--     still your choice (Update at the bottom of the home screen). Settings > Tell me when an update is out.
--   * "What's new": once, the first time KindleOS opens after an update, with that update's notes.
local InfoMessage = require("ui/widget/infomessage")
local TextViewer = require("ui/widget/textviewer")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local N = {}
N.EVERY = 24 * 3600

--- Remember the notes of an update that was just installed (shown once after the restart).
function N.remember_update(version, notes)
    G_reader_settings:saveSetting("kindleos_whats_new", { version = version, notes = notes or "", shown = false })
    G_reader_settings:flush()
end

--- The notes to show now, or nil. Marks them shown.
function N.take_whats_new()
    local w = G_reader_settings:readSetting("kindleos_whats_new")
    if type(w) ~= "table" or w.shown or w.version ~= require("kindleos.version") then return nil end
    w.shown = true
    G_reader_settings:saveSetting("kindleos_whats_new", w)
    G_reader_settings:flush()
    return w
end

--- The version changed without the Update button (installer, SSH): use the notes that ship with KindleOS.
function N.note_version()
    local now = require("kindleos.version")
    local seen = G_reader_settings:readSetting("kindleos_seen_version")
    if seen == now then return end
    G_reader_settings:saveSetting("kindleos_seen_version", now)
    local w = G_reader_settings:readSetting("kindleos_whats_new")
    local mine = require("kindleos.changes")[now]
    if seen and mine and not (type(w) == "table" and w.version == now) then N.remember_update(now, mine) end
end

--- Settings > KindleOS > What's new: the page again, any time.
function N.open_whats_new()
    local now = require("kindleos.version")
    local w = G_reader_settings:readSetting("kindleos_whats_new")
    local text = type(w) == "table" and w.version == now and w.notes ~= "" and w.notes or require("kindleos.changes")[now]
    UIManager:show(TextViewer:new{ name = "kindleos_whats_new", title = string.format(_("What's new in KindleOS %s"), now),
        text = text or _("This update has no notes.") })
end

function N.show_whats_new()
    N.note_version()
    local w = N.take_whats_new()
    if not w then return false end
    local text = w.notes ~= "" and w.notes or _("This update has no notes.")
    UIManager:show(TextViewer:new{ name = "kindleos_whats_new", title = string.format(_("What's new in KindleOS %s"), w.version), text = text })
    return true
end

--- Is it time to look for an update? (switched on, a day since the last look)
function N.update_check_due(now)
    if G_reader_settings:readSetting("kindleos_update_notice") == false then return false end
    local last = G_reader_settings:readSetting("kindleos_update_notice_last") or 0
    return (now or os.time()) - last >= N.EVERY
end

--- Look for an update (only when Wi-Fi is on) and say so when one is out. check: for the tests.
function N.maybe_tell_update(check, online)
    if not N.update_check_due() then return false end
    if online == nil then
        online = false
        pcall(function() online = require("ui/network/manager"):isOnline() end)
    end
    if not online then return false end
    G_reader_settings:saveSetting("kindleos_update_notice_last", os.time())
    G_reader_settings:flush()
    local Update = require("kindleos.update")
    if not Update.key() and not check then return false end -- this Kindle cannot install signed updates anyway
    local ok, r = pcall(check or Update.check)
    if not ok or type(r) ~= "table" or r.state ~= "newer" or not r.info then return false end
    UIManager:show(InfoMessage:new{
        name = "kindleos_update_notice",
        text = string.format(_("KindleOS %s is out (you have %s).\nTap \"Update\" at the bottom of the home screen to install it."), r.info.version, Update.version()),
        timeout = 8,
    })
    return true
end

--- Called when the home screen opens.
function N.on_home_open()
    if N.show_whats_new() then return end
    UIManager:scheduleIn(4, function() pcall(N.maybe_tell_update) end)
end

return N
