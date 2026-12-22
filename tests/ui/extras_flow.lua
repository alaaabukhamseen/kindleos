-- "First seen" for a name, crash reports, the battery guard and the What's new page.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local Crash = require("kindleos.crash")
local Power = require("kindleos.power")
local Notices = require("kindleos.notices")
local First = require("kindleos.firstseen")

local home_dir = os.getenv("KO_HOME") .. "/kindle_home"
lfs.mkdir(home_dir)
G_reader_settings:saveSetting("home_dir", home_dir)
local book = home_dir .. "/names.txt"
do
    local f = assert(io.open(book, "wb"))
    f:write("The same day began.\n\n")
    for i = 1, 40 do f:write("Filler line number " .. i .. " about nothing.\n\n") end
    f:write("Then Sam walked in, a tall sailor.\n\n")
    for i = 1, 400 do f:write("More filler " .. i .. " here.\n\n") end
    f:write("Much later Sam left.\n")
    f:close()
end
local function reader() return require("apps/reader/readerui").instance end

H.step(0.3, function()
    H.dismiss_popups()
    local log = "old\n./luajit: plugins/other.lua:1: boom\nstack traceback:\n\t[C]: in ?\n"
    H.check("another plugin's error is not sent", Crash.find(log), nil)
    log = log .. "secret line\n./luajit: plugins/kindleos.koplugin/kindleos/x.lua:5: /mnt/us/documents/My Secret Book.epub\nstack traceback:\n\tin x.lua:5\nafter\n"
    local c = Crash.find(log)
    H.check("a KindleOS error is found", c ~= nil and c:find("x.lua:5", 1, true) ~= nil, true)
    H.check("without the book's name or other lines", c:find("Secret Book", 1, true) == nil and c:find("after", 1, true) == nil and c:find("secret line", 1, true) == nil, true)

    local offs = 0
    local net = { isWifiOn = function() return true end, turnOffWifi = function() offs = offs + 1 end }
    Power.guard{ battery = { percent = 50 }, net = net }
    Power.guard{ battery = { percent = 10, charging = true }, net = net }
    H.check("not while charged enough or charging", offs, 0)
    Power.guard{ battery = { percent = 10 }, net = net }
    Power.guard{ battery = { percent = 9 }, net = net }
    H.check("low battery turns Wi-Fi off once", offs, 1)

    local jobs = {}
    local level = 40
    local function opts(now) return { now = now, read = function() return { percent = level, charging = true } end, later = function(_, fn) jobs[#jobs + 1] = fn end } end
    Power.plug_event(true, opts(1000))
    jobs[1]()
    H.check("warns when the battery does not rise", H.find("kindleos_charging") ~= nil, true)
    UIManager:close(H.find("kindleos_charging"))
    Power.plug_event(true, opts(5000))
    level = 55
    jobs[2]()
    H.check("says nothing when it does rise", H.find("kindleos_charging"), nil)
    Power.plug_event(false, opts(9000))
    Power.plug_event(true, opts(9005))
    Power.plug_event(false, opts(9010))
    H.check("warns about a flickering charger", Power.plug_event(true, opts(9015)), "flicker")
    UIManager:close(H.find("kindleos_charging"))

    G_reader_settings:delSetting("kindleos_whats_new")
    G_reader_settings:saveSetting("kindleos_seen_version", "0.0.1")
    local Changes = require("kindleos.changes")
    Changes[require("kindleos.version")] = "test notes"
    Notices.note_version()
    local w = Notices.take_whats_new()
    H.check("a new version brings its What's new page", w and w.notes, "test notes")
    H.dismiss_popups()
    require("apps/reader/readerui"):showReader(book)
end)
H.step(3, function()
    local ui = reader()
    H.check("the book is open", ui ~= nil and ui.rolling ~= nil, true)
    local hit = First.first(ui, "Sam")
    H.check("the name is found as a whole word, not inside 'same'", hit and (hit.next_text or ""):find("walked", 1, true) ~= nil, true)
    local v = First.show(ui, "Sam,")
    H.check("the window says where", v ~= nil and v.text:find("walked", 1, true) ~= nil, true)
    UIManager:close(v)
    H.check("the hold menu has the button", ui.highlight._highlight_buttons["13_kindleos_first_seen"] ~= nil, true)
    ui.dictionary:onLookupWord("Sam", true)
end)
H.step(2, function()
    local popup = UIManager:getTopmostVisibleWidget()
    local function find(t, depth)
        if type(t) ~= "table" or depth > 6 then return end
        if t.text == "First seen" and t.callback then return t end
        for _, v in ipairs(t) do local f = find(v, depth + 1); if f then return f end end
    end
    local b = popup and popup.button_table and find(popup.button_table.buttons, 0)
    H.check("the dictionary window has First seen", b ~= nil, true)
    H.shot("first_seen_dictionary")
    if b then b.callback() end
end)
H.step(1, function()
    H.check("and it opens the first place", H.find("kindleos_first_seen") ~= nil, true)
    UIManager:close(H.find("kindleos_first_seen"))
    reader():onClose()
end)
H.run()
