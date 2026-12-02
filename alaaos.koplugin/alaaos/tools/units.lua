-- The unit converter's brain: categories of units, and how to go from one to another.
-- Each unit has a factor to the category's base unit (so any unit converts to any other through the base).
-- Temperature is the exception: it has its own formulas.
local Units = {}

Units.categories = {
    { id = "length", name = "Length", base = "m", units = {
        { "mm", "millimetre", 0.001 }, { "cm", "centimetre", 0.01 }, { "m", "metre", 1 }, { "km", "kilometre", 1000 },
        { "in", "inch", 0.0254 }, { "ft", "foot", 0.3048 }, { "yd", "yard", 0.9144 }, { "mi", "mile", 1609.344 },
        { "nmi", "nautical mile", 1852 },
    } },
    { id = "weight", name = "Weight", base = "kg", units = {
        { "mg", "milligram", 1e-6 }, { "g", "gram", 0.001 }, { "kg", "kilogram", 1 }, { "t", "tonne", 1000 },
        { "oz", "ounce", 0.028349523125 }, { "lb", "pound", 0.45359237 }, { "st", "stone", 6.35029318 },
    } },
    { id = "temperature", name = "Temperature", units = {
        { "°C", "Celsius" }, { "°F", "Fahrenheit" }, { "K", "Kelvin" },
    } },
    { id = "volume", name = "Volume", base = "L", units = {
        { "mL", "millilitre", 0.001 }, { "L", "litre", 1 }, { "m³", "cubic metre", 1000 },
        { "tsp", "teaspoon (US)", 0.00492892159375 }, { "tbsp", "tablespoon (US)", 0.01478676478125 },
        { "fl oz", "fluid ounce (US)", 0.0295735295625 }, { "cup", "cup (US)", 0.2365882365 },
        { "pt", "pint (US)", 0.473176473 }, { "qt", "quart (US)", 0.946352946 }, { "gal", "gallon (US)", 3.785411784 },
    } },
    { id = "area", name = "Area", base = "m²", units = {
        { "cm²", "square centimetre", 0.0001 }, { "m²", "square metre", 1 }, { "km²", "square kilometre", 1e6 },
        { "ha", "hectare", 1e4 }, { "in²", "square inch", 0.00064516 }, { "ft²", "square foot", 0.09290304 },
        { "ac", "acre", 4046.8564224 }, { "mi²", "square mile", 2589988.110336 },
    } },
    { id = "speed", name = "Speed", base = "m/s", units = {
        { "m/s", "metre per second", 1 }, { "km/h", "kilometre per hour", 1 / 3.6 }, { "mph", "mile per hour", 0.44704 },
        { "kn", "knot", 1852 / 3600 }, { "ft/s", "foot per second", 0.3048 },
    } },
    { id = "time", name = "Time", base = "s", units = {
        { "ms", "millisecond", 0.001 }, { "s", "second", 1 }, { "min", "minute", 60 }, { "h", "hour", 3600 },
        { "d", "day", 86400 }, { "wk", "week", 604800 }, { "yr", "year (365 days)", 31536000 },
    } },
    { id = "data", name = "Digital storage", base = "B", units = {
        { "bit", "bit", 0.125 }, { "B", "byte", 1 }, { "KB", "kilobyte (1000)", 1e3 }, { "MB", "megabyte (1000²)", 1e6 },
        { "GB", "gigabyte (1000³)", 1e9 }, { "TB", "terabyte (1000⁴)", 1e12 },
        { "KiB", "kibibyte (1024)", 1024 }, { "MiB", "mebibyte (1024²)", 1024 ^ 2 }, { "GiB", "gibibyte (1024³)", 1024 ^ 3 },
    } },
    { id = "pressure", name = "Pressure", base = "Pa", units = {
        { "Pa", "pascal", 1 }, { "kPa", "kilopascal", 1000 }, { "bar", "bar", 1e5 }, { "psi", "pound per square inch", 6894.757293168 },
        { "atm", "atmosphere", 101325 }, { "mmHg", "millimetre of mercury", 133.322387415 },
    } },
}

function Units.category(id)
    for _, c in ipairs(Units.categories) do if c.id == id then return c end end
end

local function to_celsius(v, unit)
    if unit == "°C" then return v elseif unit == "°F" then return (v - 32) * 5 / 9 else return v - 273.15 end
end
local function from_celsius(c, unit)
    if unit == "°C" then return c elseif unit == "°F" then return c * 9 / 5 + 32 else return c + 273.15 end
end

--- Convert `value` from unit symbol `from` to `to` inside one category. Returns the number, or nil + a message.
function Units.convert(category, value, from, to)
    local cat = type(category) == "table" and category or Units.category(category)
    if not cat then return nil, "unknown category" end
    if type(value) ~= "number" or value ~= value then return nil, "not a number" end
    local f, t
    for _, u in ipairs(cat.units) do
        if u[1] == from then f = u end
        if u[1] == to then t = u end
    end
    if not f or not t then return nil, "unknown unit" end
    if cat.id == "temperature" then
        local c = to_celsius(value, from)
        if c < -273.15 - 1e-9 then return nil, "below absolute zero" end
        return from_celsius(c, to)
    end
    return value * f[3] / t[3]
end

--- Every unit of the category, converted from `value` in `from`: { { symbol, name, value }, ... }.
function Units.all(category, value, from)
    local cat = type(category) == "table" and category or Units.category(category)
    local out = {}
    for _, u in ipairs(cat.units) do
        local v = Units.convert(cat, value, from, u[1])
        out[#out + 1] = { symbol = u[1], name = u[2], value = v }
    end
    return out
end

return Units
