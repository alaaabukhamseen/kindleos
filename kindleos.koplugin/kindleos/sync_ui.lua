-- KindleOS > Sync with my website
local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local InfoMessage = require("ui/widget/infomessage")
local JSON = require("json")
local MultiInputDialog = require("ui/widget/multiinputdialog")
local Net = require("kindleos.net")
local NetworkMgr = require("ui/network/manager")
local Notification = require("ui/widget/notification")
local Sync = require("kindleos.sync")
local TextViewer = require("ui/widget/textviewer")
local U = require("kindleos.syncutil")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local UI = {}

function UI.status_text()
    local c = Sync.config()
    local lines = {}
    lines[#lines + 1] = c.server and (_("Website: ") .. c.server) or _("Not set up yet.")
    if c.last_time then lines[#lines + 1] = _("Last sync: ") .. os.date("%Y-%m-%d %H:%M", c.last_time) end
    return table.concat(lines, "\n")
end

--- One short line for the home screen.
function UI.home_status()
    local c = Sync.config()
    if not Sync.is_configured() then return _("Not connected to a website yet.") end
    local line = _("Connected to ") .. (U.host_of(c.server) or "?")
    if c.last_time then line = line .. "  -  " .. _("synced ") .. U.ago(os.time() - c.last_time) end
    return line
end

--- on_saved: what to do after the login is saved (default: show the connection menu).
function UI.setup(on_saved)
    local c = Sync.config()
    local dialog
    dialog = MultiInputDialog:new{
        title = _("Connect to your website"),
        fields = {
            { text = c.server or "", hint = _("Website address, like my-site.vercel.app") },
            { text = c.password or "", hint = _("Kindle password"), text_type = "password" },
        },
        buttons = { {
            { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = _("Save"), callback = function()
                local f = dialog:getFields()
                local ok, err = Sync.set_credentials(f[1], f[2])
                if not ok then
                    UIManager:show(InfoMessage:new{ text = err })
                    return
                end
                UIManager:close(dialog)
                if on_saved then on_saved() else UI.open() end
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

--- Run a sync with on-screen progress. opts.silent: no messages unless something needs attention.
--- opts.after: called when it is finished (to refresh the screen).
function UI.run(opts)
    opts = opts or {}
    local shown
    local function say(text)
        if opts.silent then return end
        if shown then UIManager:close(shown) end
        shown = InfoMessage:new{ text = text }
        UIManager:show(shown)
        UIManager:forceRePaint()
    end
    say(_("Syncing with your website..."))
    local ran, result = pcall(Sync.run, function(p)
        if p.stage == "file" then say(string.format(_("Downloading %d of %d:\n%s"), p.i, p.n, p.name)) end
    end)
    if shown then UIManager:close(shown) end
    if not ran then -- never leave "Syncing..." on screen after an unexpected error
        result = { ok = false, error = "Something unexpected went wrong: " .. tostring(result),
            downloaded = {}, skipped = {}, failed = {}, applied = {}, later = {}, restart_needed = {}, notes = {} }
    end

    if opts.after then pcall(opts.after, result) end
    local needs_attention = result.error or #result.failed > 0 or #result.restart_needed > 0
    if opts.silent and not needs_attention then
        if #result.downloaded > 0 then
            UIManager:show(Notification:new{ text = string.format(_("KindleOS: %d new file(s) from your website"), #result.downloaded) })
        end
        return result
    end
    local lines = U.summary_lines(result)
    for _, n in ipairs(result.notes or {}) do lines[#lines + 1] = n end
    UIManager:show(TextViewer:new{
        title = result.error and _("Sync did not work") or (result.ok and _("Sync done") or _("Sync finished with problems")),
        text = table.concat(lines, "\n"),
        width = math.floor(require("device").screen:getWidth() * 0.9),
    })
    if #result.restart_needed > 0 then
        UIManager:show(require("ui/widget/confirmbox"):new{
            text = _("Some settings need KOReader to restart. Restart now?"),
            ok_text = _("Restart now"),
            cancel_text = _("Later"),
            ok_callback = function() require("kindleos.update_ui").restart_now() end,
        })
    end
    return result
end

--- One tap: sync now. If no website is connected yet, ask for it first and then sync.
function UI.sync_now(after)
    if not Sync.is_configured() then
        return UI.setup(function() UI.sync_now(after) end)
    end
    NetworkMgr:runWhenOnline(function() UI.run({ after = after }) end)
end

--- A short yes/no: is the website reachable, and does it accept the Kindle password? It downloads nothing.
function UI.check()
    local cfg = Sync.config()
    if not Sync.is_configured() then
        return UI.setup(function() UI.check() end)
    end
    if UI._checking then return end
    UI._checking = true
    local host = U.host_of(cfg.server) or cfg.server
    local started = os.time()
    local wait = InfoMessage:new{ text = string.format(_("Checking %s..."), host) }
    UIManager:show(wait)
    UIManager:forceRePaint()
    local function finish(text)
        UI._checking = false
        UIManager:close(wait)
        UIManager:show(InfoMessage:new{ text = text, timeout = 8 })
    end
    local code, __, chunks = Net.request(cfg, "GET", cfg.server .. "/api/sync/ping", { block = 10, total = 15 })
    local took = math.max(0, os.time() - started)
    if code == 200 then
        local ok, data = pcall(JSON.decode, table.concat(chunks))
        if ok and type(data) == "table" and data.ok == true then
            return finish(string.format(_("Connected to %s.\nThe website answers and your Kindle password is right (%d s)."), host, took))
        end
        return finish(_("The website answered, but not in a way KindleOS understands. Update the website or KindleOS."))
    end
    local wifi_off = false
    pcall(function() wifi_off = not NetworkMgr:isWifiOn() end)
    if type(code) ~= "number" and wifi_off then
        UI._checking = false
        UIManager:close(wait)
        return UIManager:show(ConfirmBox:new{
            text = string.format(_("Could not reach %s.\n\nWi-Fi is off. Turn it on and check again?"), host),
            ok_text = _("Turn on Wi-Fi"),
            cancel_text = _("Not now"),
            ok_callback = function()
                NetworkMgr:turnOnWifiAndWaitForConnection(function() UI.check() end)
            end,
        })
    end
    finish(string.format(_("Could not check %s.\n%s"), host, Net.describe(code)))
end

function UI.open()
    local dialog
    dialog = ButtonDialog:new{
        title = _("Website connection") .. "\n" .. UI.status_text(),
        title_align = "center",
        buttons = {
            { { text = _("Check connection"), callback = function() UIManager:close(dialog); UI.check() end } },
            { { text = _("Sync now"), callback = function() UIManager:close(dialog); UI.sync_now() end } },
            { { text = _("Change website or password"), callback = function() UIManager:close(dialog); UI.setup() end } },
            { { text = _("What happened last time"), callback = function()
                UIManager:close(dialog)
                local c = Sync.config()
                UIManager:show(TextViewer:new{ title = _("Last sync"), text = c.last_text or _("Nothing yet.") })
            end } },
            { { text = _("Close"), callback = function() UIManager:close(dialog) end } },
        },
    }
    UIManager:show(dialog)
end

return UI
