local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local Sync = require("kindleos.sync")
local SyncUI = require("kindleos.sync_ui")
local Home = require("kindleos.home")
local site, device_pw = os.getenv("KINDLEOS_SITE"), os.getenv("KINDLEOS_DEVICE_PW")
local home

H.step(0.5, function()
    H.dismiss_popups()
    local old = H.find("kindleos_home"); if old then UIManager:close(old) end
    H.check("not connected yet", Sync.is_configured(), false)
    home = Home:new{}
    UIManager:show(home)
end)
H.step(0.5, function()
    H.dismiss_popups()
    H.check("status says not connected", home.status.text, "Not connected to a website yet.")
    H.check("first button invites to connect", home.sync_button.text, "Connect to my website")
    H.check("there is a Continue reading row", home.continue_row ~= nil, true)
    H.check("with no book yet it says so", home.continue_row.subtitle:find("My library", 1, true) ~= nil, true)
    H.check("the whole home screen fits on the Kindle", home[1]:getSize().h <= require("device").screen:getHeight(), true)
    H.shot("70_home_not_connected")
    -- a real finger tap on the Games tile (through KOReader's gesture system, not a direct call)
    local d = home.tiles[1].dimen
    UIManager:sendEvent(require("ui/event"):new("Gesture", { ges = "tap", pos = require("ui/geometry"):new{ x = d.x + d.w / 2, y = d.y + d.h / 2, w = 0, h = 0 } }))
    -- connect: the same thing the setup dialog does when you press Save
    H.check("saving the login works", (Sync.set_credentials(site, device_pw)), true)
    home:refreshStatus()
end)
H.step(0.05, function()
    -- a double tap must not run the action twice
    local n = 0
    local t = require("kindleos.uikit").Tile:new{ icon = "", label = "x", width = 100, height = 100, callback = function() n = n + 1 end }
    t:onTap(); t:onTap()
    H.double_tap_tile = function() return n end
end)
H.step(0.4, function()
    H.check("a double tap runs the action once", H.double_tap_tile(), 1)
end)
H.step(0.6, function()
    local top = UIManager:getTopmostVisibleWidget()
    H.check("a real tap on the Games tile opens the games list", tostring(top and top.title), "Games")
    if top and top.title == "Games" then UIManager:close(top) end
end)
H.step(0.2, function()
    -- a real tap on the Terminal tile starts KOReader's terminal emulator
    local d = home.tiles[5].dimen
    H.check("the fifth tile is the terminal", home.tiles[5].label, "Terminal")
    UIManager:sendEvent(require("ui/event"):new("Gesture", { ges = "tap", pos = require("ui/geometry"):new{ x = d.x + d.w / 2, y = d.y + d.h / 2, w = 0, h = 0 } }))
end)
H.step(1.0, function()
    local term = H.find("kindleos_terminal")
    H.check("the Terminal tile opens the KindleOS terminal", term ~= nil, true)
    H.check("it started a shell", term and term.s and term.s.pty ~= nil, true)
    H.shot("71_terminal")
    if term then term:endTab() end
end)
H.step(0.2, function()
    -- KindleOS adds Arabic to the keyboard's globe key once, and never removes or re-adds anything
    local K = require("kindleos.keyboard")
    G_reader_settings:delSetting("kindleos_arabic_keyboard_added")
    G_reader_settings:saveSetting("keyboard_layouts", { "en", "fr" })
    H.check("Arabic is added to the layouts", K.enable_arabic_once(), true)
    H.check("the existing layouts stay in front", table.concat(G_reader_settings:readSetting("keyboard_layouts"), ","), "en,fr,ar")
    G_reader_settings:saveSetting("keyboard_layouts", { "en", "fr" })
    H.check("a second time it does nothing (the user may have removed it)", K.enable_arabic_once(), false)
    H.check("and the layouts are untouched", table.concat(G_reader_settings:readSetting("keyboard_layouts"), ","), "en,fr")
    G_reader_settings:delSetting("keyboard_layouts")
    H.check("an empty list gets English and Arabic", K.enable("ar") and table.concat(G_reader_settings:readSetting("keyboard_layouts"), ","), "en,ar")
    G_reader_settings:saveSetting("keyboard_layouts", { "en", "fr", "de", "es" })
    H.check("KOReader keeps at most 4 layouts: nothing is dropped", K.enable("ar"), false)
    G_reader_settings:saveSetting("keyboard_layouts", { "en", "ar" })
end)
H.step(0.2, function()
    local home = H.find("kindleos_home")
    H.check("the home screen has 12 tiles (with Settings, Jobman and KOReader) and no Status tile", #home.tiles, 12)
    for _, t in ipairs(home.tiles) do H.check("no tile is called Status", t.label ~= "Status", true) end
    H.check("tile 10 is Settings", home.tiles[10].label, "Settings")
    H.check("tile 11 is Jobman", home.tiles[11].label, "Jobman")
    H.check("tile 12 is KOReader", home.tiles[12].label, "KOReader")
    H.shot("05_home_12_tiles")
end)
H.step(0.3, function()
    -- the X at the top goes straight back to the Kindle (KOReader closes) unless set to KOReader
    local Kindle = require("kindleos.kindle")
    local exited
    Kindle.on_exit_for_tests = function(cmd) exited = { cmd = cmd } end
    local Home = require("kindleos.home")
    H.check("the X goes to the Kindle by default", Home.x_goes_to(), "kindle")
    H.find("kindleos_home"):onCloseButton()
    H.check("pressing X closes KOReader (back to the Kindle home)", exited ~= nil, true)
    H.check("and KindleOS is gone", H.find("kindleos_home"), nil)
    -- the Kindle's own Settings app opens a moment after KOReader closed
    exited = nil
    Kindle.open_app(Kindle.SETTINGS_APP)
    H.check("opening the Kindle settings closes KOReader", exited ~= nil, true)
    H.check("and asks the Kindle's app manager for its Settings", exited and exited.cmd, "lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.settings")
    H.check("a strange app name is refused", Kindle.open_app("app://x; rm -rf /"), false)
    -- Jobman is found in the Kindle's app list or KPM's package list
    local apps = "app://com.lab126.booklet.home\napp://com.example.jobman\n"
    H.check("Jobman found in the app list", (Kindle.find_jobman(function(c) return c:find("appreg") and apps or "" end) or {}).app, "app://com.example.jobman")
    H.check("Jobman found in KPM's list", (Kindle.find_jobman(function(c) return c:find("kpm") and "koreader 2026.07\njobman 1.2\n" or "" end) or {}).kpm, "jobman")
    H.check("no Jobman: nil", Kindle.find_jobman(function() return "" end), nil)
    -- set to KOReader: the X only closes KindleOS
    G_reader_settings:saveSetting("kindleos_x_goes_to", "koreader")
    exited = nil
    local home = Home:new{}
    UIManager:show(home)
    home:onCloseButton()
    H.check("set to KOReader: X does not close KOReader", exited, nil)
    G_reader_settings:delSetting("kindleos_x_goes_to")
    Kindle.on_exit_for_tests = nil
    UIManager:show(Home:new{}) -- back to the home screen for the steps after this
end)
H.step(0.3, function()
    -- PIN: stored only as a salted hash; wrong tries; a wait after too many
    local Pin = require("kindleos.pin")
    H.check("no PIN at first", Pin.is_set(), false)
    H.check("a PIN must be 4 to 8 digits", Pin.valid("12") or Pin.valid("12a4") or Pin.valid("123456789"), false)
    H.check("setting a PIN works", Pin.set("2468"), true)
    local f = io.open(require("datastorage"):getSettingsDir() .. "/kindleos_pin.lua"); local txt = f:read("*a"); f:close()
    H.check("the PIN itself is not on disk", txt:find("2468", 1, true), nil)
    Pin.lock()
    H.check("after sleep it is needed again", Pin.needed(), true)
    H.check("a wrong PIN is refused", (Pin.check("1111")), false)
    H.check("the right PIN unlocks", (Pin.check("2468")), true)
    Pin.lock()
    for _ = 1, Pin.MAX_TRIES do Pin.check("0000") end
    H.check("too many wrong tries: a wait", Pin.wait_left() > 0, true)
    H.check("even the right PIN waits", (Pin.check("2468")), false)
    Pin.remove()
    H.check("PIN removed", Pin.is_set(), false)
    -- KindleOS asks for it when it opens
    Pin.set("1357"); Pin.lock()
    local KO = require("kindleos.pin")
    require("kindleos.home") -- (loaded)
    local plugin_open = function() require("kindleos.pin").ask(function() end, function() end) end
    plugin_open()
    H.check("a PIN box is shown", H.find("kindleos_pin") ~= nil, true)
    H.shot("06_pin")
    UIManager:close(H.find("kindleos_pin"))
    KO.remove()
end)
H.step(0.3, function()
    -- the Settings screen
    require("kindleos.settings_ui").open{}
end)
H.step(0.4, function()
    local d = H.find("kindleos_settings")
    H.check("Settings opens", d ~= nil, true)
    local texts = {}
    for _, r in ipairs(d and d.buttons or {}) do texts[#texts + 1] = r[1].text end
    local all = table.concat(texts, "|")
    for _, want in ipairs({ "Wi-Fi and network", "Screen", "Reading", "Sleep and power", "Language and time", "Storage", "Security", "KindleOS", "Apps (Jobman, Kindle settings)", "About this Kindle" }) do
        H.check("Settings has " .. want, all:find(want, 1, true) ~= nil, true)
    end
    H.shot("07_settings")
    UIManager:close(d)
end)
H.step(0.4, function()
    -- swipe down from the top edge: the status panel appears; a tap closes it
    local Geom = require("ui/geometry")
    UIManager:sendEvent(require("ui/event"):new("Gesture", { ges = "swipe", direction = "south", distance = 300, time = require("ui/time").now(), pos = Geom:new{ x = 500, y = 60, w = 0, h = 0 } }))
end)
H.step(0.5, function()
    local top = UIManager:getTopmostVisibleWidget()
    H.check("swiping down from the top shows the status panel", top and top.name, "kindleos_status_panel")
    local L = require("kindleos.statuspanel").lines()
    H.check("it shows the time, date and battery", L.time:match("^%d%d:%d%d$") ~= nil and #L.date > 5 and L.battery:find("Battery", 1, true) ~= nil, true)
    H.shot("73_status_panel")
    top:update() -- the panel refreshes itself while open: re-reading must work
    H.check("the open panel can refresh itself", top.w_time.text:match("^%d%d:%d%d$") ~= nil, true)
    local SP = require("kindleos.statuspanel")
    -- brightness: a fake power device records what the buttons would do
    local fake = { fl_min = 0, fl_max = 24, level = 10, on = true,
        frontlightIntensity = function(s) return s.level end, isFrontlightOn = function(s) return s.on end,
        setIntensity = function(s, v) s.level = v end, toggleFrontlight = function(s) s.on = not s.on end }
    local Device = require("device")
    local real_has = Device.hasFrontlight
    Device.hasFrontlight = function() return true end -- (the desktop test device has none)
    local st = SP.light_state(fake)
    H.check("brightness state is read", st and st.level == 10 and st.max == 24, true)
    H.check("plus raises the brightness by a step", SP.change_light(1, fake), 12)
    H.check("minus lowers it again", SP.change_light(-1, fake), 10)
    fake.level = 23; H.check("it never goes above the maximum", SP.change_light(1, fake), 24)
    fake.level = 1; H.check("it never goes below the minimum", SP.change_light(-1, fake), 0)
    SP.toggle_light(fake); H.check("on/off toggles the light", fake.on, false)
    local with_light = SP:new{}
    H.check("the panel shows brightness controls on a device with a front light", with_light.light_row ~= nil, true)
    H.check("it also has Wi-Fi and dark mode switches", with_light.wifi_btn ~= nil and with_light.night_btn ~= nil, true)
    H.check("the Wi-Fi label names Wi-Fi", with_light:wifiText():find("Wi-Fi", 1, true) ~= nil, true)
    -- dark mode: toggles KOReader's own setting, and the label follows (then put it back for the screenshots)
    local night_before = SP:night_on()
    local night_after = SP.toggle_night_mode()
    H.check("dark mode switches", night_after, not night_before)
    H.check("KOReader's setting follows", G_reader_settings:isTrue("night_mode"), night_after)
    H.check("the button label follows", with_light:nightText(), string.format("Dark mode: %s", night_after and "On" or "Off"))
    SP.toggle_night_mode()
    H.check("dark mode switches back", SP:night_on(), night_before)
    -- Wi-Fi: the switch is pressed (the host's real network is not touched)
    local NetworkMgr = require("ui/network/manager")
    local real_on, real_off, real_is = NetworkMgr.toggleWifiOn, NetworkMgr.toggleWifiOff, NetworkMgr.isWifiOn
    local calls = { on = 0, off = 0 }
    NetworkMgr.isWifiOn = function() return false end
    NetworkMgr.toggleWifiOn = function() calls.on = calls.on + 1 end
    NetworkMgr.toggleWifiOff = function() calls.off = calls.off + 1 end
    H.check("the Wi-Fi button works", SP.toggle_wifi(), true)
    H.check("Wi-Fi off -> it is turned on", calls.on, 1)
    NetworkMgr.isWifiOn = function() return true end
    SP.toggle_wifi()
    H.check("Wi-Fi on -> it is turned off", calls.off, 1)
    NetworkMgr.toggleWifiOn, NetworkMgr.toggleWifiOff, NetworkMgr.isWifiOn = real_on, real_off, real_is
    UIManager:show(with_light)
    H.shot("74_status_panel_brightness")
    -- a real finger tap on the + button must reach the button (and not just close the panel)
    local pd = Device:getPowerDevice()
    local real_change, plus_calls = SP.change_light, 0
    SP.change_light = function(d, p) plus_calls = plus_calls + (d == 1 and 1 or 0); return real_change(d, p) end -- (the desktop power device cannot hold a value)
    local pb = with_light.light_row[3].dimen
    UIManager:sendEvent(require("ui/event"):new("Gesture", { ges = "tap", pos = require("ui/geometry"):new{ x = pb.x + pb.w / 2, y = pb.y + pb.h / 2, w = 0, h = 0 } }))
    H.after_plus = function()
        H.check("tapping + reaches the + button", plus_calls, 1)
        H.check("and the panel stays open", H.find("kindleos_status_panel") ~= nil, true)
        SP.change_light = real_change
        UIManager:close(with_light)
    
    end
    Device.hasFrontlight = real_has
    if top and top.name == "kindleos_status_panel" then top:onTap() end
end)
H.step(0.5, function() H.after_plus() end)
H.step(0.4, function()
    local top = UIManager:getTopmostVisibleWidget()
    H.check("a tap closes the status panel", top and top.name ~= "kindleos_status_panel", true)
end)
H.step(0.4, function()
    H.check("status now names the website", home.status.text:find("Connected to 127.0.0.1:3055", 1, true) ~= nil, true)
    H.check("not synced yet is honest", home.status.text:find("synced", 1, true) == nil, true)
    H.check("first button is now just Sync now", home.sync_button.text, "Sync now")
    -- one tap on the button syncs, and the line under the title updates by itself
    home.sync_button.callback()
end)
H.step(1.5, function()
    H.dismiss_popups()
    local top = UIManager:getTopmostVisibleWidget()
    H.log("info: after one tap the top widget is: " .. tostring(top and (top.title or top.name)))
    local lfs = require("libs/libkoreader-lfs")
    H.check("the sync really ran: the book arrived", lfs.attributes(Sync.library_dir() .. "/Books/Dune.epub", "mode"), "file")
    H.check("the result box was shown", tostring(top and top.title):find("Sync done", 1, true) ~= nil, true)
    UIManager:close(top)
    H.check("status shows the last sync", home.status.text:find("synced just now", 1, true) ~= nil, true)
    H.shot("71_home_connected")
end)
H.step(0.4, function()
    -- Continue reading: KOReader remembers the last book; KindleOS shows it with its progress
    local path = Sync.library_dir() .. "/Books/Dune.epub"
    G_reader_settings:saveSetting("lastfile", path)
    local ds = require("docsettings"):open(path)
    ds:saveSetting("percent_finished", 0.42)
    ds:flush()
    local c = require("kindleos.continue").current()
    H.check("Continue reading finds the last book", c and c.title, "Dune")
    H.check("and its progress", c and math.floor(c.percent * 100 + 0.5), 42)
    local again = Home:new{}
    H.check("the home row shows the book", again.continue_row.title, "Dune")
    H.check("and the percentage", again.continue_row.right, "42%")
    H.shot("75_home_continue")
end)
H.step(0.4, function()
    -- Check connection: one small request, and a plain answer
    require("kindleos.sync_ui").check()
end)
H.step(0.6, function()
    local top = UIManager:getTopmostVisibleWidget()
    H.check("check connection finds the website", tostring(top and top.text):find("Connected to", 1, true) ~= nil, true)
    H.shot("76_check_connection")
    UIManager:close(top)
end)
H.step(0.4, function()
    -- the connection menu still lets you change the website
    SyncUI.open()
end)
H.step(0.4, function()
    local d = UIManager:getTopmostVisibleWidget()
    H.check("menu is called Website connection", tostring(d.title):find("Website connection", 1, true) ~= nil, true)
    H.check("menu shows which website", tostring(d.title):find("127.0.0.1:3055", 1, true) ~= nil, true)
    H.check("menu offers pairing without a password", d.buttons[3][1].text, "Pair with a website (no password)")
    H.check("menu offers changing the website or password", d.buttons[4][1].text, "Change website or password")
    H.shot("72_connection_menu")
    UIManager:close(d)
    -- after turning the Kindle off and on (a fresh start) the login is still there
    local fresh = require("luasettings"):open(require("datastorage"):getSettingsDir() .. "/kindleos_sync.lua")
    H.check("the login is on disk for the next start", fresh:readSetting("password"), device_pw)
    H.check("a new home screen still says connected", Home:new{}.status.text:find("Connected to", 1, true) ~= nil, true)
end)
H.run()
