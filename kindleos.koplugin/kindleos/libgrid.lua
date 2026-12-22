-- My library as a grid of covers: Books / Manga / Apps tabs, search, sort, series, reading progress.
-- The data work (series, sorting, search, paging) is in libutil.lua; this file is only the screen.
local Blitbuffer = require("ffi/blitbuffer")
local Button = require("ui/widget/button")
local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local ImageWidget = require("ui/widget/imagewidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local ProgressWidget = require("ui/widget/progresswidget")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local TitleBar = require("kindleos.uikit").TitleBar -- (with a Back arrow)
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Utils = require("kindleos.libutil")
local I = require("kindleos.uikit").icons
local lfs = require("libs/libkoreader-lfs")
local _ = require("gettext")

local Screen = Device.screen
local function util_size(n) return require("util").getFriendlySize(n or 0) end

local COLUMNS, ROWS = 3, 2
local PER_PAGE = COLUMNS * ROWS

-- ---------------------------------------------------------------------------------------------
-- reading progress and covers (both optional: a missing piece just means a plainer card)
-- ---------------------------------------------------------------------------------------------
local Info = {}

--- 0..1 or nil, plus true when the book is marked finished.
function Info.progress(path)
    local ok, pct, done = pcall(function()
        local DocSettings = require("docsettings")
        if not DocSettings:hasSidecarFile(path) then return nil end
        local ds = DocSettings:open(path)
        local summary = ds:readSetting("summary")
        return ds:readSetting("percent_finished"), summary and summary.status == "complete"
    end)
    if not ok then return nil end
    return pct, done
end

--- { mtime =, last_read = } for sorting.
function Info.stamps(path)
    local out = { mtime = lfs.attributes(path, "modification") or 0, last_read = 0 }
    pcall(function()
        for __, item in ipairs(require("readhistory").hist or {}) do
            if item.file == path then out.last_read = item.time or 0; break end
        end
    end)
    return out
end

local Covers = { asked = {} }
--- A cover picture (blitbuffer) for a book if KOReader has already extracted one, else nil. Never blocks.
function Covers.get(path)
    local ok, bb, w, h = pcall(function()
        local BIM = require("bookinfomanager")
        local info = BIM:getBookInfo(path, true)
        if info and info.has_cover and info.cover_bb then return info.cover_bb, info.cover_w, info.cover_h end
    end)
    if ok then return bb, w, h end
end

--- Ask KOReader's cover extractor (in the background) for books without one yet.
function Covers.request(paths, w, h)
    pcall(function()
        local BIM = require("bookinfomanager")
        local todo = {}
        for __, p in ipairs(paths) do
            if not Covers.asked[p] and not BIM:getBookInfo(p, false) then
                Covers.asked[p] = true
                todo[#todo + 1] = { filepath = p, cover_specs = { max_cover_w = w, max_cover_h = h } }
            end
        end
        if #todo > 0 then BIM:extractInBackground(todo) end
    end)
end

-- ---------------------------------------------------------------------------------------------
-- one card
-- ---------------------------------------------------------------------------------------------
local Card = InputContainer:extend{ width = 0, height = 0, entry = nil, callback = nil, subtitle = nil, icon = nil, cover_path = nil, progress = nil, done = false }

function Card:init()
    local w, h = self.width, self.height
    self.dimen = Geom:new{ w = w, h = h }
    local text_h = Screen:scaleBySize(62)
    local cover_h = h - text_h
    local bb, bw, bh = nil, nil, nil
    if self.cover_path then bb, bw, bh = Covers.get(self.cover_path) end
    local cover
    if bb then
        cover = ImageWidget:new{ image = bb, image_disposable = false, width = w - 2 * Size.border.thick, height = cover_h - 2 * Size.border.thick, scale_factor = 0 }
    else
        local letters = self.icon or Utils.initials(self.entry.title)
        cover = CenterContainer:new{
            dimen = Geom:new{ w = w - 2 * Size.border.thick, h = cover_h - 2 * Size.border.thick },
            TextWidget:new{ text = letters, face = Font:getFace("cfont", self.icon and 80 or 64), bold = true },
        }
    end
    local frame = FrameContainer:new{
        bordersize = Size.border.thick, radius = Screen:scaleBySize(8), padding = 0, margin = 0,
        background = Blitbuffer.COLOR_WHITE, width = w, height = cover_h,
        CenterContainer:new{ dimen = Geom:new{ w = w - 2 * Size.border.thick, h = cover_h - 2 * Size.border.thick }, cover },
    }
    local sub
    if self.progress and self.progress > 0 and not self.done then
        sub = ProgressWidget:new{ width = w - 8, height = Screen:scaleBySize(10), percentage = self.progress, margin_v = 0, margin_h = 0 }
    elseif self.done then
        sub = TextWidget:new{ text = I.check .. " " .. _("Finished"), face = Font:getFace("cfont", 20), max_width = w }
    elseif self.subtitle then
        sub = TextWidget:new{ text = self.subtitle, face = Font:getFace("cfont", 20), max_width = w }
    else
        sub = VerticalSpan:new{ width = Screen:scaleBySize(10) }
    end
    local title = TextBoxWidget:new{
        text = self.entry.title, face = Font:getFace("cfont", 22), width = w - 8,
        height = Screen:scaleBySize(54), height_adjust = true, height_overflow_show_ellipsis = true, alignment = "center",
    }
    self[1] = VerticalGroup:new{ align = "center", frame, VerticalSpan:new{ width = Screen:scaleBySize(4) }, title, sub }
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = self.dimen } },
        Hold = { GestureRange:new{ ges = "hold", range = self.dimen } },
        HoldRelease = { GestureRange:new{ ges = "hold_release", range = self.dimen } },
    }
