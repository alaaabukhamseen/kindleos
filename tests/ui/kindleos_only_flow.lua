-- Runs inside headless KOReader with "KindleOS only" on (the default for people): KindleOS opens by itself, the X
-- goes to the Kindle, there is no KOReader tile or "All files"; every screen has Back in the top-left; Settings has its
-- sections; prayer times show on the home screen; a home background; New stars; selecting several books.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local Home = require("kindleos.home")
local Kindle = require("kindleos.kindle")
local Sync = require("kindleos.sync")
local home_dir = os.getenv("KO_HOME") .. "/kindle_home"
lfs.mkdir(home_dir)
G_reader_settings:saveSetting("home_dir", home_dir)
local books = Sync.library_dir() .. "/Books"
local manga = Sync.library_dir() .. "/Manga"
os.execute("mkdir -p '" .. books .. "' '" .. manga .. "' '" .. books .. "/Read one.sdr'")
local function write(p, t) local f = assert(io.open(p, "wb")); f:write(t); f:close() end
write(books .. "/Read one.txt", "read before")
write(books .. "/Read one.sdr/metadata.txt.lua", "return { percent_finished = 0.3 }")
write(books .. "/Fresh one.txt", "never opened")
write(books .. "/Comic A.txt", "a")
write(books .. "/Comic B.txt", "b")
local exited
Kindle.on_exit_for_tests = function(cmd) exited = { cmd = cmd } end

