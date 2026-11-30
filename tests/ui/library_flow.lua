local H = dofile(os.getenv("ALAAOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local Sync = require("alaaos.sync")
local Library = require("alaaos.library")
local Home = require("alaaos.home")

local home_dir = os.getenv("KO_HOME") .. "/kindle_home"
lfs.mkdir(home_dir)
G_reader_settings:saveSetting("home_dir", home_dir)
local lib = Sync.library_dir()
local function write(path, text) local f = assert(io.open(path, "wb")); f:write(text); f:close() end
local function mk(dir) os.execute("mkdir -p '" .. dir .. "'") end
local menu, home

H.step(0.5, function()
    H.dismiss_popups()
    local old = H.find("alaaos_home"); if old then UIManager:close(old) end
    -- empty library first
    local shelves = Library.shelves()
    H.check("two shelves", #shelves, 2)
    H.check("books shelf starts empty", #shelves[1].files, 0)
    local items = Library.items{}
    H.check("rows: books, manga, apps, file browser", #items, 4)
    H.check("an empty shelf explains what to do", items[1].sub_item_table[1].text:find("Sync now", 1, true) ~= nil, true)
    H.check("an empty shelf row cannot be tapped", items[1].sub_item_table[1].select_enabled, false)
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
    local items2 = Library.items{}
    H.check("counts are shown", items2[1].mandatory .. "," .. items2[2].mandatory, "3,1")
    H.check("apps are listed", items2[3].sub_item_table[1].text, "Chess")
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
H.step(0.6, function()
    menu = H.find("alaaos_library")
    H.check("My library opens the Alaa OS library", menu ~= nil, true)
    H.check("Alaa OS home is still there underneath", H.find("alaaos_home") ~= nil, true)
    H.shot("80_library_top")
    -- swipe down from the top edge shows the status panel instead of closing the library
    local sh = require("device").screen:getHeight()
    H.check("a swipe from the top is handled", menu:onSwipe(nil, { direction = "south", pos = { y = 40 } }), true)
end)
H.step(0.4, function()
    local top = UIManager:getTopmostVisibleWidget()
    H.check("the status panel is shown over the library", top and top.name, "alaaos_status_panel")
    if top then top:onTap() end
    H.check("the library is still open", H.find("alaaos_library") ~= nil, true)
    -- open the Books shelf
    menu:onMenuSelect(menu.item_table[1])
end)
H.step(0.6, function()
    H.shot("81_library_books")
    menu:onClose() -- the X in a shelf goes back one level
    H.check("X inside a shelf goes back to the shelves", #menu.item_table, 4)
    H.check("the library is still open", H.find("alaaos_library") ~= nil, true)
    menu:onMenuSelect(menu.item_table[1])
    local item
    for _, it in ipairs(menu.item_table) do if it.path and it.path:find("My Story", 1, true) then item = it end end
    H.check("the book is in the list", item ~= nil, true)
    -- open it
    menu:onMenuSelect(item)
end)
H.step(4.0, function()
    local ReaderUI = require("apps/reader/readerui")
    H.check("the book is open in KOReader's reader", ReaderUI.instance ~= nil and ReaderUI.instance.document ~= nil, true)
    H.check("it is the right book", ReaderUI.instance and ReaderUI.instance.document.file, lib .. "/Books/My Story.txt")
    H.check("the library menu was closed", H.find("alaaos_library"), nil)
    H.check("the home screen was closed", H.find("alaaos_home"), nil)
    H.check("it will come back to the library after reading", Library.return_after_reading, true)
    H.shot("82_book_open")
    ReaderUI.instance:onHome() -- what happens when you leave the book
end)
H.step(3.0, function()
    H.dismiss_popups()
    H.check("closing the book returns to My library", H.find("alaaos_library") ~= nil, true)
    H.check("and it only does that once", Library.return_after_reading, false)
    H.shot("83_back_in_library")
    menu = H.find("alaaos_library")
    -- Apps > Chess
    menu:onMenuSelect(menu.item_table[3])
end)
H.step(0.6, function()
    local chess
    for _, it in ipairs(menu.item_table) do if it.app then chess = it end end
    H.check("Chess is in Apps", chess ~= nil, true)
    menu:onMenuSelect(chess)
end)
H.step(0.8, function()
    H.check("tapping Chess opens chess", H.find("alaaos_chess") ~= nil, true)
    H.check("the library was closed", H.find("alaaos_library"), nil)
    H.find("alaaos_chess"):onClose()
    Library.open{}
end)
H.step(0.6, function()
    menu = H.find("alaaos_library")
    menu:onMenuSelect(menu.item_table[4]) -- KOReader file browser
end)
H.step(0.4, function()
    H.check("the file-browser row leaves the library", H.find("alaaos_library"), nil)
end)
H.run()
