-- KindleOS > Settings, grouped like the Kindle's own Settings: Wi-Fi, Screen, Reading, Sleep and power, Language and
-- time, Storage, Security, KindleOS, Apps, and About. Every row here changes something for real on this Kindle.
-- What only Amazon's own Settings app can change (Amazon account, registration, Whispersync, reset) is one tap away:
-- "Kindle's own Settings app".
local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local TextViewer = require("ui/widget/textviewer")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local S = {}

local function on_off(b) return b and _("On") or _("Off") end
local function flag(key, default)
    local v = G_reader_settings:readSetting(key)
    if v == nil then return default end
    return v == true
end
local function set_flag(key, v) G_reader_settings:saveSetting(key, v); G_reader_settings:flush() end
S.flag = flag

local function tell(text, secs) UIManager:show(InfoMessage:new{ text = text, timeout = secs or 4 }) end
local function row(text, cb) return { { text = text, callback = cb } } end

--- One list of rows with a title; again() reopens it (to show new values).
local function list(name, title, build)
    local dialog
    local function again() UIManager:close(dialog); S["open_" .. name]() end
    dialog = ButtonDialog:new{ name = "kindleos_settings_" .. name, title = title, title_align = "center", buttons = build(again, function() UIManager:close(dialog) end) }
    UIManager:show(dialog)
    return dialog
end

-- a setting the website can also change (settings_apply.lua does the work, with the same checks)
local function apply(key, value)
    local Apply = require("kindleos.settings_apply")
    local r = Apply.apply_all({ [key] = value })
    if #r.rejected > 0 then tell(r.rejected[1].error) return false end
    if #r.restart > 0 then tell(_("Saved. It is used after KOReader restarts (Settings > Sleep and power > Restart KOReader)."), 5) end
    return true
end
local function current(key) return require("kindleos.settings_apply").current(key) end

-- ---------------------------------------------------------------------------------------------
-- the Kindle outside KOReader
-- ---------------------------------------------------------------------------------------------
function S.open_kindle_settings()
    local Kindle = require("kindleos.kindle")
    UIManager:show(ConfirmBox:new{
        text = _("Open the Kindle's own Settings app?\n\nKindleOS closes and Amazon's Settings app opens: Amazon account, registration, Whispersync, device passcode, reset, and the rest. Tap the KindleOS book to come back."),
        ok_text = _("Open"),
        ok_callback = function() Kindle.open_app(Kindle.SETTINGS_APP) end,
    })
end

function S.open_jobman()
    local Kindle = require("kindleos.kindle")
    local how = Kindle.find_jobman()
    if not how then
        return UIManager:show(TextViewer:new{
            title = _("Jobman not found"),
            text = _("KindleOS could not find out how to open Jobman on this Kindle.\n\nOpen Terminal and run this, then send the result to the person who helps you with KindleOS:\n\n/var/local/kmc/bin/kpm list; ls /etc/upstart; grep -a -o -i 'app://[A-Za-z0-9._/-]*' /var/local/appreg.db | sort -u | grep -i -E 'job|kpm'"),
        })
    end
    UIManager:show(ConfirmBox:new{
        text = _("Open Jobman?\n\nKindleOS closes and Jobman opens. Tap the KindleOS book to come back."),
        ok_text = _("Open"),
        ok_callback = function() Kindle.open_jobman() end,
    })
end

