-- Runs inside headless KOReader: in My library, holding a book about 3 seconds offers Rename and Delete.
-- A short hold does nothing. Rename keeps the extension and the reading position; Delete removes both.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local lfs = require("libs/libkoreader-lfs")
local Sync = require("kindleos.sync")
local Library = require("kindleos.library")
local Card_hold = 0.6 -- the test does not wait the real 2.5 s
local home_dir = os.getenv("KO_HOME") .. "/kindle_home"
lfs.mkdir(home_dir)
G_reader_settings:saveSetting("home_dir", home_dir)
local books = Sync.library_dir() .. "/Books"
os.execute("mkdir -p '" .. books .. "/My Story.sdr'")
local function write(p, t) local f = assert(io.open(p, "wb")); f:write(t); f:close() end
write(books .. "/My Story.txt", ("Once upon a time.\n"):rep(50))
write(books .. "/My Story.sdr/metadata.txt.lua", "return { percent_finished = 0.5 }")
write(books .. "/Other.txt", "other")
local grid

local function card_for(title)
    for _, c in ipairs(grid.cards or {}) do if c.entry and c.entry.title == title then return c end end
end
local function hold(card, kind)
    local d = card.dimen
    card:handleEvent(Event:new("Gesture", { ges = kind, pos = Geom:new{ x = d.x + 5, y = d.y + 5, w = 0, h = 0 }, time = require("ui/time").now() }))
end

H.step(0.3, function()
    H.dismiss_popups()
    require("kindleos.libgrid") -- (the Card's wait is shortened for the test)
    grid = Library.open{}
end)
H.step(0.6, function()
    grid = H.find("kindleos_library")
    local c = card_for("My Story")
    H.check("the book has a card", c ~= nil, true)
    c.HOLD_MORE = Card_hold
    hold(c, "hold")
    hold(c, "hold_release") -- let go at once: nothing
end)
H.step(Card_hold + 0.4, function()
    H.check("a short hold opens nothing", H.find("kindleos_book_menu"), nil)
    local c = card_for("My Story")
    c.HOLD_MORE = Card_hold
    hold(c, "hold") -- and keep holding
end)
H.step(Card_hold + 0.4, function()
    local m = H.find("kindleos_book_menu")
    H.check("holding opens the book menu", m ~= nil, true)
    H.check("it offers Rename, Delete, Select several, Cancel", m and (m.buttons[1][1].text .. "|" .. m.buttons[2][1].text .. "|" .. m.buttons[3][1].text .. "|" .. m.buttons[4][1].text), "Rename|Delete|Select several books|Cancel")
    H.shot("book_menu")
    m.buttons[1][1].callback() -- Rename
end)
H.step(0.4, function()
    local input = UIManager:getTopmostVisibleWidget()
    H.check("rename offers the name without the extension", input:getInputText(), "My Story")
    input:setInputText("Monster vol 1")
    input.buttons[1][2].callback()
end)
H.step(0.4, function()
    H.check("the book is renamed, extension kept", lfs.attributes(books .. "/Monster vol 1.txt", "mode"), "file")
    H.check("the old name is gone", lfs.attributes(books .. "/My Story.txt"), nil)
    H.check("its reading position moved with it", lfs.attributes(books .. "/Monster vol 1.sdr", "mode"), "directory")
    H.check("the library shows the new name", card_for("Monster vol 1") ~= nil, true)
    -- renaming to a name that is taken is refused
    local B = require("kindleos.bookfile")
    local ok, why = B.rename(books .. "/Monster vol 1.txt", "Other")
    H.check("a taken name is refused", ok, nil)
    H.check("with a reason", (why or ""):find("already", 1, true) ~= nil, true)
    H.check("a name with / is refused", (B.rename(books .. "/Monster vol 1.txt", "a/b")), nil)
    -- Delete
    local c = card_for("Monster vol 1")
    c.HOLD_MORE = Card_hold
    hold(c, "hold")
end)
H.step(Card_hold + 0.4, function()
    H.find("kindleos_book_menu").buttons[2][1].callback() -- Delete
end)
H.step(0.4, function()
    local box = UIManager:getTopmostVisibleWidget()
    H.check("delete asks first", tostring(box.text):find("cannot be undone", 1, true) ~= nil, true)
    box.ok_callback()
end)
H.step(0.4, function()
    H.check("the book is deleted", lfs.attributes(books .. "/Monster vol 1.txt"), nil)
    H.check("and its reading position", lfs.attributes(books .. "/Monster vol 1.sdr"), nil)
    H.check("the other book is untouched", lfs.attributes(books .. "/Other.txt", "mode"), "file")
    H.check("the library no longer shows it", card_for("Monster vol 1"), nil)
end)
H.run()
