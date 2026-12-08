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
    local clean = { temperature = math.floor(t + 0.5), code = c, is_day = w.is_day == true, place = place }
    local days = Weather.clean_days(w.daily)
    if #days > 0 then clean.daily = days end
    return clean
end

--- The forecast from the website: a list of { date = "2026-12-08", code, max, min, rain? }. Bad days are left out; at most 7.
function Weather.clean_days(list)
    local out = {}
    if type(list) ~= "table" then return out end
    for _i, d in ipairs(list) do
        if #out >= 7 then break end
        if type(d) == "table" and type(d.date) == "string" and d.date:match("^%d%d%d%d%-%d%d%-%d%d$")
            and type(d.code) == "number" and d.code == math.floor(d.code) and d.code >= 0 and d.code <= 99
            and type(d.max) == "number" and d.max == d.max and d.max >= -90 and d.max <= 60
            and type(d.min) == "number" and d.min == d.min and d.min >= -90 and d.min <= 60 then
            local day = { date = d.date, code = d.code, max = math.floor(d.max + 0.5), min = math.floor(d.min + 0.5) }
            if type(d.rain) == "number" and d.rain >= 0 and d.rain <= 100 then day.rain = math.floor(d.rain + 0.5) end
            out[#out + 1] = day
        end
    end
    return out
end

local DAY_NAMES = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

--- "Monday" for "2026-12-07", or "" when the date is not a real date. today (same format) gives "Today".
function Weather.day_name(date, today)
    if date == today then return "Today" end
    local y, m, d = date:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not y then return "" end
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if m < 1 or m > 12 or d < 1 or d > 31 then return "" end
    -- day of the week (Sakamoto's method); 0 = Sunday
    local t = { 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 }
    if m < 3 then y = y - 1 end
    local w = (y + math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400) + t[m] + d) % 7
    return DAY_NAMES[w + 1]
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

--- "just now", "5 min ago", "3 h ago", "2 days ago" for a number of seconds.
function Weather.ago(seconds)
    if type(seconds) ~= "number" or seconds < 0 then seconds = 0 end
    if seconds < 90 then return "just now" end
    if seconds < 3600 then return string.format("%d min ago", math.floor(seconds / 60 + 0.5)) end
    if seconds < 86400 then return string.format("%d h ago", math.floor(seconds / 3600 + 0.5)) end
    local days = math.floor(seconds / 86400)
    return string.format("%d day%s ago", days, days == 1 and "" or "s")
end

--- The describe() words with a capital first letter, for headings and rows.
function Weather.title_case(code, is_day)
    local words = Weather.describe(code, is_day)
    return (words:gsub("^%l", string.upper))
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
