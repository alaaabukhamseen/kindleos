-- Prayer times, worked out on the Kindle itself (no internet): the sun's position for the city's coordinates,
-- with the angles of the chosen method. Umm al-Qura (Makkah) is the default. Times are in the city's own time,
-- so they are right even when the Kindle's time zone is not set; the Kindle's clock must be right.
-- Pure parts (times, next_prayer) load without KOReader so they can be tested on their own.
local Prayer = {}

-- name, lat, lon, UTC offset (hours)
Prayer.CITIES = {
    { "Riyadh", 24.7136, 46.6753, 3 }, { "Makkah", 21.4225, 39.8262, 3 }, { "Madinah", 24.4672, 39.6111, 3 },
    { "Jeddah", 21.4858, 39.1925, 3 }, { "Dammam", 26.4207, 50.0888, 3 }, { "Al Khobar", 26.2172, 50.1971, 3 },
    { "Al Ahsa (Hofuf)", 25.3830, 49.5860, 3 }, { "Qatif", 26.5560, 49.9960, 3 }, { "Taif", 21.2703, 40.4158, 3 },
    { "Tabuk", 28.3835, 36.5662, 3 }, { "Abha", 18.2164, 42.5053, 3 }, { "Buraidah", 26.3260, 43.9750, 3 },
    { "Hail", 27.5114, 41.7208, 3 }, { "Jazan", 16.8892, 42.5511, 3 }, { "Najran", 17.4924, 44.1277, 3 },
    { "Kuwait City", 29.3759, 47.9774, 3 }, { "Manama", 26.2285, 50.5860, 3 }, { "Doha", 25.2854, 51.5310, 3 },
    { "Abu Dhabi", 24.4539, 54.3773, 4 }, { "Dubai", 25.2048, 55.2708, 4 }, { "Muscat", 23.5880, 58.3829, 4 },
    { "Amman", 31.9539, 35.9106, 3 }, { "Baghdad", 33.3152, 44.3661, 3 }, { "Damascus", 33.5138, 36.2765, 3 },
    { "Beirut", 33.8938, 35.5018, 2 }, { "Jerusalem", 31.7683, 35.2137, 2 }, { "Cairo", 30.0444, 31.2357, 2 },
    { "Khartoum", 15.5007, 32.5599, 2 }, { "Sanaa", 15.3694, 44.1910, 3 }, { "Tunis", 36.8065, 10.1815, 1 },
    { "Algiers", 36.7538, 3.0588, 1 }, { "Rabat", 34.0209, -6.8416, 1 }, { "Istanbul", 41.0082, 28.9784, 3 },
    { "London", 51.5074, -0.1278, 0 }, { "Kuala Lumpur", 3.1390, 101.6869, 8 }, { "Jakarta", -6.2088, 106.8456, 7 },
}

-- fajr angle, isha angle (or minutes after maghrib)
Prayer.METHODS = {
    { id = "umm_al_qura", name = "Umm al-Qura (Makkah)", fajr = 18.5, isha_minutes = 90 },
    { id = "mwl", name = "Muslim World League", fajr = 18, isha = 17 },
    { id = "egypt", name = "Egyptian", fajr = 19.5, isha = 17.5 },
    { id = "karachi", name = "Karachi", fajr = 18, isha = 18 },
    { id = "gulf", name = "Gulf", fajr = 19.5, isha_minutes = 90 },
    { id = "isna", name = "North America (ISNA)", fajr = 15, isha = 15 },
}
Prayer.NAMES = { "Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha" }
Prayer.ARABIC = { Fajr = "الفجر", Sunrise = "الشروق", Dhuhr = "الظهر", Asr = "العصر", Maghrib = "المغرب", Isha = "العشاء" }

local rad, deg = math.pi / 180, 180 / math.pi
local function dsin(d) return math.sin(d * rad) end
local function dcos(d) return math.cos(d * rad) end
local function fix(a, b) a = a - b * math.floor(a / b); return a < 0 and a + b or a end

local function julian(y, m, d)
    if m <= 2 then y = y - 1; m = m + 12 end
    local A = math.floor(y / 100)
    local B = 2 - A + math.floor(A / 4)
    return math.floor(365.25 * (y + 4716)) + math.floor(30.6001 * (m + 1)) + d + B - 1524.5
end

