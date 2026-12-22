-- KindleOS > Sync with my website
local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local InfoMessage = require("ui/widget/infomessage")
local JSON = require("json")
local InputDialog = require("ui/widget/inputdialog")
local MultiInputDialog = require("ui/widget/multiinputdialog")
local Background = require("kindleos.background")
local Pair = require("kindleos.pair")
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

--- After a sync: the summary, a re-pair offer, a restart question. Returns result.
local function finished(result, opts)
    if opts.after then pcall(opts.after, result) end
    if result.cancelled then
        UIManager:show(InfoMessage:new{ text = table.concat(U.summary_lines(result), "\n"), timeout = 5 })
        return result
    end
    -- The website no longer accepts what this Kindle saved (for example it was switched to the no-password mode):
    -- if it can pair, show the code right away instead of just saying "wrong password".
    if result.refused and not opts.silent and not opts.no_repair then
        local server = Sync.config().server
        local session = server and Pair.start(server)
        if session then
            UI.pair_with(server, { after = opts.after_repair }, session)
            UIManager:show(InfoMessage:new{ text = _("This website now works without a password. Type the code shown here on the website's Kindle tab to link this Kindle again."), timeout = 6 })
            return result
        end
    end
    local needs_attention = result.error or #result.failed > 0 or #result.restart_needed > 0
    if opts.silent and not needs_attention then
        if #result.downloaded > 0 then
            UIManager:show(Notification:new{ text = string.format(_("KindleOS: %d new file(s) from your website"), #result.downloaded) })
        end
        return result
    end
    local lines = U.summary_lines(result)
    for __, n in ipairs(result.notes or {}) do lines[#lines + 1] = n end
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

local function crashed(err)
    return { ok = false, error = "Something unexpected went wrong: " .. tostring(err),
        downloaded = {}, skipped = {}, failed = {}, applied = {}, later = {}, restart_needed = {}, notes = {} }
end

--- Run a sync. opts.silent: in the background, no messages unless something needs attention (returns the result).
--- Otherwise it shows its progress with a Cancel button (see busy.lua). Returns the result either way.
--- opts.after: called when it is finished (to refresh the screen).
function UI.run(opts)
    opts = opts or {}
    if opts.silent then
        -- silent until a file has to be downloaded: then say so, with Cancel (the screen cannot react otherwise)
        local job
        local ran, result = pcall(Sync.run, function(p)
            if p.stage == "file" then
                local text = string.format(_("Downloading %d of %d:\n%s"), p.i, p.n, p.name)
                if job then job:say(text) else job = require("kindleos.busy").start(text) end
            end
        end, function() return job ~= nil and job:cancelled() end)
        if job then job:close() end
        return finished(ran and result or crashed(result), opts)
    end
    local out
    require("kindleos.busy").run(_("Syncing with your website..."), function(job)
        local started, shown_at, from = nil, 0, 0
        return Sync.run(function(p)
            if p.stage == "file" then
                started, shown_at, from = os.time(), os.time(), nil
                local mb = p.size and p.size >= 1048576 and string.format(" (%.0f MB)", p.size / 1048576) or ""
                job:say(string.format(_("Downloading %d of %d:\n%s%s"), p.i, p.n, p.name, mb))
            elseif p.stage == "bytes" and os.time() - shown_at >= 2 then
                -- every 2 seconds at most (each change repaints the e-ink screen)
                shown_at = os.time()
                from = from or p.done
                job:say(string.format(_("Downloading %d of %d:\n%s\n\n%s"), p.i, p.n, p.name,
                    U.progress_line(p.done, p.size, p.done - from, os.time() - started)))
            end
        end, job:poller())
    end, function(ok, result)
        out = finished(ok and result or crashed(result), opts)
    end)
    return out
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

--- Pair with a shared website that has no password: show a code, you type it on the website.
--- `opts` is for tests: { server = address (skips the question), interval = seconds between questions }.
function UI.pair(opts)
    opts = opts or {}
    local function with_server(address)
        local server, err = U.normalize_server(address)
        if not server then return UIManager:show(InfoMessage:new{ text = err }) end
        NetworkMgr:runWhenOnline(function() UI.pair_with(server, opts) end)
    end
    if opts.server then return with_server(opts.server) end
    local dialog
    dialog = InputDialog:new{
        title = _("Website address (no password needed)"),
        input = Sync.config().server or "", input_hint = _("my-site.vercel.app"),
        buttons = { {
            { text = _("Cancel"), callback = function() UIManager:close(dialog) end },
            { text = _("Next"), is_enter_default = true, callback = function()
                local address = dialog:getInputText()
                UIManager:close(dialog)
                with_server(address)
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function UI.pair_with(server, opts, existing)
    opts = opts or {}
    local session, err = existing, nil
    if not session then session, err = Pair.start(server) end
    if not session then return UIManager:show(InfoMessage:new{ text = err, timeout = 8 }) end
    UI._pair_session = session
    local dialog, finished
    local started = os.time()
    local function stop()
        finished = true
        if UI._pair_tick then UIManager:unschedule(UI._pair_tick) end
        if dialog then UIManager:close(dialog) end
    end
    dialog = ButtonDialog:new{
        title = _("Open the website in your browser, go to the Kindle tab and type this code:") .. "\n\n" .. Pair.pretty(session.code) .. "\n\n" .. _("Waiting for you..."),
        title_align = "center",
        buttons = { { { text = _("Cancel"), callback = stop } } },
    }
    UIManager:show(dialog)
    UI._pair_tick = function()
        if finished then return end
        local key, why, kind = Pair.poll(server, session)
        if key == "pending" then
            if os.time() - started > 10 * 60 then stop(); return UIManager:show(InfoMessage:new{ text = _("The code ran out. Start again to get a new one."), timeout = 8 }) end
            return UIManager:scheduleIn(opts.interval or 3, UI._pair_tick)
        end
        stop()
        if not key then return UIManager:show(InfoMessage:new{ text = why, timeout = 8 }) end
        local ok, serr = Sync.set_credentials(server, key)
        if not ok then return UIManager:show(InfoMessage:new{ text = serr, timeout = 8 }) end
        UIManager:show(InfoMessage:new{ text = _("Linked! Your Kindle will sync with this website now."), timeout = 4 })
        if opts.after then pcall(opts.after) else UIManager:scheduleIn(1, function() UI.sync_now() end) end
    end
    UIManager:scheduleIn(opts.interval or 3, UI._pair_tick)
    return session
end

function UI.open()
    local dialog
    dialog = ButtonDialog:new{
        title = _("Website connection") .. "\n" .. UI.status_text(),
        title_align = "center",
        buttons = {
            { { text = _("Check connection"), callback = function() UIManager:close(dialog); UI.check() end } },
            { { text = _("Sync now"), callback = function() UIManager:close(dialog); UI.sync_now() end } },
            { { text = _("Pair with a website (no password)"), callback = function() UIManager:close(dialog); UI.pair() end } },
            { { text = _("Change website or password"), callback = function() UIManager:close(dialog); UI.setup() end } },
            { { text = _("Automatic sync: ") .. _(Background.label()), callback = function()
                UIManager:close(dialog)
                Background.set_hours(Background.next_choice())
                UI.open()
            end } },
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
