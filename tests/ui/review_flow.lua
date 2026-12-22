-- Checks for the bugs found in the line-by-line review: terminal scrollback after a size change, checkers Undo,
-- removed books not coming back at a sync, a series after deleting one of its books, empty files.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local Emu = require("kindleos.term.emu")
local Sync = require("kindleos.sync")
local BookFile = require("kindleos.bookfile")
local Library = require("kindleos.library")
local home_dir = os.getenv("KO_HOME") .. "/kindle_home"
lfs.mkdir(home_dir)
G_reader_settings:saveSetting("home_dir", home_dir)
local books = Sync.library_dir() .. "/Books"
os.execute("mkdir -p '" .. books .. "'")
local function write(p, t) local f = assert(io.open(p, "wb")); f:write(t); f:close() end
local grid

H.step(0.3, function()
    H.dismiss_popups()
    -- terminal: old lines must get the new width, or drawing them crashes
    local e = Emu.new(20, 4)
    for i = 1, 12 do e:feed("line " .. i .. "\r\n") end
    H.check("there are lines to scroll back to", #e.sb > 0, true)
    e:resize(60, 4)
    local whole = true
    for _, row in ipairs(e.sb) do if #row.ch < 60 or #row.at < 60 then whole = false end end
    H.check("scrolled-off lines are as wide as the screen after a resize", whole, true)

    -- removing a book is remembered for the next sync
    write(books .. "/Gone.txt", "12345")
    H.check("delete works", BookFile.delete(books .. "/Gone.txt"), true)
    local s = require("luasettings"):open(require("datastorage"):getSettingsDir() .. "/kindleos_sync.lua")
    local removed = s:readSetting("removed") or {}
    H.check("the deleted book is remembered with its size", removed["books/Gone.txt"] and removed["books/Gone.txt"].size, 5)

    -- an empty file downloads (no network needed)
    local dest = books .. "/empty.txt"
    local ok, err = Sync.download({ server = "http://127.0.0.1:1", password = "x" }, { shelf = "books", name = "empty.txt", size = 0 }, dest)
    H.check("an empty file is saved (" .. tostring(err) .. ")", ok, true)
    os.remove(dest)

    write(books .. "/Saga ch 1.txt", "a")
    write(books .. "/Saga ch 2.txt", "b")
    write(books .. "/Saga ch 3.txt", "c")
    grid = Library.open{}
end)
H.step(0.6, function()
    for _, c in ipairs(grid.cards) do if c.entry.kind == "series" then c.callback() end end
end)
H.step(0.5, function()
    H.check("inside the series: 3 books", #grid.shown, 3)
    BookFile.delete(books .. "/Saga ch 2.txt")
    grid:refresh()
    H.check("after deleting one, the series shows 2", #grid.shown, 2)
    UIManager:close(grid)

    -- checkers: after Undo on the computer's turn, the computer moves (it used to hang)
    local C = require("kindleos.checkers.screen"):new{ mode = "computer", level = "easy", human = 1 }
    UIManager:show(C)
    C:play(C.pos:legal()[1])
    H.checkers = C
end)
H.step(1.5, function()
    local C = H.checkers
    C:play(C.pos:legal()[1])
    H.checkers_before = #C.history
end)
H.step(1.5, function()
    local C = H.checkers
    -- force the case: it is the computer's turn after the undo
    C.history = { C.history[1], C.history[2], C.history[3] }
    C:onUndo()
end)
H.step(1.5, function()
    local C = H.checkers
    H.check("after Undo it is your turn again (the computer is not stuck)", C.pos.turn == C.human or C.pos:result() ~= nil, true)
    UIManager:close(C)
end)
H.run()