-- declination and equation of time for a Julian day
local function sun(jd)
    local D = jd - 2451545.0
    local g = fix(357.529 + 0.98560028 * D, 360)
    local q = fix(280.459 + 0.98564736 * D, 360)
    local L = fix(q + 1.915 * dsin(g) + 0.020 * dsin(2 * g), 360)
    local e = 23.439 - 0.00000036 * D
    local RA = math.atan2(dcos(e) * dsin(L), dcos(L)) * deg / 15
    local eqt = q / 15 - fix(RA, 24)
    if eqt > 12 then eqt = eqt - 24 elseif eqt < -12 then eqt = eqt + 24 end
    local decl = math.asin(dsin(e) * dsin(L)) * deg
    return decl, eqt
end

--- Today's times for a place: { Fajr = h, Sunrise = h, ... } in hours of the city's local day (e.g. 4.95 = 04:57).
--- opts: method (id), asr ("shafii" default or "hanafi").
function Prayer.times(y, m, d, lat, lon, tz, opts)
    opts = opts or {}
    local method = Prayer.METHODS[1]
    for _, mm in ipairs(Prayer.METHODS) do if mm.id == opts.method then method = mm end end
    local jd = julian(y, m, d) - lon / (15 * 24)
    local decl, eqt = sun(jd + 0.5)
    local noon = 12 - eqt - lon / 15 + tz
    local function hour_angle(angle) -- hours from noon when the sun is `angle` degrees below the horizon
        local c = (-dsin(angle) - dsin(lat) * dsin(decl)) / (dcos(lat) * dcos(decl))
        if c > 1 or c < -1 then return nil end
        return math.acos(c) * deg / 15
    end
    local function asr_angle(factor)
        local a = -math.atan(1 / (factor + math.tan(math.abs(lat - decl) * rad))) * deg
        return a
    end
    local rise = hour_angle(0.833)
    local fajr = hour_angle(method.fajr)
    local asr = hour_angle(asr_angle(opts.asr == "hanafi" and 2 or 1))
    local t = { Dhuhr = noon + 1 / 60 } -- a minute after the sun passes its highest point
    if rise then t.Sunrise, t.Maghrib = noon - rise, noon + rise end
    if fajr then t.Fajr = noon - fajr end
    if asr then t.Asr = noon + asr end
    if method.isha_minutes then
        if t.Maghrib then t.Isha = t.Maghrib + method.isha_minutes / 60 end
    else
        local isha = hour_angle(method.isha)
        if isha then t.Isha = noon + isha end
    end
    return t
end

--- "04:57" (24-hour) or "4:57 AM"
function Prayer.clock(h, twelve)
    if not h then return "--:--" end
    local mins = math.floor(h * 60 + 0.5) % (24 * 60)
    local hh, mm = math.floor(mins / 60), mins % 60
    if twelve then
        local suffix = hh < 12 and "AM" or "PM"
        local h12 = hh % 12
        if h12 == 0 then h12 = 12 end
        return string.format("%d:%02d %s", h12, mm, suffix)
    end
    return string.format("%02d:%02d", hh, mm)
end

--- The next prayer after `now` (UTC seconds) for a city: { name, at (UTC seconds), in_seconds }.
--- Sunrise is not a prayer and is skipped.
function Prayer.next_prayer(now, city, opts)
    local tz = city[4]
    for day = 0, 1 do
        -- the city's calendar day (counted in whole days since 1970) and its midnight in UTC seconds
        local local_day = math.floor((now + tz * 3600) / 86400) + day
        local midnight_utc = local_day * 86400 - tz * 3600
        local dt = os.date("!*t", local_day * 86400)
        local times = Prayer.times(dt.year, dt.month, dt.day, city[2], city[3], tz, opts)
        for _, name in ipairs(Prayer.NAMES) do
            if name ~= "Sunrise" and times[name] then
                local at = midnight_utc + math.floor(times[name] * 3600 + 0.5)
                if at > now then return { name = name, at = at, in_seconds = at - now, hours = times[name] } end
            end
        end
    end
end

--- "1 h 20 min" / "12 min" / "now"
function Prayer.span(seconds)
    local m = math.floor(seconds / 60 + 0.5)
    if m < 1 then return "now" end
    if m < 60 then return string.format("%d min", m) end
    return string.format("%d h %d min", math.floor(m / 60), m % 60)
end

