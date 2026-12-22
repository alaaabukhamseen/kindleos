-- The KindleOS reader: books open with KOReader's page drawing (EPUB, PDF, manga...), but with ONE simple menu.
--   * tap the middle of the page (or the top or bottom edge): the KindleOS menu
--   * tap left / right: previous / next page (as before)
--   * the menu: back to My library, KindleOS or the Kindle home; text size or zoom; go to a page; contents;
--     bookmark; light; dark mode; and "More settings" for KOReader's full menus when you really want them.
-- Switch it off in KindleOS > Settings > Simple reader (then books show KOReader's own menus).
local ButtonDialog = require("ui/widget/buttondialog")
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local Reader = {}

function Reader.enabled()
    return G_reader_settings:nilOrTrue("kindleos_simple_reader")
end

-- KOReader's own menu zones (and page turns in the middle) that the KindleOS menu takes over
local MENU_ZONES = { "readermenu_tap", "readermenu_ext_tap", "readerconfigmenu_tap", "readerconfigmenu_ext_tap" }
local function with(list, ...)
    local out = {}
    for __, v in ipairs(list) do out[#out + 1] = v end
    for __, v in ipairs({ ... }) do out[#out + 1] = v end
    return out
end

--- "Page 34 of 210  -  16%"
function Reader.position_text(ui)
    local page, total
    pcall(function() page = ui:getCurrentPage() end)
    pcall(function() total = ui.document:getPageCount() end)
    if not page or not total or total < 1 then return "" end
    return string.format(_("Page %d of %d  -  %d%%"), page, total, math.floor(page / total * 100 + 0.5))
end

local function title_of(ui)
    local t
    pcall(function() t = ui.document:getProps().title end)
    if not t or t == "" then t = (ui.document.file or ""):match("([^/]+)$") or "" end
    return t
end

--- Leave the book. where: "library" (My library), "home" (KindleOS) or "kindle" (the Kindle's home screen).
function Reader.leave(ui, where)
    local Library = require("kindleos.library")
    local Home = require("kindleos.home")
    Library.return_after_reading = where == "library"
    Home.return_after_reading = where == "home"
    if where == "kindle" then
        return require("kindleos.kindle").exit_to_kindle()
    end
    if Reader.on_leave_for_tests then return Reader.on_leave_for_tests(where) end
    -- KOReader's own "leave the book": close it, then its file layer comes back, and KindleOS (main.lua) opens
    -- My library or the KindleOS home on top of it right away
    ui:onHome()
end

--- The KindleOS menu for the open book.
function Reader.menu(ui)
    local dialog
    local function act(fn) return function() UIManager:close(dialog); fn() end end
    local paged = ui.paging ~= nil -- PDF, CBZ, pictures: zoom instead of text size
    local size_row
    if paged then
        size_row = {
            { text = _("Fit page"), callback = act(function() ui:handleEvent(Event:new("SetZoomMode", "page")) end) },
            { text = _("Fit width"), callback = act(function() ui:handleEvent(Event:new("SetZoomMode", "pagewidth")) end) },
            { text = _("Zoom: hold a panel"), callback = act(function()
                UIManager:show(require("ui/widget/infomessage"):new{ text = _("Hold your finger on a panel to see it big. Tap to close it."), timeout = 4 })
            end) },
        }
    else
        -- the menu stays open so you can tap A+ several times
        size_row = {
            { text = "A−  " .. _("Smaller text"), callback = function() ui.font:onChangeSize(-2) end },
            { text = "A+  " .. _("Bigger text"), callback = function() ui.font:onChangeSize(2) end },
        }
    end
    local light_row = { text = _("Light"), callback = act(function() UIManager:broadcastEvent(Event:new("ShowFlDialog")) end) }
    dialog = ButtonDialog:new{
        name = "kindleos_reader_menu",
        title = title_of(ui) .. "\n" .. Reader.position_text(ui),
        title_align = "center",
        buttons = {
            {
                { text = "‹  " .. _("My library"), callback = act(function() Reader.leave(ui, "library") end) },
                { text = _("Back to KindleOS"), callback = act(function() Reader.leave(ui, "home") end) },
                { text = _("Kindle home"), callback = act(function() Reader.leave(ui, "kindle") end) },
            },
            size_row,
            {
                { text = _("Go to page"), callback = act(function() ui:handleEvent(Event:new("ShowGotoDialog")) end) },
                { text = _("Contents"), callback = act(function() ui:handleEvent(Event:new("ShowToc")) end) },
            },
            {
                { text = _("Bookmark"), callback = act(function() ui:handleEvent(Event:new("ToggleBookmark")) end) },
                light_row,
                { text = _("Dark mode"), callback = act(function() require("kindleos.statuspanel").toggle_night_mode() end) },
            },
            {
                { text = _("More settings") .. "  ›", callback = act(function() ui.menu:onShowMenu() end) },
            },
            {
                { text = _("Back to the book"), callback = act(function() end) },
            },
        },
    }
    UIManager:show(dialog)
    return dialog
end

--- Put the KindleOS menu on the page taps of this book (called when a book opens).
function Reader.attach(ui)
    if not Reader.enabled() or not ui or not ui.document or ui.kindleos_reader then return end
    ui.kindleos_reader = true
    -- manga and PDFs: hold a panel to see it big (KOReader's own panel zoom), unless switched off in Settings > Reading
    if ui.paging and ui.highlight and G_reader_settings:nilOrTrue("kindleos_panel_zoom") then
        ui.highlight.panel_zoom_enabled = true
    end
    local show = function() Reader.menu(ui); return true end
    ui:registerTouchZones({
        { -- the middle of the page
            id = "kindleos_reader_middle", ges = "tap",
            screen_zone = { ratio_x = 0.25, ratio_y = 0.25, ratio_w = 0.5, ratio_h = 0.5 },
            overrides = with(MENU_ZONES, "tap_forward", "tap_backward"),
            handler = show,
        },
        { -- top edge
            id = "kindleos_reader_top", ges = "tap",
            screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 / 8 },
            overrides = with(MENU_ZONES, "tap_forward", "tap_backward"),
            handler = show,
        },
        { -- one tap back to KindleOS without putting a button over the book
            id = "kindleos_reader_home_corner", ges = "tap",
            screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 0.12, ratio_h = 0.08 },
            overrides = with(MENU_ZONES, "kindleos_reader_top", "tap_forward", "tap_backward"),
            handler = function() Reader.leave(ui, "home"); return true end,
        },
        { -- bottom edge
            id = "kindleos_reader_bottom", ges = "tap",
            screen_zone = { ratio_x = 0, ratio_y = 7 / 8, ratio_w = 1, ratio_h = 1 / 8 },
            overrides = with(MENU_ZONES, "tap_forward", "tap_backward"),
            handler = show,
        },
        { -- swipe down from the top / up from the bottom: the KindleOS menu instead of KOReader's
            id = "kindleos_reader_swipe", ges = "swipe",
            screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 },
            overrides = { "readermenu_swipe", "readermenu_ext_swipe", "readerconfigmenu_swipe", "readerconfigmenu_ext_swipe" },
            handler = function(ges)
                local h = require("device").screen:getHeight()
                local from_top = ges.direction == "south" and ges.pos.y < h / 8
                local from_bottom = ges.direction == "north" and ges.pos.y > h * 7 / 8
                if from_top or from_bottom then return show() end
                return false -- other swipes turn pages as before
            end,
        },
    })
end

return Reader
