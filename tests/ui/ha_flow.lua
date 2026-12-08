-- Runs inside headless KOReader against a pretend Home Assistant: login rules, listing, tapping a light, a bad token.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local HA = require("kindleos.tools.ha")
local Screen = require("kindleos.tools.ha_screen")
local port, token, logf = os.getenv("KINDLEOS_HA_PORT"), os.getenv("KINDLEOS_HA_TOKEN"), os.getenv("KINDLEOS_HA_LOG")
local function log_text() local f = io.open(logf, "r"); if not f then return "" end local t = f:read("*a"); f:close(); return t end

local scr
H.step(0.3, function()
    H.dismiss_popups()
    H.check("not set up yet", HA.is_configured(), false)
    H.check("an internet address is refused", (HA.clean_url("8.8.8.8")), nil)
    H.check("https is refused", (HA.clean_url("https://192.168.1.5")), nil)
    H.check("home address gets the default port", HA.clean_url("192.168.1.5"), "http://192.168.1.5:8123")
    H.check(".local works", HA.clean_url("homeassistant.local"), "http://homeassistant.local:8123")
    H.check("a short token is refused", (HA.save_login("127.0.0.1:" .. port, "short")), false)
    H.check("a wrong token saves", HA.save_login("127.0.0.1:" .. port, "wrong-token-0123456789abcdef"), true)
    local list, err = HA.list()
    H.check("a wrong token is explained", list == nil and err:find("refused the token") ~= nil, true)
    H.check("the pretend HA saw the refusal", log_text():find("REFUSED", 1, true) ~= nil, true)
    H.check("the right token saves", HA.save_login("127.0.0.1:" .. port, token), true)
    list = HA.list()
    H.check("the list loads", list ~= nil, true)
    H.check("cameras are not shown (not a kind we handle)", #list, 6)
    H.check("lights come first", list[1].domain, "light")
    H.check("a light shows ON", (function() for _, e in ipairs(list) do if e.id == "light.bedroom" then return e.text end end end)(), "ON")
    HA.set_shown({ "light.kitchen", "light.bedroom", "lock.door", "scene.movie", "sensor.temp" })
    scr = Screen.open()
end)
H.step(1.5, function()
    H.shot("ha_tiles")
    local names = {}
    for _, b in ipairs(scr.buttons) do names[#names + 1] = b.label end
    local joined = table.concat(names, "|")
    H.check("chosen things are tiles", joined:find("Kitchen light", 1, true) ~= nil and joined:find("Front door", 1, true) ~= nil, true)
    H.check("unchosen things are not", joined:find("Desk fan", 1, true), nil)
    for _, b in ipairs(scr.buttons) do if b.label == "Kitchen light" then b.on_press() end end
end)
H.step(0.8, function()
    H.check("tapping the light called toggle", log_text():find("CALL homeassistant/toggle light.kitchen", 1, true) ~= nil, true)
    local on
    for _, e in ipairs(scr.entities) do if e.id == "light.kitchen" then on = e.on end end
    H.check("the tile now shows it on", on, true)
    for _, b in ipairs(scr.buttons) do if b.label == "Front door" then b.on_press() end end
end)
H.step(0.8, function()
    H.check("the door was unlocked", log_text():find("CALL lock/unlock lock.door", 1, true) ~= nil, true)
    for _, b in ipairs(scr.buttons) do if b.label == "Movie time" then b.on_press() end end
end)
H.step(0.8, function()
    H.check("the scene was started", log_text():find("CALL scene/turn_on scene.movie", 1, true) ~= nil, true)
    for _, b in ipairs(scr.buttons) do if b.label == "Choose" then b.on_press() end end
end)
H.step(0.6, function()
    H.shot("ha_choose")
    local names = {}
    for _, b in ipairs(scr.buttons) do names[#names + 1] = b.label end
    H.check("choosing shows everything", table.concat(names, "|"):find("Desk fan", 1, true) ~= nil, true)
    for _, b in ipairs(scr.buttons) do if b.label == "Desk fan" then b.on_press() end end
end)
H.step(0.5, function()
    local has
    for _, id in ipairs(HA.config().shown) do if id == "switch.fan" then has = true end end
    H.check("the fan was added to the screen", has, true)
    scr:onClose()
    HA.forget()
    H.check("forgetting removes the login", HA.is_configured(), false)
    HA.save_login("127.0.0.1:" .. port, token)
    HA.forget()
end)
H.run()
