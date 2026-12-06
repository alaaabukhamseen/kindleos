-- The weather the website sends with each sync, shown in the status panel.
-- The Kindle never talks to a weather service: it stores the value the website fetched and shows it.
-- Pure parts (clean, describe) load without KOReader so they can be tested on their own.
local Weather = {}

--- A weather value from the website, checked. Returns { temperature, code, is_day, place } or nil.
function Weather.clean(w)
    if type(w) ~= "table" then return nil end
    local t, c = w.temperature, w.code
    if type(t) ~= "number" or t ~= t or t < -90 or t > 60 then return nil end
    if type(c) ~= "number" or c ~= math.floor(c) or c < 0 or c > 99 then return nil end
    local place = type(w.place) == "string" and w.place:sub(1, 80) or ""
    place = place:gsub("[%z\1-\31\127]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    return { temperature = math.floor(t + 0.5), code = c, is_day = w.is_day == true, place = place }
end

local WORDS = {
    [0] = "clear", [1] = "mainly clear", [2] = "partly cloudy", [3] = "overcast",
    [45] = "fog", [48] = "freezing fog",
    [51] = "light drizzle", [53] = "drizzle", [55] = "heavy drizzle",
    [56] = "freezing drizzle", [57] = "freezing drizzle",
    [61] = "light rain", [63] = "rain", [65] = "heavy rain",
    [66] = "freezing rain", [67] = "freezing rain",
    [71] = "light snow", [73] = "snow", [75] = "heavy snow", [77] = "snow grains",
    [80] = "light rain showers", [81] = "rain showers", [82] = "heavy rain showers",
    [85] = "snow showers", [86] = "heavy snow showers",
    [95] = "thunderstorm", [96] = "thunderstorm with hail", [99] = "thunderstorm with hail",
}

--- "clear", "partly cloudy", ... for a WMO weather code.
function Weather.describe(code, is_day)
    if code == 0 and is_day == false then return "clear night" end
    return WORDS[code] or "weather unknown"
end

--- "Riyadh: 24°C, clear" (or "24°C, clear" when the website sent no city name).
function Weather.text(w)
    w = Weather.clean(w)
    if not w then return nil end
    local place = w.place ~= "" and (w.place .. ": ") or ""
    return string.format("%s%d°C, %s", place, w.temperature, Weather.describe(w.code, w.is_day))
end

--- The line the status panel shows: the stored weather, with "(old)" when the last sync was long ago. nil when none.
function Weather.line(now)
    local w = Weather.current()
    if not w then return nil end
    local text = Weather.text(w)
    if w.updated and (now or os.time()) - w.updated > 12 * 3600 then text = text .. " (old)" end
    return text
end

local function store()
    local DataStorage = require("datastorage")
    local LuaSettings = require("luasettings")
    return LuaSettings:open(DataStorage:getSettingsDir() .. "/kindleos_weather.lua")
end

--- Keep a value from the manifest. Returns true, or false when it is not usable.
function Weather.save(w)
    local clean = Weather.clean(w)
    if not clean then return false end
    clean.updated = os.time()
    local s = store()
    s:saveSetting("weather", clean)
    s:flush()
    return true
end

--- Forget the stored value (the website has no city set any more).
function Weather.clear()
    local s = store()
    s:delSetting("weather")
    s:flush()
end

--- The stored value (with .updated), or nil when none was ever received.
function Weather.current()
    local ok, w = pcall(function() return store():readSetting("weather") end)
    if not ok then return nil end
    local clean = Weather.clean(w)
    if not clean then return nil end
    clean.updated = type(w.updated) == "number" and w.updated or nil
    return clean
end

return Weather
