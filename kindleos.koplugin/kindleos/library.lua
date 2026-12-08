-- KindleOS > My library: a simple list of what YOU added (books, manga, apps), not KOReader's whole file browser.
-- Books and manga come from the folders the sync fills: <home>/KindleOS Library/Books and /Manga.
local DocumentRegistry = require("document/documentregistry")
local Sync = require("kindleos.sync")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")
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

--- What the website's Library tab shows: { {t = title, a = author, p = percent read, f = format, s = MB, m = true for manga}... },
--- at most `cap` items. Title and author come from the book's own saved info when KOReader has read it, else the file name.
function Library.report(cap)
    cap = cap or 300
    local out = {}
    for __, shelf in ipairs(Library.shelves()) do
        for __, f in ipairs(shelf.files) do
            if #out >= cap then return out end
            local item = { t = f.title, f = (f.name:match("%.([^.]+)$") or ""):lower(), s = math.floor(f.size / 104857.6 + 0.5) / 10, m = shelf.id == "manga" or nil }
            pcall(function()
                local DocSettings = require("docsettings")
                if DocSettings:hasSidecarFile(f.path) then
                    local ds = DocSettings:open(f.path)
                    local pct = ds:readSetting("percent_finished")
                    if type(pct) == "number" then item.p = math.floor(math.max(0, math.min(1, pct)) * 100 + 0.5) end
                    local props = ds:readSetting("doc_props")
                    if type(props) == "table" then
                        if type(props.title) == "string" and props.title:match("%S") then item.t = props.title end
                        if type(props.authors) == "string" and props.authors:match("%S") then item.a = (props.authors:gsub("\n", ", ")) end
                    end
                end
            end)
            out[#out + 1] = item
        end
    end
    return out
end

-- ---------------------------------------------------------------------------------------------
-- opening things
-- ---------------------------------------------------------------------------------------------
--- Close the library (and the KindleOS home screen below it), then open the book. Closing the book brings you back here.
function Library.open_book(path, menu, home)
    if menu then UIManager:close(menu) end
    if home then UIManager:close(home) end
    Library.return_after_reading = true
    require("apps/reader/readerui"):showReader(path)
end

--- Show the library (a grid of covers). opts.home: the KindleOS home screen to close when a book opens.
function Library.open(opts)
    opts = opts or {}
    local grid
    grid = require("kindleos.libgrid"):new{
        open_book = function(path) Library.open_book(path, grid, opts.home) end,
        open_app = function(app)
            UIManager:close(grid)
            app.open()
        end,
        browse = function()
            UIManager:close(grid)
            if opts.home then UIManager:close(opts.home) end -- KOReader's own file browser is underneath
            UIManager:setDirty("all", "ui")
        end,
    }
    UIManager:show(grid)
    require("kindleos.refresh").opened("library")
    return grid
end

return Library
