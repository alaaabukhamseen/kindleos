-- Alaa OS plugin for KOReader.
--   * adds "Alaa OS" to the Tools menu
--   * opens the Alaa OS home screen right at start-up when the launcher book asked for it
--     (the launcher script creates the flag file <koreader data folder>/alaaos_open_home)
local DataStorage = require("datastorage")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local lfs = require("libs/libkoreader-lfs")
local _ = require("gettext")

local AlaaOS = WidgetContainer:extend{
    name = "alaaos",
    is_doc_only = false,
}

local function flag_path()
    return DataStorage:getDataDir() .. "/alaaos_open_home"
end

local opened_this_session = false

function AlaaOS:init()
    self.ui.menu:registerToMainMenu(self)
    -- only in the file browser, never while a book is open
    if self.ui.document then return end
    -- a book opened from the Continue reading row was just closed: back to Alaa OS, not the file browser
    local Home = package.loaded["alaaos.home"]
    if Home and Home.return_after_reading then
        Home.return_after_reading = false
        opened_this_session = true
        UIManager:nextTick(function() self:openHome() end)
        return
    end
    -- a book opened from My library was just closed: go back to the library, not to the file browser
    local Library = package.loaded["alaaos.library"]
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
    -- setting from the website: open Alaa OS every time KOReader starts (once per run)
    if not want and not opened_this_session and G_reader_settings:isTrue("alaaos_open_on_start") then want = true end
    if want and not opened_this_session then
        opened_this_session = true
        UIManager:nextTick(function() self:openHome() end)
    end
end

--- A book finished opening: clear the ghost of the screen before it.
function AlaaOS:onReaderReady()
    require("alaaos.refresh").opened("books", 0.3)
end

function AlaaOS:openHome()
    local Home = require("alaaos.home")
    local home = Home:new{}
    UIManager:show(home)
    require("alaaos.refresh").opened("home")
    -- once connected, sync by itself when Alaa OS opens (unless switched off), but only if Wi-Fi is already on
    if G_reader_settings:nilOrTrue("alaaos_auto_sync") then
        UIManager:scheduleIn(1.5, function()
            local Sync = require("alaaos.sync")
            local NetworkMgr = require("ui/network/manager")
            local ok, online = pcall(function() return NetworkMgr:isOnline() end)
            if Sync.is_configured() and ok and online then
                require("alaaos.sync_ui").run({ silent = true, after = function() pcall(home.refreshStatus, home) end })
            end
        end)
    end
end

function AlaaOS:addToMainMenu(menu_items)
    menu_items.alaaos = {
        text = _("Alaa OS"),
        sorting_hint = "tools",
        callback = function() self:openHome() end,
    }
end

return AlaaOS