end

-- Hold a book: KOReader reports a hold after about half a second; the menu comes when the finger is still down
-- 2.5 seconds later (about 3 seconds in all), so a slow tap never opens it by mistake.
Card.HOLD_MORE = 2.5
function Card:onHold()
    if not self.on_hold then return true end
    self.holding = true
    local me = self
    UIManager:scheduleIn(self.HOLD_MORE, function()
        if me.holding then me.holding = false; me.on_hold() end
    end)
    return true
end
function Card:onHoldRelease()
    self.holding = false
    return true
end

function Card:onTap()
    if self.busy then return true end
    self.busy = true
    UIManager:scheduleIn(0.1, function() self.busy = false; if self.callback then self.callback() end end)
    return true
end

-- ---------------------------------------------------------------------------------------------
-- the screen
-- ---------------------------------------------------------------------------------------------
local Grid = InputContainer:extend{
    name = "kindleos_library",
    covers_fullscreen = true,
    open_book = nil,    -- function(path)
    open_app = nil,     -- function(app)
    browse = nil,       -- function()
    on_close = nil,     -- function()
}

local TABS = { { id = "books", label = _("Books") }, { id = "manga", label = _("Manga") }, { id = "apps", label = _("Apps") } }

function Grid:init()
    local Library = require("kindleos.library")
    self.Library = Library
    self.tab = self.tab or "books"
    self.page = 1
    self.query = ""
    self.sort = G_reader_settings:readSetting("kindleos_library_sort") or "title"
    if not Utils.SORT_LABELS[self.sort] then self.sort = "title" end
    self.group = nil
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    local full = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.ges_events = { Swipe = { GestureRange:new{ ges = "swipe", range = full } } }
    self:build()
end