-- ---------------------------------------------------------------------------------------------
-- settings and screens (need KOReader)
-- ---------------------------------------------------------------------------------------------
function Prayer.city()
    local name = G_reader_settings and G_reader_settings:readSetting("kindleos_prayer_city")
    if not name then return nil end
    for _, c in ipairs(Prayer.CITIES) do if c[1] == name then return c end end
end
function Prayer.opts()
    return {
        method = G_reader_settings:readSetting("kindleos_prayer_method") or "umm_al_qura",
        asr = G_reader_settings:readSetting("kindleos_prayer_asr") or "shafii",
    }
end

--- The line on the home screen: "Asr 14:48  -  in 1 h 20 min", or nil when no city is set.
function Prayer.home_line(now)
    local city = Prayer.city()
    if not city then return nil end
    local n = Prayer.next_prayer(now or os.time(), city, Prayer.opts())
    if not n then return nil end
    local twelve = G_reader_settings:isTrue("twelve_hour_clock")
    return string.format("%s %s  -  in %s", n.name, Prayer.clock(n.hours, twelve), Prayer.span(n.in_seconds))
end

--- Today's five times on one screen.
function Prayer.show_today()
    local UIManager = require("ui/uimanager")
    local TextViewer = require("ui/widget/textviewer")
    local city = Prayer.city()
    if not city then return Prayer.choose_city(function() Prayer.show_today() end) end
    local now = os.time()
    local dt = os.date("!*t", now + city[4] * 3600)
    local t = Prayer.times(dt.year, dt.month, dt.day, city[2], city[3], city[4], Prayer.opts())
    local twelve = G_reader_settings:isTrue("twelve_hour_clock")
    local lines = { string.format("%s  -  %04d-%02d-%02d", city[1], dt.year, dt.month, dt.day), "" }
    for _, name in ipairs(Prayer.NAMES) do
        lines[#lines + 1] = string.format("%-8s %-6s  %s", name, Prayer.ARABIC[name], Prayer.clock(t[name], twelve))
    end
    local n = Prayer.next_prayer(now, city, Prayer.opts())
    if n then lines[#lines + 1] = ""; lines[#lines + 1] = string.format("Next: %s in %s", n.name, Prayer.span(n.in_seconds)) end
    UIManager:show(TextViewer:new{ name = "kindleos_prayer", title = "Prayer times  -  مواقيت الصلاة", text = table.concat(lines, "\n") })
end

function Prayer.choose_city(after)
    local UIManager = require("ui/uimanager")
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    local rows, row = {}, {}
    for _, c in ipairs(Prayer.CITIES) do
        row[#row + 1] = { text = c[1], callback = function()
            UIManager:close(dialog)
            G_reader_settings:saveSetting("kindleos_prayer_city", c[1]); G_reader_settings:flush()
            if after then after() end
        end }
        if #row == 3 then rows[#rows + 1] = row; row = {} end
    end
    if #row > 0 then rows[#rows + 1] = row end
    rows[#rows + 1] = { { text = "Turn prayer times off", callback = function()
        UIManager:close(dialog)
        G_reader_settings:delSetting("kindleos_prayer_city"); G_reader_settings:flush()
        if after then after() end
    end } }
    dialog = ButtonDialog:new{ name = "kindleos_prayer_city", title = "Prayer times: your city", title_align = "center", buttons = rows }
    UIManager:show(dialog)
end

function Prayer.choose_method(after)
    local UIManager = require("ui/uimanager")
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    local rows = {}
    local cur = Prayer.opts()
    for _, m in ipairs(Prayer.METHODS) do
        rows[#rows + 1] = { { text = (m.id == cur.method and "✓ " or "") .. m.name, callback = function()
            UIManager:close(dialog)
            G_reader_settings:saveSetting("kindleos_prayer_method", m.id); G_reader_settings:flush()
            if after then after() end
        end } }
    end
    rows[#rows + 1] = { { text = "Asr: " .. (cur.asr == "hanafi" and "Hanafi (later)" or "Standard (Shafi'i, Maliki, Hanbali)"), callback = function()
        UIManager:close(dialog)
        G_reader_settings:saveSetting("kindleos_prayer_asr", cur.asr == "hanafi" and "shafii" or "hanafi"); G_reader_settings:flush()
        Prayer.choose_method(after)
    end } }
    dialog = ButtonDialog:new{ title = "Prayer times: method", title_align = "center", buttons = rows }
    UIManager:show(dialog)
end

return Prayer
