-- Runs inside headless KOReader: books open with the simple KindleOS menu. A tap in the middle shows it (not
-- KOReader's menus), taps on the sides still turn pages, A+ makes text bigger, and "My library" leaves the book
-- straight back to My library. A manga (CBZ) gets "Fit page / Fit width" instead of text size.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local Screen = require("device").screen
local time = require("ui/time")
local Sync = require("kindleos.sync")
local lfs = require("libs/libkoreader-lfs")
local home_dir = os.getenv("KO_HOME") .. "/kindle_home"
lfs.mkdir(home_dir)
G_reader_settings:saveSetting("home_dir", home_dir)
local books = Sync.library_dir() .. "/Books"
os.execute("mkdir -p '" .. books .. "'")
local book = books .. "/Long story.txt"
local f = assert(io.open(book, "wb"))
for i = 1, 400 do f:write("Paragraph " .. i .. ". It was a quiet evening and the reader kept turning pages.\n\n") end
f:close()
local manga = os.getenv("TEST_CBZ")

local function tap(x, y)
    UIManager:sendEvent(Event:new("Gesture", { ges = "tap", pos = Geom:new{ x = x, y = y, w = 0, h = 0 }, time = time.now() }))
end
local W, Hh = Screen:getWidth(), Screen:getHeight()
local function reader() return require("apps/reader/readerui").instance end
local page0

H.step(0.3, function()
    H.dismiss_popups()
    -- as from My library: KindleOS home and the library close when a book opens
    local home = require("kindleos.home"):new{}
    UIManager:show(home)
    require("kindleos.library").open_book(book, nil, home)
end)
H.step(2.5, function()
    local ui = reader()
    H.check("the book is open", ui ~= nil and ui.document ~= nil, true)
    page0 = ui:getCurrentPage()
    tap(W * 0.9, Hh * 0.5) -- right side: next page
end)
H.step(1.0, function()
    H.check("a tap on the right turns the page", reader():getCurrentPage() > page0, true)
    H.check("and shows no menu", H.find("kindleos_reader_menu"), nil)
    tap(W * 0.5, Hh * 0.5) -- the middle
end)
H.step(0.8, function()
    local m = H.find("kindleos_reader_menu")
    H.check("a tap in the middle shows the KindleOS menu", m ~= nil, true)
    H.check("KOReader's own menu is not shown", reader().menu.menu_container == nil or not reader().menu.menu_container.show_parent, true)
    H.check("the menu says where you are", m and tostring(m.title):find("Page %d+ of %d+") ~= nil, true)
    H.check("first row: My library, KindleOS, Kindle home", m and (m.buttons[1][1].text:find("My library", 1, true) and m.buttons[1][2].text .. "|" .. m.buttons[1][3].text), "Back to KindleOS|Kindle home")
    H.shot("reader_menu_text")
    local before = reader().font.configurable.font_size
    m.buttons[2][2].callback() -- A+
    H.check("A+ makes the text bigger", reader().font.configurable.font_size > before, true)
    H.check("and the menu stays open for more taps", H.find("kindleos_reader_menu") ~= nil, true)
    UIManager:close(m)
    tap(W * 0.5, 10) -- the top edge
end)
H.step(0.8, function()
    H.check("a tap at the top shows the KindleOS menu too", H.find("kindleos_reader_menu") ~= nil, true)
    local m = H.find("kindleos_reader_menu")
    m.buttons[1][1].callback() -- My library
end)
H.step(2.5, function()
    H.check("the book is closed", reader() == nil or reader().document == nil, true)
    local names = {}
    for _, w in ipairs(UIManager._window_stack) do names[#names + 1] = tostring(w.widget.name or w.widget.title or "?") end
    H.log("stack: " .. table.concat(names, ", "))
    H.check("My library is on screen", H.find("kindleos_library") ~= nil, true)
    if manga then require("kindleos.library").open_book(manga, H.find("kindleos_library"), H.find("kindleos_home")) end
end)
if manga then
    H.step(3.0, function()
        local ui = reader()
        H.check("the manga is open", ui ~= nil and ui.document ~= nil and ui.paging ~= nil, true)
        tap(W * 0.5, Hh * 0.5)
    end)
    H.step(0.8, function()
        local m = H.find("kindleos_reader_menu")
        H.check("a manga gets Fit page / Fit width", m and (m.buttons[2][1].text .. "|" .. m.buttons[2][2].text), "Fit page|Fit width")
        H.shot("reader_menu_manga")
        m.buttons[1][2].callback() -- KindleOS
    end)
    H.step(2.5, function()
        H.check("KindleOS button goes to the KindleOS home", H.find("kindleos_home") ~= nil, true)
    end)
end
H.run()
