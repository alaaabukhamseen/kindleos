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

print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
