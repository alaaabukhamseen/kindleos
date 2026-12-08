package.path = "kindleos.koplugin/?.lua;" .. package.path
local W = require("kindleos.weather")
local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then failures = failures + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end

local c = W.clean({ temperature = 23.6, code = 1, is_day = true, place = "  Riyadh, Saudi Arabia \n" })
check("temperature is rounded", c.temperature, 24)
check("place is trimmed", c.place, "Riyadh, Saudi Arabia")
check("day flag", c.is_day, true)
check("no place is fine", W.clean({ temperature = 5, code = 0 }).place, "")
check("a string temperature is refused", W.clean({ temperature = "hot", code = 0 }), nil)
check("NaN is refused", W.clean({ temperature = 0 / 0, code = 0 }), nil)
check("absurd temperature is refused", W.clean({ temperature = 400, code = 0 }), nil)
check("bad code is refused", W.clean({ temperature = 20, code = 150 }), nil)
check("fractional code is refused", W.clean({ temperature = 20, code = 1.5 }), nil)
check("a long place is cut", #W.clean({ temperature = 20, code = 1, place = string.rep("a", 500) }).place, 80)
check("control characters are removed", W.clean({ temperature = 20, code = 1, place = "a\0b\1c" }).place, "abc")
check("text", W.text({ temperature = 24, code = 0, is_day = true, place = "Riyadh" }), "Riyadh: 24°C, clear")
check("clear night", W.text({ temperature = 18, code = 0, is_day = false }), "18°C, clear night")
check("unknown code has words", W.describe(42, true), "weather unknown")
check("not a table", W.clean("x"), nil)

-- the forecast
local f = W.clean({ temperature = 20, code = 1, daily = {
    { date = "2026-12-08", code = 3, max = 29.4, min = 17.6, rain = 10.2 },
    { date = "2026-12-09", code = 61, max = 27, min = 16 },
    { date = "tomorrow", code = 1, max = 20, min = 10 },
    { date = "2026-12-11", code = 150, max = 20, min = 10 },
    { date = "2026-12-12", code = 1, max = 400, min = 10 },
    { date = "2026-12-13", code = 1, max = "hot", min = 10 },
    "junk",
    { date = "2026-12-14", code = 2, max = 22, min = 11, rain = 500 },
} })
check("good days kept, bad days dropped", #f.daily, 3)
check("max is rounded", f.daily[1].max, 29)
check("min is rounded", f.daily[1].min, 18)
check("rain is rounded", f.daily[1].rain, 10)
check("rain is optional", f.daily[2].rain, nil)
check("absurd rain percentage is ignored but the day stays", f.daily[3].rain, nil)
check("no forecast means no daily field", W.clean({ temperature = 20, code = 1 }).daily, nil)
check("a forecast that is not a list is ignored", W.clean({ temperature = 20, code = 1, daily = "x" }).daily, nil)
check("current weather survives a bad forecast", W.clean({ temperature = 20, code = 1, daily = { { date = 5 } } }).temperature, 20)
local many = {}
for i = 1, 12 do many[i] = { date = string.format("2026-12-%02d", i), code = 1, max = 5, min = 1 } end
check("at most 7 days", #W.clean({ temperature = 20, code = 1, daily = many }).daily, 7)
check("day name", W.day_name("2026-12-08", "2026-12-01"), "Tuesday")
check("today", W.day_name("2026-12-08", "2026-12-08"), "Today")
check("leap day", W.day_name("2028-02-29", ""), "Tuesday")
check("century", W.day_name("2000-01-01", ""), "Saturday")
check("bad date has no name", W.day_name("2026-13-40", ""), "")
check("junk has no name", W.day_name("x", ""), "")

print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