--- The entries of the current tab after grouping, search and sort.
function Grid:entries()
    if self.tab == "apps" then
        local out = {}
        for __, game in ipairs(require("kindleos.games")) do out[#out + 1] = { kind = "app", title = game.name, app = game } end
        local q = (self.query or ""):lower()
        if q == "" then return out end
        local hit = {}
        for __, e in ipairs(out) do if e.title:lower():find(q, 1, true) then hit[#hit + 1] = e end end
        return hit
    end
    local files
    for __, shelf in ipairs(self.Library.shelves()) do
        if (shelf.id == "books" and self.tab == "books") or (shelf.id == "manga" and self.tab == "manga") then files = shelf.files end
    end
    files = files or {}
    local entries
    if self.group then
        -- read the series again: a book in it may have been deleted, renamed or moved
        local now
        for __, e in ipairs(Utils.group(files)) do
            if e.kind == "series" and e.title == self.group.title then now = e end
        end
        self.group = now
    end
    if self.group then
        entries = {}
        for __, f in ipairs(self.group.files) do entries[#entries + 1] = { kind = "book", title = f.title, file = f } end
        entries = Utils.filter(entries, self.query)
        table.sort(entries, function(a, b) return Utils.natural(a.title, b.title) end)
    else
        entries = Utils.filter(Utils.group(files), self.query)
        entries = Utils.sort(entries, self.sort, function(f) return Info.stamps(f.path) end)
    end
    return entries
end

function Grid:counts()
    local c = { books = 0, manga = 0, apps = #require("kindleos.games") }
    for __, shelf in ipairs(self.Library.shelves()) do c[shelf.id] = #shelf.files end
    return c
end

function Grid:build()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local pad = Screen:scaleBySize(14)
    local entries = self:entries()
    local pg = Utils.page(entries, PER_PAGE, self.page)
    self.page, self.pages, self.shown = pg.page, pg.pages, pg.items

    local title = TitleBar:new{
        width = sw, fullscreen = true, title = _("My library"), with_bottom_line = true,
        close_callback = function() self:onClose() end, show_parent = self,
    }
    -- tabs
    local counts = self:counts()
    local tabs = HorizontalGroup:new{ align = "center" }
    local tab_w = math.floor((sw - 2 * pad - 2 * Screen:scaleBySize(8)) / 3)
    for i, t in ipairs(TABS) do
        local selected = t.id == self.tab
        tabs[#tabs + 1] = Button:new{
            text = (selected and "[ " or "") .. t.label .. " " .. counts[t.id] .. (selected and " ]" or ""),
            width = tab_w, bordersize = selected and Size.border.thick or Size.border.button, radius = Screen:scaleBySize(8),
            text_font_size = 26, text_font_bold = selected,
            callback = function() self.tab, self.group, self.page, self.selecting, self.selected = t.id, nil, 1, false, {}; self:refresh() end, show_parent = self,
        }
        if i < #TABS then tabs[#tabs + 1] = HorizontalSpan:new{ width = Screen:scaleBySize(8) } end
    end
    -- tools: sort, search state, all files
    local tools = HorizontalGroup:new{ align = "center" }
    local function tool(text, cb, width)
        return Button:new{ text = text, width = width, bordersize = Size.border.button, radius = Screen:scaleBySize(8), text_font_size = 24, callback = cb, show_parent = self }
    end
    local gap = HorizontalSpan:new{ width = Screen:scaleBySize(8) }
    if self.selecting then
        local n = 0
        for __ in pairs(self.selected) do n = n + 1 end
        local other = self.tab == "manga" and "books" or "manga"
        tools[#tools + 1] = tool(string.format(_("Delete %d"), n), function() self:deleteSelected() end, math.floor((sw - 2 * pad) * 0.3))
        tools[#tools + 1] = gap
        tools[#tools + 1] = tool(other == "manga" and _("Move to Manga") or _("Move to Books"), function() self:moveSelected(other) end, math.floor((sw - 2 * pad) * 0.36))
        tools[#tools + 1] = gap
        tools[#tools + 1] = tool(_("Done"), function() self.selecting, self.selected = false, {}; self:refresh() end, math.floor((sw - 2 * pad) * 0.26))
    elseif self.group then
        tools[#tools + 1] = tool("< " .. self.group.title, function() self.group, self.page = nil, 1; self:refresh() end, math.floor((sw - 2 * pad) * 0.6))
    elseif self.tab ~= "apps" then
        tools[#tools + 1] = tool(_("Sort: ") .. _(Utils.SORT_LABELS[self.sort]), function() self:nextSort() end, math.floor((sw - 2 * pad) * 0.3))
    end
    if self.query ~= "" then
        tools[#tools + 1] = gap
        tools[#tools + 1] = tool(I.list .. " \"" .. self.query .. "\"  x", function() self.query, self.page = "", 1; self:refresh() end, math.floor((sw - 2 * pad) * 0.4))
    end
    if self.query == "" and not self.selecting then
        tools[#tools + 1] = gap
        tools[#tools + 1] = tool(_("Search"), function() self:askSearch() end, math.floor((sw - 2 * pad) * 0.26))
    end
    if not self.selecting and not require("kindleos.home").kindleos_only() then -- KOReader's file browser, unless KindleOS hides KOReader
        tools[#tools + 1] = gap
        tools[#tools + 1] = tool(_("All files"), function() if self.browse then self.browse() end end, math.floor((sw - 2 * pad) * 0.26))
    end

    -- grid
    local gw = sw - 2 * pad
    local card_w = math.floor((gw - (COLUMNS - 1) * pad) / COLUMNS)
    local pager_h = Screen:scaleBySize(34) + 2 * Size.border.button
    local used = title:getSize().h + tabs:getSize().h + tools:getSize().h + 4 * pad + Screen:scaleBySize(8) + pager_h
    local card_h = math.floor((sh - used) / ROWS) - pad
    self.cards = {}
    local rows = VerticalGroup:new{ align = "left" }
    local paths = {}
    for r = 1, ROWS do
        local row = HorizontalGroup:new{ align = "top" }
        for c = 1, COLUMNS do
            local e = self.shown[(r - 1) * COLUMNS + c]
            if e then
                local card = self:makeCard(e, card_w, card_h)
                self.cards[#self.cards + 1] = card
                if e.kind == "book" then paths[#paths + 1] = e.file.path end
                row[#row + 1] = card
            else
                row[#row + 1] = HorizontalSpan:new{ width = card_w }
            end
            if c < COLUMNS then row[#row + 1] = HorizontalSpan:new{ width = pad } end
        end
        if #self.shown < (r - 1) * COLUMNS + 1 then row[#row + 1] = VerticalSpan:new{ width = card_h } end -- an empty row keeps its height
        rows[#rows + 1] = row
        rows[#rows + 1] = VerticalSpan:new{ width = pad }
    end
    if #entries == 0 then
        local msg = self.query ~= "" and _("Nothing matches your search.")
            or (self.tab == "apps" and _("No apps yet.") or _("Nothing here yet. Add some on your website, then tap Sync now."))
        rows[#rows + 1] = CenterContainer:new{ dimen = Geom:new{ w = gw, h = Screen:scaleBySize(160) },
            TextBoxWidget:new{ text = msg, face = Font:getFace("cfont", 26), width = gw - 40, alignment = "center" } }
    end
    -- pager
    local pager = HorizontalGroup:new{ align = "center",
        Button:new{ text = "<  " .. _("Previous"), width = math.floor(gw * 0.3), bordersize = Size.border.button, enabled = self.page > 1, text_font_size = 24,
            callback = function() self:goto_page(self.page - 1) end, show_parent = self },
        CenterContainer:new{ dimen = Geom:new{ w = math.floor(gw * 0.4), h = Screen:scaleBySize(60) },
            TextWidget:new{ text = string.format(_("Page %d of %d"), self.page, self.pages), face = Font:getFace("cfont", 24) } },
        Button:new{ text = _("Next") .. "  >", width = math.floor(gw * 0.3), bordersize = Size.border.button, enabled = self.page < self.pages, text_font_size = 24,
            callback = function() self:goto_page(self.page + 1) end, show_parent = self },
    }
    self.pager = pager
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = sw, height = sh,
        VerticalGroup:new{ align = "center", title, VerticalSpan:new{ width = pad }, tabs, VerticalSpan:new{ width = Screen:scaleBySize(8) },
            tools, VerticalSpan:new{ width = pad }, rows, pager },
    }
    -- ask KOReader to prepare covers for the books on this page, and look again in a few seconds
    if #paths > 0 then
        Covers.request(paths, card_w * 2, card_h * 2)
        self:scheduleCoverRefresh(paths)
    end
end

function Grid:scheduleCoverRefresh(paths)
    self.cover_tries = (self.cover_tries or 0) + 1
    if self.cover_tries > 6 then return end
    local token = {}
    self.refresh_token = token
    UIManager:scheduleIn(4, function()
        if self.refresh_token ~= token or self.closed then return end
        local missing = false
        for __, p in ipairs(paths) do if not Covers.get(p) then missing = true end end
        for __, card in ipairs(self.cards or {}) do
            if card.cover_path and not card.has_cover and Covers.get(card.cover_path) then self:refresh(true); return end
        end
        if missing then self:scheduleCoverRefresh(paths) end
    end)
end

function Grid:makeCard(e, w, h)
    if e.kind == "app" then
        return Card:new{ entry = e, width = w, height = h, icon = I.gamepad, subtitle = _("game"), callback = function() if self.open_app then self.open_app(e.app) end end }
    elseif e.kind == "series" then
        return Card:new{ entry = e, width = w, height = h, subtitle = string.format(_("%d books"), e.count),
            callback = function() self.group, self.page = e, 1; self:refresh() end }
    end
    local pct, done = Info.progress(e.file.path)
    local path = e.file.path
    -- a book never opened yet (KOReader keeps no reading position for it) is marked New until you open it
    local is_new = false
    pcall(function() is_new = not require("docsettings"):hasSidecarFile(path) end)
    local subtitle = is_new and (I.star .. " " .. _("New") .. "  " .. util_size(e.file.size)) or util_size(e.file.size)
    if self.selecting then
        subtitle = self.selected[path] and (I.check .. " " .. _("Selected")) or _("Tap to select")
        pct, done = nil, false
    end
    local card = Card:new{ entry = e, width = w, height = h, cover_path = path, progress = pct, done = done, subtitle = subtitle,
        callback = function()
            if self.selecting then
                self.selected[path] = not self.selected[path] or nil
                return self:refresh()
            end
            if self.open_book then self.open_book(path) end
        end,
        on_hold = function() if not self.selecting then self:bookMenu(e) end end }
    card.is_new = is_new
    card.has_cover = Covers.get(e.file.path) ~= nil
    return card
end

--- Hold a book: Rename or Delete.
function Grid:bookMenu(e)
    local BookFile = require("kindleos.bookfile")
    local path = e.file.path
    local name = path:match("([^/]+)$")
    local dialog
    dialog = ButtonDialog:new{
        name = "kindleos_book_menu",
        title = name,
        title_align = "center",
        buttons = {
            { { text = _("Rename"), callback = function()
                UIManager:close(dialog)
                local input
                input = InputDialog:new{
                    title = _("New name"),
                    input = (name:gsub("%.[^.]+$", "")),
                    buttons = { {
                        { text = _("Cancel"), id = "close", callback = function() UIManager:close(input) end },
                        { text = _("Rename"), is_enter_default = true, callback = function()
                            local ok, why = BookFile.rename(path, input:getInputText())
                            UIManager:close(input)
                            if not ok then return UIManager:show(InfoMessage:new{ text = why, timeout = 4 }) end
                            self:refresh()
                        end },
                    } },
                }
                UIManager:show(input)
                input:onShowKeyboard()
            end } },
            { { text = _("Delete"), callback = function()
                UIManager:close(dialog)
                UIManager:show(ConfirmBox:new{
                    text = string.format(_("Delete \"%s\" from this Kindle?\n\nIt waits 7 days in the bin (Settings > Storage)."), name),
                    ok_text = _("Delete"),
                    ok_callback = function()
                        local ok, why = BookFile.delete(path)
                        if not ok then return UIManager:show(InfoMessage:new{ text = why, timeout = 4 }) end
                        self:refresh()
                    end,
                })
            end } },
            { { text = _("Select several books"), callback = function()
                UIManager:close(dialog)
                self.selecting, self.selected = true, { [path] = true }
                self:refresh()
            end } },
            { { text = _("Cancel"), callback = function() UIManager:close(dialog) end } },
        },
    }
    UIManager:show(dialog)
end

function Grid:selectedPaths()
    local out = {}
    for p in pairs(self.selected or {}) do out[#out + 1] = p end
    table.sort(out)
    return out
end

function Grid:deleteSelected()
    local paths = self:selectedPaths()
    if #paths == 0 then return end
    UIManager:show(ConfirmBox:new{
        text = string.format(_("Delete %d books from this Kindle?\n\nIt waits 7 days in the bin (Settings > Storage)."), #paths),
        ok_text = _("Delete"),
        ok_callback = function()
            local BookFile = require("kindleos.bookfile")
            local failed = 0
            for __, p in ipairs(paths) do if not BookFile.delete(p) then failed = failed + 1 end end
            self.selecting, self.selected = false, {}
            self:refresh()
            if failed > 0 then UIManager:show(InfoMessage:new{ text = string.format(_("%d could not be deleted."), failed), timeout = 4 }) end
        end,
    })
end

--- Move the selected books to the other shelf (Books <-> Manga).
function Grid:moveSelected(shelf)
    local BookFile = require("kindleos.bookfile")
    local dir = require("kindleos.sync").library_dir() .. "/" .. (shelf == "manga" and "Manga" or "Books")
    local failed = 0
    for __, p in ipairs(self:selectedPaths()) do if not BookFile.move(p, dir) then failed = failed + 1 end end
    self.selecting, self.selected = false, {}
    self:refresh()
    if failed > 0 then UIManager:show(InfoMessage:new{ text = string.format(_("%d could not be moved (a book with the same name is already there)."), failed), timeout = 4 }) end
end

function Grid:refresh(keep_tries)
    if not keep_tries then self.cover_tries = 0 end
    self:build()
    UIManager:setDirty(self, "ui")
end

function Grid:goto_page(n)
    self.page = n
    self:refresh()
end

function Grid:nextSort()
    local idx = 1
    for i, s in ipairs(Utils.SORTS) do if s == self.sort then idx = i end end
    self.sort = Utils.SORTS[idx % #Utils.SORTS + 1]
    G_reader_settings:saveSetting("kindleos_library_sort", self.sort)
    self.page = 1
    self:refresh()
end

function Grid:askSearch()
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = _("Search my library"),
        input = self.query, input_hint = _("part of a title"),
        buttons = { {
            { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = _("Search"), is_enter_default = true, callback = function()
                self.query = dialog:getInputText() or ""
                self.page = 1
                UIManager:close(dialog)
                self:refresh()
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function Grid:onSwipe(arg, ges)
    if require("kindleos.statuspanel").maybe_show(ges) then return true end
    local d = ges and ges.direction
    if d == "west" and self.page < self.pages then self:goto_page(self.page + 1); return true end
    if d == "east" and self.page > 1 then self:goto_page(self.page - 1); return true end
end

function Grid:onClose()
    if self.group then self.group, self.page = nil, 1; self:refresh(); return true end -- X inside a series: one step back
    self.closed = true
    UIManager:close(self)
    UIManager:setDirty("all", "ui")
    if self.on_close then self.on_close() end
    return true
end

Grid.Card, Grid.Info, Grid.Covers = Card, Info, Covers
return Grid
