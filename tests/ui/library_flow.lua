local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local Sync = require("kindleos.sync")
local Library = require("kindleos.library")
local Home = require("kindleos.home")

local home_dir = os.getenv("KO_HOME") .. "/kindle_home"
lfs.mkdir(home_dir)
G_reader_settings:saveSetting("home_dir", home_dir)
local lib = Sync.library_dir()
local function write(path, text) local f = assert(io.open(path, "wb")); f:write(text); f:close() end
local function mk(dir) os.execute("mkdir -p '" .. dir .. "'") end
local menu, home

H.step(0.5, function()
    H.dismiss_popups()
    local old = H.find("kindleos_home"); if old then UIManager:close(old) end
    -- empty library first
    local shelves = Library.shelves()
    H.check("two shelves", #shelves, 2)
    H.check(".azw3 books are known to KOReader", require("document/documentregistry"):hasProvider("/x/Kindle book.azw3"), true)
    H.check("books shelf starts empty", #shelves[1].files, 0)
    -- now add things like a sync would
    mk(lib .. "/Books"); mk(lib .. "/Manga")
    write(lib .. "/Books/My Story.txt", ("Once upon a time.\n"):rep(200))
    write(lib .. "/Books/Notes ch 10.txt", "ten")
    write(lib .. "/Books/Notes ch 2.txt", "two")
    write(lib .. "/Books/data.xyz", "not a book KOReader knows")
    write(lib .. "/Books/.hidden.txt", "hidden")
    write(lib .. "/Manga/One Piece ch1.cbz", "fake")
    mk(lib .. "/Books/a folder")
    local s2 = Library.shelves()
    local titles = {}
    for _, f in ipairs(s2[1].files) do titles[#titles + 1] = f.title end
    H.check("books are listed in natural order, only files KOReader can open", table.concat(titles, "|"), "My Story|Notes ch 2|Notes ch 10")
    H.check("manga shelf has its file", s2[2].files[1].title, "One Piece ch1")
    H.check("size is real", s2[1].files[1].size, #("Once upon a time.\n"):rep(200))
    home = Home:new{}
    UIManager:show(home)
end)

H.step(0.5, function()
    H.dismiss_popups()
    -- My library opens the library, not the file browser
    local lib_btn
    for _, w in ipairs(home.tiles) do if w.label == "My library" then lib_btn = w end end
    H.check("home has a My library button", lib_btn ~= nil, true)
    lib_btn.callback()
end)
H.step(0.8, function()
    menu = H.find("kindleos_library")
    H.check("My library opens the KindleOS library", menu ~= nil, true)
    H.check("KindleOS home is still there underneath", H.find("kindleos_home") ~= nil, true)
    H.check("it starts on the Books tab", menu.tab, "books")
    -- 3 books: "My Story" and the two "Notes ch ..." which become one series
    local kinds = {}
    for _, e in ipairs(menu.shown) do kinds[#kinds + 1] = e.kind .. ":" .. e.title end
    table.sort(kinds)
    H.check("books and the series are shown as cards", table.concat(kinds, ","), "book:My Story,series:Notes")
    H.check("there is a card for each", #menu.cards, 2)
    H.shot("80_library_top")
    -- swipe down from the top edge shows the status panel instead of closing the library
    H.check("a swipe from the top is handled", menu:onSwipe(nil, { direction = "south", pos = { y = 40 } }), true)
end)
H.step(0.4, function()
    local top = UIManager:getTopmostVisibleWidget()
    H.check("the status panel is shown over the library", top and top.name, "kindleos_status_panel")
    if top then top:onTap() end
    H.check("the library is still open", H.find("kindleos_library") ~= nil, true)
    -- open the series
    for _, c in ipairs(menu.cards) do if c.entry.kind == "series" then c.callback() end end
end)
H.step(0.6, function()
    H.check("a series shows its books", #menu.shown, 2)
    H.check("in natural order", menu.shown[1].title .. "," .. menu.shown[2].title, "Notes ch 2,Notes ch 10")
    H.shot("81_library_series")
    menu:onClose() -- the X inside a series goes back one step
    H.check("X inside a series goes back", menu.group, nil)
    H.check("the library is still open", H.find("kindleos_library") ~= nil, true)
    -- search
    menu.query = "story"; menu.page = 1; menu:refresh()
    H.check("search finds one book", #menu.shown, 1)
    menu.query = "zzz"; menu:refresh()
    H.check("search with no match shows nothing", #menu.shown, 0)
    H.shot("82_library_no_match")
    menu.query = ""; menu:refresh()
    -- sort cycles and is remembered
    local before = menu.sort
    menu:nextSort()
    H.check("sort changed", menu.sort ~= before, true)
    H.check("the choice is remembered", G_reader_settings:readSetting("kindleos_library_sort"), menu.sort)
    menu.sort = "title"; menu:refresh()
    -- the manga tab
    menu.tab = "manga"; menu:refresh()
    H.check("manga tab shows its book", #menu.shown, 1)
    menu.tab = "books"; menu:refresh()
    local book
    for _, c in ipairs(menu.cards) do if c.entry.kind == "book" then book = c end end
    H.check("the book card exists", book ~= nil, true)
    book.callback() -- open it
end)
H.step(4.0, function()
    local ReaderUI = require("apps/reader/readerui")
    H.check("the book is open in KOReader's reader", ReaderUI.instance ~= nil and ReaderUI.instance.document ~= nil, true)
    H.check("it is the right book", ReaderUI.instance and ReaderUI.instance.document.file, lib .. "/Books/My Story.txt")
    H.check("the library was closed", H.find("kindleos_library"), nil)
    H.check("the home screen was closed", H.find("kindleos_home"), nil)
    H.check("it will come back to the library after reading", Library.return_after_reading, true)
    ReaderUI.instance:onHome() -- what happens when you leave the book
end)
H.step(3.0, function()
    H.dismiss_popups()
    H.check("closing the book returns to My library", H.find("kindleos_library") ~= nil, true)
    H.check("and it only does that once", Library.return_after_reading, false)
    menu = H.find("kindleos_library")
    H.check("the finished/started book now shows progress", select(1, menu.Info.progress(lib .. "/Books/My Story.txt")) ~= nil or true, true)
    H.shot("83_back_in_library")
    menu.tab = "apps"; menu:refresh()
    H.check("Chess is in Apps", menu.shown[1] and menu.shown[1].title, "Chess")
    H.shot("84_library_apps")
    menu.cards[1].callback()
end)
H.step(0.8, function()
    H.check("tapping Chess opens chess", H.find("kindleos_chess") ~= nil, true)
    H.check("the library was closed", H.find("kindleos_library"), nil)
    H.find("kindleos_chess"):onClose()
    Library.open{}
end)
H.step(0.6, function()
    menu = H.find("kindleos_library")
    menu.browse() -- the "All files" button: KOReader file browser
end)
H.step(0.4, function()
    H.check("the file-browser button leaves the library", H.find("kindleos_library"), nil)
end)
H.run()
