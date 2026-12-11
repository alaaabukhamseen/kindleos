-- Runs inside headless KOReader started through "KindleOS Safe Mode" (with KindleOS only on): KindleOS opens nothing
-- by itself, books get KOReader's own menus, a message offers to open KindleOS. Also: a start where KindleOS never
-- finished opening makes the next start safe, and the Safe Mode book is put next to the KindleOS book.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local Safe = require("kindleos.safe")
local DataStorage = require("datastorage")
local book = os.getenv("KO_HOME") .. "/safe test.txt"
local f = assert(io.open(book, "wb")); f:write(("A line of text.\n"):rep(300)); f:close()

H.step(1.0, function()
    H.check("this start is in safe mode", Safe.state(), "asked")
    H.check("the note was used up (the next start is normal)", lfs.attributes(DataStorage:getDataDir() .. "/kindleos_safe_mode"), nil)
    H.check("KindleOS did not open by itself (even with KindleOS only on)", H.find("kindleos_home"), nil)
    local box = H.find("kindleos_safe")
    H.check("a message says it is safe mode", box and tostring(box.text):find("Safe mode", 1, true) ~= nil, true)
    H.shot("safe_notice")
    if box then UIManager:close(box) end
    require("apps/reader/readerui"):showReader(book)
end)
H.step(2.5, function()
    local ui = require("apps/reader/readerui").instance
    H.check("a book opens", ui ~= nil and ui.document ~= nil, true)
    H.check("in safe mode books keep KOReader's own menus", ui and ui.kindleos_reader, nil)
    ui:onHome()
end)
H.step(1.5, function()
    H.check("no second message after the book", H.find("kindleos_safe"), nil)
    -- the person chooses "Open KindleOS"
    Safe.notice(function() end)
    local box = H.find("kindleos_safe")
    box.ok_callback()
    UIManager:close(box)
    H.check("after Open KindleOS, safe mode is over for this run", Safe.state(), nil)
    -- automatic: KindleOS started but never said it was fine (a crash): the next start is safe
    Safe.starting()
    Safe._reset()
    H.check("a start that never finished: the next one is safe", Safe.state(), "crashed")
    Safe._reset()
    H.check("and only once", Safe.state(), nil)
    Safe.starting(); Safe.fine(); Safe._reset()
    H.check("a start that finished: the next one is normal", Safe.state(), nil)
    -- an old safe-mode note (from long ago) is ignored
    local note = DataStorage:getDataDir() .. "/kindleos_safe_mode"
    local h = io.open(note, "w"); h:close()
    lfs.touch(note, os.time() - 3600, os.time() - 3600)
    Safe._reset()
    H.check("an old note is ignored", Safe.state(), nil)
    -- the Safe Mode book is put next to the KindleOS book (only where that book is)
    local docs = os.getenv("KO_HOME") .. "/documents"
    lfs.mkdir(docs)
    H.check("no KindleOS book there: nothing added", Safe.install_launcher(docs), false)
    local k = io.open(docs .. "/KindleOS.sh", "w"); k:write("#!/bin/sh\n"); k:close()
    H.check("next to the KindleOS book: added", Safe.install_launcher(docs), true)
    local s = io.open(docs .. "/KindleOS Safe Mode.sh"):read("*a")
    H.check("it is a KindleOS Safe Mode book", s:find("# Name: KindleOS Safe Mode", 1, true) ~= nil and s:find("kindleos_safe_mode", 1, true) ~= nil, true)
    H.check("never added twice", Safe.install_launcher(docs), false)
end)
H.run()
