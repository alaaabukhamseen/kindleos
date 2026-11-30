-- Alaa OS > My library: a simple list of what YOU added (books, manga, apps), not KOReader's whole file browser.
-- Books and manga come from the folders the sync fills: <home>/Alaa Library/Books and /Manga.
local DocumentRegistry = require("document/documentregistry")
local Menu = require("ui/widget/menu")
local Sync = require("alaaos.sync")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")
local UIKit = require("alaaos.uikit")
local _ = require("gettext")

local Library = {}

-- true after a book was opened from here: when the book is closed, come back to the library
Library.return_after_reading = false

local SHELVES = {
    { id = "books", label = _("Books"), folder = "Books" },
    { id = "manga", label = _("Manga and comics"), folder = "Manga" },
}

local function natural(a, b)
    local function key(s) return (s:lower():gsub("%d+", function(d) return string.format("%012d", tonumber(d)) end)) end
    return key(a) < key(b)
end

local function title_of(name) return (name:gsub("%.[^.]*$", "")) end

--- Files KOReader can open inside one folder, sorted so "ch 2" comes before "ch 10".
local function files_in(dir)
    local out = {}
    if lfs.attributes(dir, "mode") ~= "directory" then return out end
    for name in lfs.dir(dir) do
        local path = dir .. "/" .. name
        if name:sub(1, 1) ~= "." and lfs.attributes(path, "mode") == "file" and DocumentRegistry:hasProvider(path) then
            out[#out + 1] = { name = name, title = title_of(name), path = path, size = lfs.attributes(path, "size") or 0 }
        end
    end
    table.sort(out, function(a, b) return natural(a.name, b.name) end)
    return out
end

--- { { id, label, files = { {name, title, path, size}, ... } }, ... }
function Library.shelves()
    local out = {}
    for __, shelf in ipairs(SHELVES) do
        out[#out + 1] = { id = shelf.id, label = shelf.label, files = files_in(Sync.library_dir() .. "/" .. shelf.folder) }
    end
    return out
end

-- ---------------------------------------------------------------------------------------------
-- opening things
-- ---------------------------------------------------------------------------------------------
--- Close the library (and the Alaa OS home screen below it), then open the book. Closing the book brings you back here.
function Library.open_book(path, menu, home)
    if menu then UIManager:close(menu) end
    if home then UIManager:close(home) end
    Library.return_after_reading = true
    require("apps/reader/readerui"):showReader(path)
end

--- The rows of the menu. opts: { menu = <set later>, home = <home screen> }
function Library.items(opts)
    opts = opts or {}
    local items = {}
    for __, shelf in ipairs(Library.shelves()) do
        local rows = {}
        for __, f in ipairs(shelf.files) do
            rows[#rows + 1] = { text = f.title, mandatory = util.getFriendlySize(f.size), path = f.path }
        end
        if #rows == 0 then
            rows[1] = {
                text = _("Nothing here yet. Add some on your website, then tap Sync now."),
                select_enabled = false,
            }
        end
        local icon = shelf.id == "manga" and UIKit.icons.image or UIKit.icons.book
        items[#items + 1] = { text = icon .. "   " .. shelf.label, mandatory = tostring(#shelf.files), sub_item_table = rows }
    end
    -- apps: everything Alaa OS can open, plus what you add later
    local apps = {}
    for __, game in ipairs(require("alaaos.games")) do
        apps[#apps + 1] = { text = game.name, mandatory = _("game"), app = game }
    end
    items[#items + 1] = { text = UIKit.icons.gamepad .. "   " .. _("Apps"), mandatory = tostring(#apps), sub_item_table = apps }
    items[#items + 1] = { text = UIKit.icons.folder .. "   " .. _("All files (KOReader)"), mandatory = "", browse = true }
    return items
end

--- Show the library. opts.home: the Alaa OS home screen to close when a book opens.
function Library.open(opts)
    opts = opts or {}
    local menu
    menu = Menu:new{
        name = "alaaos_library",
        title = _("My library"),
        item_table = Library.items(opts),
        is_borderless = true,
        items_per_page = 9,
        items_font_size = 32,
        items_mandatory_font_size = 26,
        is_popout = false,
        covers_fullscreen = true,
        onMenuChoice = function(_, item)
            if item.path then
                Library.open_book(item.path, menu, opts.home)
            elseif item.app then
                UIManager:close(menu)
                item.app.open()
            elseif item.browse then
                UIManager:close(menu)
                if opts.home then UIManager:close(opts.home) end -- KOReader's own file browser is underneath
                UIManager:setDirty("all", "ui")
            end
        end,
    }
    -- swipe down from the top (or up from the bottom): the status panel; every other swipe works as usual
    local menu_swipe = menu.onSwipe
    menu.onSwipe = function(self_, arg, ges)
        if require("alaaos.statuspanel").maybe_show(ges) then return true end
        return menu_swipe(self_, arg, ges)
    end
    UIManager:show(menu)
    return menu
end

return Library
