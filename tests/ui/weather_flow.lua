-- Runs inside headless KOReader. The Weather tile opens the forecast screen, with and without a stored forecast.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local Home = require("kindleos.home")
local Weather = require("kindleos.weather")

local function tap_at(x, y)
    UIManager:sendEvent(Event:new("Gesture", { ges = "tap", pos = Geom:new{ x = x, y = y, w = 0, h = 0 } }))
end
local function tap(w) tap_at(w.dimen.x + w.dimen.w / 2, w.dimen.y + w.dimen.h / 2) end
local function find_button(tbl, text)
    for _, row in ipairs(tbl.buttons_layout) do
        for _, b in ipairs(row) do if b.text == text then return b end end
    end
end

local home, screen
local function day(offset)
    return os.date("%Y-%m-%d", os.time() + offset * 86400)
end

H.step(0.5, function()
    H.dismiss_popups()
    Weather.clear()
    home = Home:new{}
    UIManager:show(home)
end)
H.step(0.6, function()
    H.check("the home screen fits with the new tile", home[1]:getSize().h <= require("device").screen:getHeight(), true)
    H.check("the eighth tile is Weather", home.tiles[8].label, "Weather")
    H.check("Tools and Weather share the last row", home.tiles[7].dimen.y, home.tiles[8].dimen.y)
    H.check("they do not overlap", home.tiles[7].dimen.x + home.tiles[7].dimen.w <= home.tiles[8].dimen.x, true)
    H.shot("92_home_with_weather")
    tap(home.tiles[8])
end)
H.step(0.8, function()
    screen = H.find("kindleos_weather")
    H.check("the Weather tile opens the weather screen", screen ~= nil, true)
    UIManager:forceRePaint()
    H.shot("93_weather_empty")
    local update = screen.buttons and find_button(screen.buttons, "Update (sync now)")
    H.check("it has an Update button", update ~= nil, true)
    H.check("it fits the screen", screen[1]:getSize().h <= require("device").screen:getHeight(), true)
    screen:onClose()
    H.check("closing removes it", H.find("kindleos_weather"), nil)
    Weather.save({ temperature = 24, code = 2, is_day = true, place = "Riyadh, Saudi Arabia", daily = {
        { date = day(0), code = 2, max = 29, min = 17, rain = 10 },
        { date = day(1), code = 61, max = 27, min = 16, rain = 80 },
        { date = day(2), code = 0, max = 30, min = 18 },
        { date = day(3), code = 95, max = 25, min = 15, rain = 60 },
        { date = day(4), code = 71, max = 4, min = -2, rain = 40 },
    } })
    require("kindleos.weather_screen").open()
end)
H.step(0.8, function()
    screen = H.find("kindleos_weather")
    UIManager:forceRePaint()
    H.shot("94_weather_forecast")
    H.check("the screen fits with five days", screen[1]:getSize().h <= require("device").screen:getHeight(), true)
    local w = Weather.current()
    H.check("the forecast was stored", w.daily and #w.daily, 5)
    H.check("the first day is today", Weather.day_name(w.daily[1].date, os.date("%Y-%m-%d")), "Today")
    -- Update runs the sync (replaced here so no network is touched)
    local SyncUI = require("kindleos.sync_ui")
    local real = SyncUI.sync_now
    local called = 0
    SyncUI.sync_now = function(after) called = called + 1; if after then after() end end
    tap(find_button(screen.buttons, "Update (sync now)"))
    SyncUI.sync_now = real
    H.check("Update runs a sync", called, 1)
    H.check("and the screen is still there afterwards", H.find("kindleos_weather") ~= nil, true)
    tap(find_button(H.find("kindleos_weather").buttons, "Close"))
end)
H.step(0.5, function()
    H.check("Close closes it", H.find("kindleos_weather"), nil)
    Weather.clear()
end)
H.run()
