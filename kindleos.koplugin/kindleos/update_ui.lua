-- KindleOS > Update. Only does anything when you press a button here.
local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local InfoMessage = require("ui/widget/infomessage")
local NetworkMgr = require("ui/network/manager")
local UIManager = require("ui/uimanager")
local Update = require("kindleos.update")
local _ = require("gettext")

local UI = {}

local function say(text)
    UIManager:show(InfoMessage:new{ text = text })
end

--- Restart KOReader right now, with no second question (the earlier extra "Restart now" box looked like nothing happened).
--- Normal route: KOReader's own Restart event (saves everything, then quits). If KOReader is still running two
--- seconds later, quit with the "restart" exit code ourselves. (KOReader's launcher script starts it again; if it does not,
--- you are simply back at the Kindle home screen and tapping KindleOS starts the new version.)
function UI.restart_now()
    UIManager:show(InfoMessage:new{ text = _("Restarting KOReader...\nIf nothing happens, tap the KindleOS book again."), timeout = 10 })
    UIManager:forceRePaint()
    UIManager:scheduleIn(0.5, function()
        pcall(function() UIManager:broadcastEvent(require("ui/event"):new("Restart")) end)
    end)
    UIManager:scheduleIn(3, function() UIManager:restartKOReader() end)
end

local function installed(info)
    UIManager:show(ConfirmBox:new{
        text = string.format(_("KindleOS is now version %s.\nKOReader has to restart to use it."), info.version),
        ok_text = _("Restart now"),
        cancel_text = _("Later"),
        ok_callback = function() UI.restart_now() end,
    })
end

--- Download and install, with a Cancel button while it downloads (nothing is changed when you cancel).
function UI.install(info)
    require("kindleos.busy").run(string.format(_("Downloading KindleOS %s..."), info.version), function(job)
        return { Update.install(info, function(text, final)
            if final then job:no_cancel(text) else job:say(text) end
        end, job:poller()) }
    end, function(ran, r)
        if not ran then return say(_("Something unexpected went wrong: ") .. tostring(r)) end
        local ok, err = r[1], r[2]
        if ok then
            pcall(function() require("kindleos.notices").remember_update(info.version, info.notes) end)
            return installed(info)
        end
        if err == Update.CANCELLED then return say(_("Update cancelled. Nothing was changed.")) end
        say(err)
    end)
end

local function show_check(r)
    if r.cancelled then return end
    if r.error then return say(r.error) end
    if r.state == "none" then return say(_("No update is available yet.")) end
    if r.state == "same" then return say(string.format(_("You have the latest version (%s)."), Update.version())) end
    if r.state == "older" then
        return say(string.format(_("Your website has an older version (%s) than the one you have (%s). Nothing to do."), r.info.version, Update.version()))
    end
    local notes = r.info.notes ~= "" and ("\n\n" .. r.info.notes) or ""
    UIManager:show(ConfirmBox:new{
        text = string.format(_("KindleOS %s is ready (you have %s).%s\n\nUpdate now? Your saved games, wallpapers and settings stay as they are."),
            r.info.version, Update.version(), notes),
        ok_text = _("Update"),
        cancel_text = _("Not now"),
        ok_callback = function() UI.install(r.info) end,
    })
end

function UI.check()
    if not Update.key() then
        say(_("This Kindle has no update key yet. Run install_to_kindle.sh from your computer once; it copies your key here."))
        return
    end
    NetworkMgr:runWhenOnline(function()
        require("kindleos.busy").run(_("Looking for an update..."), function(job)
            return Update.check(job:poller())
        end, function(ran, r)
            if not ran then return say(_("Something unexpected went wrong: ") .. tostring(r)) end
            show_check(r)
        end)
    end)
end

function UI.rollback()
    local previous = Update.backup_version()
    if not previous then return say(_("There is no previous version to go back to.")) end
    UIManager:show(ConfirmBox:new{
        text = string.format(_("Go back to KindleOS %s? KOReader restarts afterwards."), previous),
        ok_text = _("Go back"),
        ok_callback = function()
            local ok, err = Update.rollback()
            if not ok then return say(err) end
            UI.restart_now()
        end,
    })
end

function UI.open()
    local dialog
    local previous = Update.backup_version()
    local buttons = { { { text = _("Check for an update"), callback = function() UIManager:close(dialog); UI.check() end } } }
    if previous then
        buttons[#buttons + 1] = { { text = string.format(_("Go back to version %s"), previous), callback = function() UIManager:close(dialog); UI.rollback() end } }
    end
    buttons[#buttons + 1] = { { text = _("Close"), callback = function() UIManager:close(dialog) end } }
    dialog = ButtonDialog:new{
        title = string.format(_("KindleOS %s"), Update.version()) .. "\n" .. _("Updates only install when you tap Update here."),
        title_align = "center",
        buttons = buttons,
    }
    UIManager:show(dialog)
end

return UI
