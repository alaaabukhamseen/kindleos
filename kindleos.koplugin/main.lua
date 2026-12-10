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

-- before the file browser or the library lists anything
pcall(function() require("kindleos.formats").register() end)

function KindleOS:init()
    self.ui.menu:registerToMainMenu(self)
    pcall(function() require("kindleos.background").start() end)
    -- only in the file browser, never while a book is open
    if self.ui.document then return end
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
        UIManager:nextTick(function() Library.open() end)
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
    if want and not opened_this_session then
        opened_this_session = true
        UIManager:nextTick(function() self:openHome() end)
    end
end

--- The Kindle woke up from sleep: sync in the background if it is due.
function KindleOS:onResume()
    pcall(function() require("kindleos.background").on_resume() end)
end

--- A book finished opening: clear the ghost of the screen before it.
function KindleOS:onReaderReady()
    require("kindleos.refresh").opened("books", 0.3)
end

function KindleOS:openHome()
    local Home = require("kindleos.home")
    local home = Home:new{}
    UIManager:show(home)
    require("kindleos.refresh").opened("home")
    -- once connected, sync by itself when KindleOS opens (unless switched off), but only if Wi-Fi is already on
    if G_reader_settings:nilOrTrue("kindleos_auto_sync") then
        UIManager:scheduleIn(1.5, function()
            local Sync = require("kindleos.sync")
            local NetworkMgr = require("ui/network/manager")
            local ok, online = pcall(function() return NetworkMgr:isOnline() end)
            if Sync.is_configured() and ok and online then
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
