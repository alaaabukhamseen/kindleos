-- Dates: how many days between two dates, in days, weeks, and years-months-days; which weekdays they fall on.
-- Plain calendar arithmetic (no time zones, no clock), so it is the same everywhere.
local Dates = {}

local MONTH_DAYS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
Dates.WEEKDAYS = { "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" }

function Dates.is_leap(y) return (y % 4 == 0 and y % 100 ~= 0) or y % 400 == 0 end

function Dates.days_in_month(y, m)
    if m == 2 and Dates.is_leap(y) then return 29 end
    return MONTH_DAYS[m]
end

function Dates.valid(y, m, d)
    if type(y) ~= "number" or type(m) ~= "number" or type(d) ~= "number" then return false end
    if y ~= math.floor(y) or m ~= math.floor(m) or d ~= math.floor(d) then return false end
    if y < 1 or y > 9999 or m < 1 or m > 12 or d < 1 then return false end
    return d <= Dates.days_in_month(y, m)
end

--- Days since 1970-01-01 (negative before it). Howard Hinnant's civil-days algorithm.
function Dates.to_days(y, m, d)
    if m <= 2 then y = y - 1 end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local mp = (m + 9) % 12
    local doy = math.floor((153 * mp + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end

--- The reverse of to_days: y, m, d.
function Dates.from_days(z)
    z = z + 719468
    local era = math.floor(z / 146097)
    local doe = z - era * 146097
    local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
    local y = yoe + era * 400
    local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
    local mp = math.floor((5 * doy + 2) / 153)
    local d = doy - math.floor((153 * mp + 2) / 5) + 1
    local m = mp < 10 and mp + 3 or mp - 9
    if m <= 2 then y = y + 1 end
    return y, m, d
end

--- 1 = Monday ... 7 = Sunday.
function Dates.weekday(y, m, d)
    return (Dates.to_days(y, m, d) + 3) % 7 + 1 -- 1970-01-01 was a Thursday (4)
end

--- Parse "YYYYMMDD" or "YYYY-MM-DD" to y, m, d, or nil.
function Dates.parse(s)
    local y, m, d = tostring(s):match("^(%d%d%d%d)%-?(%d%d)%-?(%d%d)$")
    if not y then return nil end
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if Dates.valid(y, m, d) then return y, m, d end
end

function Dates.format(y, m, d) return string.format("%04d-%02d-%02d", y, m, d) end

--- Monday to Friday days from a (included) up to b (not included), a <= b, both as day numbers.
local function count_weekdays(a, b)
    local n = b - a
    local full, rest = math.floor(n / 7), n % 7
    local count = full * 5
    local first = (a + 3) % 7 -- 0 = Monday
    for i = 0, rest - 1 do
        if (first + i) % 7 < 5 then count = count + 1 end
    end
    return count
end

--- How far apart are two dates? a and b are { y, m, d }. Returns
--- { days = signed days from a to b, weeks, extra_days (of the weeks), years, months, rem_days (calendar difference),
---   weekdays = Mon-Fri days between, sign = -1/0/1 }.
function Dates.between(a, b)
    local da, db = Dates.to_days(a[1], a[2], a[3]), Dates.to_days(b[1], b[2], b[3])
    local sign = db > da and 1 or (db < da and -1 or 0)
    local lo, hi = a, b
    if sign < 0 then lo, hi = b, a end
    local n = math.abs(db - da)
    -- calendar difference: whole months first (a day that does not exist in the target month, like 31 Feb, becomes the
    -- month's last day), then the days left over
    local total = (hi[1] - lo[1]) * 12 + (hi[2] - lo[2])
    local function plus_months(k)
        local idx = lo[1] * 12 + (lo[2] - 1) + k
        local y, m = math.floor(idx / 12), idx % 12 + 1
        return Dates.to_days(y, m, math.min(lo[3], Dates.days_in_month(y, m)))
    end
    local hi_n = Dates.to_days(hi[1], hi[2], hi[3])
    if plus_months(total) > hi_n then total = total - 1 end
    local years, months = math.floor(total / 12), total % 12
    local days = hi_n - plus_months(total)
    local lo_days, hi_days = math.min(da, db), math.max(da, db)
    return {
        days = db - da, sign = sign, weeks = math.floor(n / 7), extra_days = n % 7,
        years = years, months = months, rem_days = days, weekdays = count_weekdays(lo_days, hi_days),
    }
end

--- Add (or subtract) days to a date: y, m, d.
function Dates.add_days(y, m, d, n)
    return Dates.from_days(Dates.to_days(y, m, d) + n)
end

return Dates