local function about()
    local i = require("kindleos.kindle").info()
    local lines = {}
    local function add(k, v) if v ~= nil and v ~= "" then lines[#lines + 1] = k .. ": " .. tostring(v) end end
    add(_("KindleOS"), i.kindleos)
    add(_("KOReader"), i.koreader)
    add(_("Kindle software"), i.firmware)
    add(_("Model"), i.model)
    if i.battery then add(_("Battery"), i.battery .. "%" .. (i.charging and (" (" .. _("charging") .. ")") or "")) end
    if i.free and i.total then add(_("Free space"), string.format("%.1f GB of %.1f GB", i.free / 1e9, i.total / 1e9)) end
    UIManager:show(TextViewer:new{ name = "kindleos_about", title = _("About this Kindle"), text = table.concat(lines, "\n") })
end

-- ---------------------------------------------------------------------------------------------
-- sections
-- ---------------------------------------------------------------------------------------------
function S.open_wifi()
    local Panel = require("kindleos.statuspanel")
    return list("wifi", _("Wi-Fi and network"), function(again, close)
        return {
            row(Panel:wifiText(), function() Panel.toggle_wifi(); UIManager:scheduleIn(1.5, again) end),
            row(_("Choose a Wi-Fi network") .. "  ›", function()
                close()
                pcall(function() require("ui/network/manager"):reconnectOrShowNetworkMenu(nil, true) end)
            end),
            row(_("Finish downloads when Wi-Fi comes back") .. ": " .. on_off(flag("kindleos_resume_on_wifi", true)), function()
                set_flag("kindleos_resume_on_wifi", not flag("kindleos_resume_on_wifi", true)); again()
            end),
            row(_("Website connection") .. "  ›", function() close(); require("kindleos.sync_ui").open() end),
            row(_("Why can't I connect?") .. "  ›", function() close(); require("kindleos.netcheck").open() end),
        }
    end)
end

function S.open_screen()
    local Panel = require("kindleos.statuspanel")
    return list("screen", _("Screen"), function(again, close)
        local bg = G_reader_settings:readSetting("kindleos_home_background")
        return {
            row(Panel:nightText(), function() close(); Panel.toggle_night_mode(); UIManager:scheduleIn(0.4, S.open_screen) end),
            row(_("Brightness") .. "  ›", function() close(); UIManager:broadcastEvent(require("ui/event"):new("ShowFlDialog")) end),
            row(_("Home screen background") .. ": " .. (bg and bg:match("([^/]+)$") or _("none")) .. "  ›", function() close(); S.choose_background(S.open_screen) end),
            row(_("Screen refresh (ghosting)") .. "  ›", function() close(); require("kindleos.refresh_ui").open() end),
            row(_("Gentler screen updates while scrolling") .. ": " .. on_off(current("low_pan_rate") == true), function()
                apply("low_pan_rate", current("low_pan_rate") ~= true); again()
            end),
        }
    end)
end

function S.open_reading()
    return list("reading", _("Reading"), function(again, close)
        local size = current("copt_font_size") or 22
        return {
            row(_("Simple reader in books") .. ": " .. on_off(G_reader_settings:nilOrTrue("kindleos_simple_reader")), function()
                set_flag("kindleos_simple_reader", not G_reader_settings:nilOrTrue("kindleos_simple_reader")); again()
            end),
            row(_("Default font size for new books") .. ": " .. tostring(size) .. "  ›", function()
                close()
                local d
                local rows, r = {}, {}
                for __, v in ipairs({ 16, 20, 22, 24, 26, 28, 30, 34, 38, 44 }) do
                    r[#r + 1] = { text = (v == size and "✓ " or "") .. v, callback = function() UIManager:close(d); apply("copt_font_size", v); S.open_reading() end }
                    if #r == 5 then rows[#rows + 1] = r; r = {} end
                end
                d = ButtonDialog:new{ title = _("Default font size for new books"), buttons = rows }
                UIManager:show(d)
            end),
            row(_("Open the next chapter when one finishes") .. ": " .. on_off(current("auto_open_next") == true), function()
                apply("auto_open_next", current("auto_open_next") ~= true); again()
            end),
            row(_("Manga: hold a panel to zoom into it") .. ": " .. on_off(G_reader_settings:nilOrTrue("kindleos_panel_zoom")), function()
                set_flag("kindleos_panel_zoom", not G_reader_settings:nilOrTrue("kindleos_panel_zoom")); again()
            end),
        }
    end)
end

function S.open_power()
    return list("power", _("Sleep and power"), function(again, close)
        local secs = current("auto_suspend_timeout_seconds") or 15 * 60
        return {
            row(_("Go to sleep after") .. ": " .. math.floor(secs / 60) .. " " .. _("min") .. "  ›", function()
                close()
                local d
                local rows, r = {}, {}
                for __, m in ipairs({ 5, 10, 15, 30, 60 }) do
                    r[#r + 1] = { text = (m * 60 == secs and "✓ " or "") .. m .. " " .. _("min"), callback = function()
                        UIManager:close(d); apply("auto_suspend_timeout_seconds", m * 60); S.open_power()
                    end }
                end
                rows[1] = r
                d = ButtonDialog:new{ title = _("Go to sleep after"), buttons = rows }
                UIManager:show(d)
            end),
            row(_("Show the word \"Sleeping\" on the sleep screen") .. ": " .. on_off(current("screensaver_show_message") == true), function()
                apply("screensaver_show_message", current("screensaver_show_message") ~= true); again()
            end),
            row(_("Sleep screen pictures") .. "  ›", function() close(); require("kindleos.wallpapers_ui").open() end),
            row(_("Battery saver") .. "  ›", function() close(); require("kindleos.battery_ui").open() end),
            row(_("Restart KOReader"), function() close(); require("kindleos.update_ui").restart_now() end),
            row(_("Restart the Kindle"), function()
                close()
                UIManager:show(ConfirmBox:new{
                    text = _("Restart the whole Kindle now?\n\nIt takes about a minute. Tap the KindleOS book afterwards."),
                    ok_text = _("Restart"),
                    ok_callback = function() require("kindleos.kindle").reboot() end,
                })
            end),
        }
    end)
end

function S.open_language()
    return list("language", _("Language and time"), function(again, close)
        local Prayer = require("kindleos.prayer")
        local city = Prayer.city()
        local langs = require("kindleos.settings_apply").def("language").choices
        local cur = current("language") or "C"
        local cur_label = cur
        for __, c in ipairs(langs) do if c.value == cur then cur_label = c.label end end
        return {
            row(_("Menu language") .. ": " .. cur_label .. "  ›", function()
                close()
                local d
                local rows = {}
                for __, c in ipairs(langs) do
                    rows[#rows + 1] = { { text = (c.value == cur and "✓ " or "") .. c.label, callback = function()
                        UIManager:close(d); apply("language", c.value); S.open_language()
                    end } }
                end
                d = ButtonDialog:new{ title = _("Menu language"), buttons = rows }
                UIManager:show(d)
            end),
            row(_("12-hour clock") .. ": " .. on_off(G_reader_settings:isTrue("twelve_hour_clock")), function()
                set_flag("twelve_hour_clock", not G_reader_settings:isTrue("twelve_hour_clock")); again()
            end),
            row(_("Prayer times") .. ": " .. (city and city[1] or _("off")) .. "  ›", function() close(); Prayer.choose_city(S.open_language) end),
            row(_("Prayer times method") .. "  ›", function() close(); Prayer.choose_method(S.open_language) end),
            row(_("Today's prayer times") .. "  ›", function() close(); Prayer.show_today() end),
        }
    end)
end

function S.open_storage()
    return list("storage", _("Storage"), function(again, close)
        local i = require("kindleos.kindle").info()
        local free = (i.free and i.total) and string.format(_("Free: %.1f GB of %.1f GB"), i.free / 1e9, i.total / 1e9) or _("Free space: unknown")
        return {
            row(free, function() end),
            row(_("Biggest books (delete from here)") .. "  ›", function() close(); S.biggest_books() end),
            row(_("Finished books and copies") .. "  ›", function() close(); require("kindleos.storage_ui").open_cleaner() end),
            row(_("Bin (deleted books)") .. "  ›", function() close(); require("kindleos.storage_ui").open_bin() end),
        }
    end)
end

function S.open_security()
    local Pin = require("kindleos.pin")
    return list("security", _("Security"), function(again, close)
        return {
            row(Pin.is_set() and (_("KindleOS PIN") .. ": " .. _("On") .. "  -  " .. _("change or remove")) or (_("KindleOS PIN") .. ": " .. _("Off") .. "  -  " .. _("set one")), function()
                close()
                if not Pin.is_set() then return Pin.choose(S.open_security) end
                local d
                d = ButtonDialog:new{ title = _("KindleOS PIN"), buttons = {
                    { { text = _("Change PIN"), callback = function()
                        UIManager:close(d); Pin.unlocked = false
                        Pin.ask(function() Pin.choose(S.open_security) end, S.open_security, _("Type your current PIN."))
                    end } },
                    { { text = _("Remove PIN"), callback = function()
                        UIManager:close(d); Pin.unlocked = false
                        Pin.ask(function() Pin.remove(); tell(_("PIN removed.")); S.open_security() end, S.open_security, _("Type your current PIN."))
                    end } },
                } }
                UIManager:show(d)
            end),
            row(_("Passcode for the whole Kindle") .. "  ›", function() close(); S.open_kindle_settings() end),
        }
    end)
end

function S.open_kindleos()
    local Home = require("kindleos.home")
    return list("kindleos", _("KindleOS"), function(again, close)
        local only = Home.kindleos_only()
        local rows = {
            row(_("KindleOS only (hide KOReader)") .. ": " .. on_off(only), function()
                set_flag("kindleos_only", not only); again()
            end),
        }
        if not only then
            rows[#rows + 1] = row(_("X button goes to") .. ": " .. (Home.x_goes_to() == "kindle" and _("Kindle home") or _("KOReader")), function()
                G_reader_settings:saveSetting("kindleos_x_goes_to", Home.x_goes_to() == "kindle" and "koreader" or "kindle")
                G_reader_settings:flush()
                again()
            end)
        end
        rows[#rows + 1] = row(_("Start KindleOS when the Kindle turns on") .. "  ›", function() close(); require("kindleos.autostart").open() end)
        rows[#rows + 1] = row(_("Sync when KindleOS opens") .. ": " .. on_off(current("kindleos_auto_sync") ~= false), function()
            apply("kindleos_auto_sync", current("kindleos_auto_sync") == false); again()
        end)
        rows[#rows + 1] = row(_("Tell me when an update is out") .. ": " .. on_off(flag("kindleos_update_notice", true)), function()
            set_flag("kindleos_update_notice", not flag("kindleos_update_notice", true)); again()
        end)
        rows[#rows + 1] = row(_("Wi-Fi off when the battery is low") .. ": " .. on_off(flag("kindleos_battery_guard", true)), function()
            set_flag("kindleos_battery_guard", not flag("kindleos_battery_guard", true)); again()
        end)
        rows[#rows + 1] = row(_("What's new") .. "  ›", function() close(); require("kindleos.notices").open_whats_new() end)
        rows[#rows + 1] = row(_("Update KindleOS") .. "  ›", function() close(); require("kindleos.update_ui").open() end)
        return rows
    end)
end

function S.open_apps()
    return list("apps", _("Apps"), function(again, close)
        return {
            row(_("Jobman") .. "  ›", function() close(); S.open_jobman() end),
            row(_("Kindle's own Settings app") .. "  ›", function() close(); S.open_kindle_settings() end),
        }
    end)
end

--- KindleOS > Settings (the list of sections). opts.home: the home screen.
function S.open(opts)
    S.home = opts and opts.home or S.home
    local dialog
    local function go(fn) return function() UIManager:close(dialog); fn() end end
    dialog = ButtonDialog:new{
        name = "kindleos_settings",
        title = _("Settings"),
        title_align = "center",
        buttons = {
            row(_("Wi-Fi and network") .. "  ›", go(S.open_wifi)),
            row(_("Screen") .. "  ›", go(S.open_screen)),
            row(_("Reading") .. "  ›", go(S.open_reading)),
            row(_("Sleep and power") .. "  ›", go(S.open_power)),
            row(_("Language and time") .. "  ›", go(S.open_language)),
            row(_("Storage") .. "  ›", go(S.open_storage)),
            row(_("Security") .. "  ›", go(S.open_security)),
            row(_("KindleOS") .. "  ›", go(S.open_kindleos)),
            row(_("Apps (Jobman, Kindle settings)") .. "  ›", go(S.open_apps)),
            row(_("About this Kindle"), go(about)),
        },
    }
    UIManager:show(dialog)
    return dialog
end

-- ---------------------------------------------------------------------------------------------
-- pickers
-- ---------------------------------------------------------------------------------------------
--- Home screen background: one of your wallpapers, or none.
function S.choose_background(after)
    local W = require("kindleos.wallpapers")
    local d
    local rows = { { { text = _("None (white)"), callback = function()
        UIManager:close(d); G_reader_settings:delSetting("kindleos_home_background"); G_reader_settings:flush()
        S.refresh_home(); if after then after() end
    end } } }
    for __, path in ipairs(W.list()) do
        rows[#rows + 1] = { { text = path:match("([^/]+)$"), callback = function()
            UIManager:close(d); G_reader_settings:saveSetting("kindleos_home_background", path); G_reader_settings:flush()
            S.refresh_home(); if after then after() end
        end } }
    end
    if #rows == 1 then rows[#rows + 1] = { { text = _("(No wallpapers yet: make some on the website)"), callback = function() end } } end
    d = ButtonDialog:new{ name = "kindleos_background", title = _("Home screen background"), buttons = rows }
    UIManager:show(d)
end

--- Rebuild the home screen (after a change that shows on it).
function S.refresh_home()
    local Home = require("kindleos.home")
    for __, w in ipairs(UIManager._window_stack) do
        if w.widget and w.widget.name == "kindleos_home" then
            local old = w.widget
            UIManager:close(old)
            UIManager:show(Home:new{})
            return
        end
    end
end

--- The biggest books in the library: tap one to delete it.
function S.biggest_books()
    local Library = require("kindleos.library")
    local files = {}
    for __, shelf in ipairs(Library.shelves()) do
        for __, f in ipairs(shelf.files) do files[#files + 1] = f end
    end
    table.sort(files, function(a, b) return (a.size or 0) > (b.size or 0) end)
    local d
    local rows = {}
    for k = 1, math.min(12, #files) do
        local f = files[k]
        rows[#rows + 1] = { { text = string.format("%s  (%.0f MB)", f.title, (f.size or 0) / 1048576), callback = function()
            UIManager:close(d)
            UIManager:show(ConfirmBox:new{
                text = string.format(_("Delete \"%s\" from this Kindle?\n\nIt waits 7 days in the bin (Settings > Storage)."), f.title),
                ok_text = _("Delete"),
                ok_callback = function()
                    local ok, why = require("kindleos.bookfile").delete(f.path)
                    if not ok then tell(why) end
                    S.biggest_books()
                end,
            })
        end } }
    end
    if #rows == 0 then rows[1] = { { text = _("No books yet."), callback = function() UIManager:close(d) end } } end
    d = ButtonDialog:new{ name = "kindleos_biggest", title = _("Biggest books"), buttons = rows }
    UIManager:show(d)
end

return S
