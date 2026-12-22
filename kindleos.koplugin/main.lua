-- KindleOS plugin for KOReader.
--   * adds "KindleOS" to the Tools menu
--   * opens the KindleOS home screen right at start-up when the launcher book asked for it
--     (the launcher script creates the flag file <koreader data folder>/kindleos_open_home)
local DataStorage = require("datastorage")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local lfs = require("libs/libkoreader-lfs")
local _ = require("gettext")

local KindleOS = WidgetContainer:extend{
    name = "kindleos",
    is_doc_only = false,
}

local function flag_path()
    return DataStorage:getDataDir() .. "/kindleos_open_home"
end

local opened_this_session = false
local safe_notice_shown = false

-- before the file browser or the library lists anything
pcall(function() require("kindleos.formats").register() end)

function KindleOS:init()
    self.ui.menu:registerToMainMenu(self)
    pcall(function() require("kindleos.background").start() end)
    -- safe mode (the "KindleOS Safe Mode" book, or KindleOS did not finish opening last time): plain KOReader
    local safe = nil
    pcall(function() safe = require("kindleos.safe").state() end)
    if safe then
        if not self.ui.document and not safe_notice_shown then
            safe_notice_shown = true
            UIManager:nextTick(function() require("kindleos.safe").notice(function() self:openHome() end) end)
        end
        return
    end
    -- a book is open: give it the simple KindleOS menu (and nothing else of the home screen)
    if self.ui.document then
        pcall(function() require("kindleos.reader").attach(self.ui) end)
        pcall(function() require("kindleos.firstseen").attach(self.ui) end)
        return
    end
    -- leaving for the Kindle's home screen: KOReader is closing, open nothing
    if package.loaded["kindleos.kindle"] and package.loaded["kindleos.kindle"].exiting then return end
    -- a book opened from the Continue reading row was just closed: back to KindleOS, not the file browser
    local Home = package.loaded["kindleos.home"]
    if Home and Home.return_after_reading then
        Home.return_after_reading = false
        opened_this_session = true
        UIManager:nextTick(function() self:openHome() end)
        return
    end
    -- a book opened from My library was just closed: go back to the library, not to the file browser
    local Library = package.loaded["kindleos.library"]
    if Library and Library.return_after_reading then
        Library.return_after_reading = false
        UIManager:nextTick(function()
            local Pin = require("kindleos.pin")
            if Pin.needed() then
                return Pin.ask(function() Library.open() end, function() require("kindleos.kindle").exit_to_kindle() end)
            end
            Library.open()
        end)
        opened_this_session = true
        return
    end
    local flag = lfs.attributes(flag_path())
    local want = false
    if flag and flag.mode == "file" then
        os.remove(flag_path()) -- one-shot: the next normal KOReader start is untouched
        -- a flag left over from an old launch (for example KOReader reopened a book) must not pop up later
        want = os.time() - flag.modification < 120
    end
    -- setting from the website: open KindleOS every time KOReader starts (once per run)
    if not want and not opened_this_session and G_reader_settings:isTrue("kindleos_open_on_start") then want = true end
    -- KindleOS only (Settings > KindleOS): KOReader's file browser never shows; KindleOS opens on top of it every time
    if G_reader_settings:nilOrTrue("kindleos_only") and not self.ui.kindleos_browse then
        UIManager:nextTick(function() self:openHome() end)
        opened_this_session = true
        return
    end
    if want and not opened_this_session then
        opened_this_session = true
        UIManager:nextTick(function() self:openHome() end)
    end
end

--- The charger was connected or disconnected: notice charging that does not work.
local last_plug
local function plug(state)
    if last_plug == state then return end -- every copy of the plugin hears the same event
    last_plug = state
    pcall(function() require("kindleos.power").plug_event(state) end)
end
function KindleOS:onCharging() plug(true) end
function KindleOS:onNotCharging() plug(false) end

--- The Kindle goes to sleep: a PIN is asked again when it wakes up (if KindleOS is on screen).
function KindleOS:onSuspend()
    pcall(function() require("kindleos.pin").lock() end)
end

--- The Kindle woke up from sleep: ask the PIN if KindleOS is on screen; sync in the background if it is due.
function KindleOS:onResume()
    pcall(function()
        local Pin = require("kindleos.pin")
        if Pin.needed() and require("kindleos.home").visible() then
            Pin.ask(function() end, function() require("kindleos.kindle").exit_to_kindle() end)
        end
    end)
    pcall(function() require("kindleos.background").on_resume() end)
end

--- Wi-Fi just connected: an unfinished download (cut off when Wi-Fi went away) is finished in the background.
--- Not after you pressed Cancel, and at most once every 5 minutes. (Settings > Finish downloads when Wi-Fi comes back)
local last_resume = 0
function KindleOS:onNetworkConnected()
    pcall(function()
        if not require("kindleos.settings_ui").flag("kindleos_resume_on_wifi", true) then return end
        if os.time() - last_resume < 300 then return end
        local Sync = require("kindleos.sync")
        if not Sync.is_configured() or Sync.last_cancelled() or not Sync.has_unfinished() then return end
        last_resume = os.time()
        UIManager:scheduleIn(3, function() -- let the connection settle first
            local Home = package.loaded["kindleos.home"]
            require("kindleos.sync_ui").run({ silent = true })
            if Home then pcall(function()
                for __, w in ipairs(UIManager._window_stack) do
                    if w.widget and w.widget.name == "kindleos_home" then w.widget:refreshStatus() end
                end
            end) end
        end)
    end)
end

--- A book finished opening: clear the ghost of the screen before it.
function KindleOS:onReaderReady()
    require("kindleos.refresh").opened("books", 0.3)
end

function KindleOS:openHome()
    -- a PIN is set: ask first; giving up goes back to the Kindle
    local Pin = require("kindleos.pin")
    if Pin.needed() then
        return Pin.ask(function() self:openHome() end, function() require("kindleos.kindle").exit_to_kindle() end)
    end
    if package.loaded["kindleos.home"] and package.loaded["kindleos.home"].visible() then return end
    local Safe = require("kindleos.safe")
    Safe.starting() -- if KindleOS crashes before it is fine, the next start is in safe mode
    local Home = require("kindleos.home")
    local home = Home:new{}
    UIManager:show(home)
    require("kindleos.refresh").opened("home")
    UIManager:scheduleIn(3, function() Safe.fine() end)
    pcall(function() Safe.install_launcher() end) -- the "KindleOS Safe Mode" book next to the KindleOS book
    pcall(function() require("kindleos.notices").on_home_open() end)
    pcall(function() require("kindleos.power").guard() end)
    pcall(function() require("kindleos.bin").purge() end)
    -- once connected, sync by itself when KindleOS opens (unless switched off), but only if Wi-Fi is already on
    if G_reader_settings:nilOrTrue("kindleos_auto_sync") then
        UIManager:scheduleIn(1.5, function()
            local Sync = require("kindleos.sync")
            local NetworkMgr = require("ui/network/manager")
            local ok, online = pcall(function() return NetworkMgr:isOnline() end)
            -- not again when you only came back to the home screen a moment later
            local recent = Sync.is_configured() and os.time() - (Sync.config().last_time or 0) < 10 * 60
            if Sync.is_configured() and ok and online and not recent then
                require("kindleos.sync_ui").run({ silent = true, after = function() pcall(home.refreshStatus, home) end })
            end
        end)
    end
end

function KindleOS:addToMainMenu(menu_items)
    menu_items.kindleos = {
        text = _("KindleOS"),
        sorting_hint = "tools",
        callback = function() self:openHome() end,
    }
end

return KindleOS