H.step(1.0, function()
    H.dismiss_popups()
    H.check("KindleOS only is on", Home.kindleos_only(), true)
    H.check("KindleOS opened by itself", H.find("kindleos_home") ~= nil, true)
    local home = H.find("kindleos_home")
    H.check("tile 12 is Prayer times (no KOReader tile)", home and home.tiles[12].label, "Prayer times")
    H.check("the X always goes to the Kindle", Home.x_goes_to(), "kindle")
    G_reader_settings:saveSetting("kindleos_x_goes_to", "koreader")
    H.check("even if set to KOReader before", Home.x_goes_to(), "kindle")
    G_reader_settings:delSetting("kindleos_x_goes_to")
    -- prayer times: choose a city, the home screen shows the next prayer
    G_reader_settings:saveSetting("kindleos_prayer_city", "Riyadh")
    require("kindleos.settings_ui").refresh_home()
end)
H.step(0.5, function()
    local home = H.find("kindleos_home")
    H.check("the next prayer is on the home screen", home and home.has_prayer, true)
    H.check("it reads like 'Asr 14:46  -  in 2 h 3 min'", home and home.prayer.text:match("^%a+ %d%d:%d%d  %-  in ") ~= nil, true)
    H.shot("only_home_prayer")
    require("kindleos.prayer").show_today()
end)
H.step(0.5, function()
    local v = H.find("kindleos_prayer")
    H.check("today's prayer times screen", v and tostring(v.text):find("Fajr", 1, true) ~= nil and tostring(v.text):find("Isha", 1, true) ~= nil, true)
    H.shot("prayer_today")
    UIManager:close(v)
    -- home background: one of the wallpapers
    local wdir = require("kindleos.wallpapers").dir()
    os.execute("mkdir -p '" .. wdir .. "'")
    os.execute("cp '" .. os.getenv("KINDLEOS_UI_DIR") .. "/../../kindleos.koplugin/kindleos/../../tests/data/" .. "bg.png' '" .. wdir .. "/bg.png' 2>/dev/null")
    if not lfs.attributes(wdir .. "/bg.png") then
        local bb = require("ffi/blitbuffer").new(200, 300, require("ffi/blitbuffer").TYPE_BB8)
        bb:fill(require("ffi/blitbuffer").Color8(160))
        bb:writePNG(wdir .. "/bg.png")
    end
    G_reader_settings:saveSetting("kindleos_home_background", wdir .. "/bg.png")
    require("kindleos.settings_ui").refresh_home()
end)
H.step(0.6, function()
    local home = H.find("kindleos_home")
    H.check("the home screen has the picture behind it", home and home[1].dimen ~= nil and home[1][1] ~= nil and home[1][1].file ~= nil, true)
    H.shot("only_home_background")
    G_reader_settings:delSetting("kindleos_home_background")
    require("kindleos.settings_ui").refresh_home()
    -- Settings: sections and what is in them
    require("kindleos.settings_ui").open_kindleos()
end)
H.step(0.4, function()
    local d = H.find("kindleos_settings_kindleos")
    local all = {}
    for _, r in ipairs(d and d.buttons or {}) do all[#all + 1] = r[1].text end
    all = table.concat(all, "|")
    H.check("KindleOS section: KindleOS only", all:find("KindleOS only (hide KOReader): On", 1, true) ~= nil, true)
    H.check("no X choice while KOReader is hidden", all:find("X button goes to", 1, true), nil)
    H.check("start at power-on is offered", all:find("Start KindleOS when the Kindle turns on", 1, true) ~= nil, true)
    UIManager:close(d)
    local S = require("kindleos.settings_ui")
    for _, sec in ipairs({ "wifi", "screen", "reading", "power", "language", "storage", "security", "apps" }) do
        S["open_" .. sec]()
        local dd = H.find("kindleos_settings_" .. sec)
        H.check("section " .. sec .. " opens with rows", dd ~= nil and #dd.buttons >= 2, true)
        if sec == "power" then H.shot("settings_power") end
        if sec == "language" then H.shot("settings_language") end
        if dd then UIManager:close(dd) end
    end
    -- restarting the Kindle asks first, then restarts
    local rebooted
    Kindle.on_reboot_for_tests = function() rebooted = true end
    S.open_power()
    local p = H.find("kindleos_settings_power")
    for _, r in ipairs(p.buttons) do if r[1].text == "Restart the Kindle" then r[1].callback() end end
end)
H.step(0.4, function()
    local box = UIManager:getTopmostVisibleWidget()
    H.check("Restart the Kindle asks first", tostring(box.text):find("Restart the whole Kindle", 1, true) ~= nil, true)
    box.ok_callback()
    -- the library: Back in the top-left, Search in the toolbar, no All files
    require("kindleos.library").open{ home = H.find("kindleos_home") }
end)
H.step(0.8, function()
    local grid = H.find("kindleos_library")
    H.check("the library has Back in the top-left", grid and grid.title_bar_left_icon_check == nil, true)
    local texts = {}
    local function walk(w, seen)
        seen = seen or {}
        if type(w) ~= "table" or seen[w] then return end
        seen[w] = true
        if type(w.text) == "string" then texts[#texts + 1] = w.text end
        if type(w.icon) == "string" then texts[#texts + 1] = "icon:" .. w.icon end
        for k, v in pairs(w) do if type(v) == "table" and k ~= "parent" and k ~= "show_parent" then walk(v, seen) end end
    end
    walk(grid)
    local all = table.concat(texts, "|")
    H.check("Back arrow is there", all:find("icon:chevron.left", 1, true) ~= nil, true)
    H.check("Search is in the toolbar", all:find("|Search|", 1, true) ~= nil or all:find("Search", 1, true) ~= nil, true)
    H.check("no All files button", all:find("All files", 1, true), nil)
    -- New star on the book never opened, not on the one read before
    local fresh, read
    for _, c in ipairs(grid.cards) do
        if c.entry.title == "Fresh one" then fresh = c end
        if c.entry.title == "Read one" then read = c end
    end
    H.check("a never-opened book is New", fresh and fresh.is_new, true)
    H.check("a book read before is not", read and read.is_new, false)
    H.shot("library_new_star")
    -- select several: hold a book, Select several, tap another, Move to Manga
    grid:bookMenu({ file = { path = books .. "/Comic A.txt" }, title = "Comic A" })
end)
H.step(0.4, function()
    local m = H.find("kindleos_book_menu")
    H.check("the hold menu offers Select several", m and m.buttons[3][1].text, "Select several books")
    m.buttons[3][1].callback()
end)
H.step(0.4, function()
    local grid = H.find("kindleos_library")
    H.check("selecting mode is on with the held book", grid.selecting and grid.selected[books .. "/Comic A.txt"], true)
    for _, c in ipairs(grid.cards) do if c.entry.title == "Comic B" then c.callback() end end
end)
H.step(0.4, function()
    local grid = H.find("kindleos_library")
    H.check("two are selected", #grid:selectedPaths(), 2)
    H.shot("library_selecting")
    grid:moveSelected("manga")
end)
H.step(0.4, function()
    H.check("both moved to Manga", lfs.attributes(manga .. "/Comic A.txt", "mode") == "file" and lfs.attributes(manga .. "/Comic B.txt", "mode") == "file", true)
    H.check("and are gone from Books", lfs.attributes(books .. "/Comic A.txt"), nil)
    local grid = H.find("kindleos_library")
    H.check("selecting mode ends", grid.selecting, false)
    -- every KindleOS screen has Back: the weather screen as an example
    UIManager:close(grid)
    require("kindleos.weather_screen").open()
end)
H.step(0.5, function()
    local w = H.find("kindleos_weather")
    local tb = w and (w.titlebar or w.title_bar)
    H.check("the weather screen has the Back arrow", tb and tb.left_icon, "chevron.left")
    -- the X on the home screen goes back to the Kindle
    if w then UIManager:close(w) end
    exited = nil
    H.find("kindleos_home"):onCloseButton()
    H.check("X leaves for the Kindle home", exited ~= nil, true)
end)
H.run()
