-- Safe mode: plain KOReader, with KindleOS switched off for one start, so a problem in KindleOS can never lock you out.
-- Two ways in:
--   * the book "KindleOS Safe Mode" on the Kindle's home screen (it leaves a note, then starts KOReader)
--   * automatically: when KindleOS did not finish opening last time (it crashed or froze), the next start is safe
-- In safe mode KindleOS opens nothing by itself and books show KOReader's own menus. KindleOS is still one tap away
-- (the message offers it, and KOReader's Tools menu has KindleOS).
local DataStorage = require("datastorage")
local lfs = require("libs/libkoreader-lfs")

local Safe = {}
Safe.DOCS = "/mnt/us/documents"
Safe.LAUNCHER_NAME = "KindleOS Safe Mode.sh"
Safe.LAUNCHER = [[#!/bin/sh
# Name: KindleOS Safe Mode
# Author: KindleOS
# Opens plain KOReader with KindleOS switched off this once (for when KindleOS has a problem).
touch /mnt/us/koreader/kindleos_safe_mode
/var/local/kmc/bin/kpm launch koreader
]]

local function flag() return DataStorage:getDataDir() .. "/kindleos_safe_mode" end
local function mark() return DataStorage:getDataDir() .. "/kindleos_starting" end

local checked, why = false, nil

--- Is this KOReader run in safe mode? Returns nil, "asked" (the Safe Mode book) or "crashed" (KindleOS did not finish
--- opening last time). Decided once per run, at the first call.
function Safe.state()
    if checked then return why end
    checked = true
    local f = lfs.attributes(flag())
    if f then
        os.remove(flag())
        if os.time() - f.modification < 300 then why = "asked" end -- (an old note from long ago is ignored)
    end
    if not why and lfs.attributes(mark()) then why = "crashed" end
    os.remove(mark())
    return why
end

--- For the tests: decide again.
function Safe._reset() checked, why = false, nil end

--- Leave safe mode for the rest of this run (the person chose "Open KindleOS").
function Safe.leave() why = nil; checked = true end

--- KindleOS is about to open: if it never gets to say it is fine, the next start is safe.
function Safe.starting()
    local h = io.open(mark(), "w")
    if h then h:write(tostring(os.time())); h:close() end
end

--- KindleOS opened fine (or is closing normally).
function Safe.fine() os.remove(mark()) end

--- The message shown in safe mode, with a button to open KindleOS anyway.
function Safe.notice(open_kindleos)
    local UIManager = require("ui/uimanager")
    local ConfirmBox = require("ui/widget/confirmbox")
    local _ = require("gettext")
    local text = why == "crashed"
        and _("Safe mode\n\nKindleOS did not finish opening last time, so plain KOReader opened instead. Your books and settings are untouched.\n\nOpen KindleOS now? If it keeps happening, update KindleOS or tell the person who helps you with it.")
        or _("Safe mode\n\nKindleOS is off for this start (you opened KindleOS Safe Mode). Your books and settings are untouched.\n\nOpen KindleOS now? Next time, the normal KindleOS book opens it as usual.")
    -- an update that broke KindleOS: the way back must not need KindleOS to open
    local extra
    pcall(function()
        local Update = require("kindleos.update")
        local previous = why == "crashed" and Update.backup_version()
        if not previous then return end
        extra = { { {
            text = string.format(_("Go back to version %s"), previous),
            callback = function() require("kindleos.update_ui").rollback() end,
        } } }
    end)
    UIManager:show(ConfirmBox:new{
        name = "kindleos_safe",
        other_buttons = extra,
        text = text,
        ok_text = _("Open KindleOS"),
        cancel_text = _("Stay in KOReader"),
        ok_callback = function() Safe.leave(); if open_kindleos then open_kindleos() end end,
    })
end

--- Put the "KindleOS Safe Mode" book next to the "KindleOS" book, when it is missing. Only where the KindleOS book is
--- (that shows this Kindle runs such books). Returns true when it was added.
function Safe.install_launcher(docs)
    docs = docs or Safe.DOCS
    if lfs.attributes(docs .. "/KindleOS.sh", "mode") ~= "file" then return false end
    local path = docs .. "/" .. Safe.LAUNCHER_NAME
    if lfs.attributes(path, "mode") then return false end
    local h = io.open(path, "w")
    if not h then return false end
    h:write(Safe.LAUNCHER)
    h:close()
    os.execute("chmod +x '" .. path:gsub("'", "'\\''") .. "' 2>/dev/null")
    return true
end

return Safe
