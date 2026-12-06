-- kindleos/tools/units.lua: unit conversion, checked against well-known values.
package.path = "kindleos.koplugin/?.lua;" .. package.path
local Units = require("kindleos.tools.units")
local Calc = require("kindleos.tools.calc")
local fails, total = 0, 0
local function check(name, got, want)
    total = total + 1
    if got ~= want then fails = fails + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
local function c(cat, v, a, b) local r, err = Units.convert(cat, v, a, b); return r and Calc.format(r) or ("ERR " .. tostring(err)) end

check("km to m", c("length", 1, "km", "m"), "1000"); check("mile to km", c("length", 1, "mi", "km"), "1.609344")
check("inch to cm", c("length", 1, "in", "cm"), "2.54"); check("foot to inch", c("length", 1, "ft", "in"), "12")
check("yard to foot", c("length", 1, "yd", "ft"), "3"); check("same unit", c("length", 7.5, "m", "m"), "7.5")
check("kg to lb", c("weight", 1, "kg", "lb"), "2.20462262185"); check("lb to oz", c("weight", 1, "lb", "oz"), "16")
check("stone to kg", c("weight", 1, "st", "kg"), "6.35029318")
check("0 C to F", c("temperature", 0, "°C", "°F"), "32"); check("100 C to F", c("temperature", 100, "°C", "°F"), "212")
check("F to C", c("temperature", 98.6, "°F", "°C"), "37"); check("0 C to K", c("temperature", 0, "°C", "K"), "273.15")
check("K to F", c("temperature", 300, "K", "°F"), "80.33"); check("minus 40 is the same", c("temperature", -40, "°C", "°F"), "-40")
check("below absolute zero", c("temperature", -300, "°C", "K"), "ERR below absolute zero")
check("gallon to litre", c("volume", 1, "gal", "L"), "3.785411784"); check("cup to mL", c("volume", 1, "cup", "mL"), "236.5882365")
check("litre to m3", c("volume", 1000, "L", "m³"), "1"); check("quart to pint", c("volume", 1, "qt", "pt"), "2")
check("hectare to m2", c("area", 1, "ha", "m²"), "10000"); check("acre to m2", c("area", 1, "ac", "m²"), "4046.8564224")
check("km/h to m/s", c("speed", 36, "km/h", "m/s"), "10"); check("mph to km/h", c("speed", 60, "mph", "km/h"), "96.56064")
check("knot to km/h", c("speed", 1, "kn", "km/h"), "1.852")
check("hour to min", c("time", 1, "h", "min"), "60"); check("day to s", c("time", 1, "d", "s"), "86400")
check("week to day", c("time", 1, "wk", "d"), "7")
check("KB to B", c("data", 1, "KB", "B"), "1000"); check("KiB to B", c("data", 1, "KiB", "B"), "1024")
check("GiB to MiB", c("data", 1, "GiB", "MiB"), "1024"); check("byte to bit", c("data", 1, "B", "bit"), "8")
check("bar to psi", c("pressure", 1, "bar", "psi"), "14.503773773"); check("atm to kPa", c("pressure", 1, "atm", "kPa"), "101.325")
check("unknown unit", c("length", 1, "m", "zz"), "ERR unknown unit"); check("unknown category", c("nope", 1, "m", "m"), "ERR unknown category")
check("not a number", c("length", 0 / 0, "m", "km"), "ERR not a number")
local all = Units.all("length", 1, "m")
check("all gives every unit", #all, #Units.category("length").units); check("in order", all[1].symbol, "mm"); check("with values", all[1].value, 1000)
-- every unit converts to itself exactly, and a round trip comes back
for _, cat in ipairs(Units.categories) do
    for _, u in ipairs(cat.units) do
        local back = Units.convert(cat, Units.convert(cat, 123.456, u[1], cat.units[1][1]), cat.units[1][1], u[1])
        check("round trip " .. cat.id .. " " .. u[1], math.abs(back - 123.456) < 1e-9, true)
    end
end
print(string.format("%d checks, %d failures", total, fails))
os.exit(fails == 0 and 0 or 1)
