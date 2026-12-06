-- kindleos/tools/dates.lua: calendar arithmetic, checked against known dates.
package.path = "kindleos.koplugin/?.lua;" .. package.path
local D = require("kindleos.tools.dates")
local fails, total = 0, 0
local function check(name, got, want)
    total = total + 1
    if got ~= want then fails = fails + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
check("epoch", D.to_days(1970, 1, 1), 0); check("a day later", D.to_days(1970, 1, 2), 1)
check("before the epoch", D.to_days(1969, 12, 31), -1); check("2000-01-01", D.to_days(2000, 1, 1), 10957)
check("2024-02-29 (leap day)", D.to_days(2024, 2, 29), 19782)
for _, dt in ipairs({ { 1970, 1, 1 }, { 2000, 2, 29 }, { 1900, 3, 1 }, { 2100, 12, 31 }, { 1, 1, 1 }, { 9999, 12, 31 }, { 2026, 12, 2 } }) do
    local y, m, d = D.from_days(D.to_days(dt[1], dt[2], dt[3]))
    check("round trip " .. D.format(dt[1], dt[2], dt[3]), D.format(y, m, d), D.format(dt[1], dt[2], dt[3]))
end
check("leap 2000", D.is_leap(2000), true); check("not leap 1900", D.is_leap(1900), false); check("leap 2024", D.is_leap(2024), true)
check("feb 2024", D.days_in_month(2024, 2), 29); check("feb 2023", D.days_in_month(2023, 2), 28)
check("valid", D.valid(2026, 12, 2), true); check("no feb 30", D.valid(2026, 2, 30), false); check("no month 13", D.valid(2026, 13, 1), false)
check("no 29 feb 2023", D.valid(2023, 2, 29), false); check("yes 29 feb 2024", D.valid(2024, 2, 29), true); check("no day 0", D.valid(2026, 1, 0), false)
check("weekday 1970-01-01 is Thursday", D.weekday(1970, 1, 1), 4); check("2026-12-02 is a Wednesday", D.weekday(2026, 12, 2), 3)
check("2000-01-01 was a Saturday", D.weekday(2000, 1, 1), 6); check("2024-02-29 was a Thursday", D.weekday(2024, 2, 29), 4)
local y, m, d = D.parse("20261202"); check("parse digits", D.format(y, m, d), "2026-12-02")
y, m, d = D.parse("2026-02-30"); check("parse refuses a date that does not exist", y, nil); check("parse refuses junk", D.parse("hello"), nil)
check("parse refuses short", D.parse("2026120"), nil)
local r = D.between({ 2026, 1, 1 }, { 2026, 12, 31 })
check("days in a year minus one", r.days, 364); check("weeks", r.weeks, 52); check("extra days", r.extra_days, 0)
check("calendar diff months", r.months, 11); check("calendar diff days", r.rem_days, 30); check("calendar diff years", r.years, 0)
r = D.between({ 2000, 2, 29 }, { 2026, 12, 2 })
check("long span years", r.years, 26); check("long span months", r.months, 9); check("long span days", r.rem_days, 3)
check("long span total days", r.days, 9773)
r = D.between({ 2026, 12, 2 }, { 2026, 1, 15 })
check("backwards is negative", r.days, -321); check("backwards sign", r.sign, -1); check("backwards still has a calendar diff", r.months, 10)
r = D.between({ 2026, 5, 5 }, { 2026, 5, 5 }); check("same day", r.days, 0); check("same day sign", r.sign, 0); check("no weekdays", r.weekdays, 0)
r = D.between({ 2026, 12, 2 }, { 2026, 12, 9 }); check("one week", r.weeks, 1); check("5 weekdays in a week", r.weekdays, 5)
r = D.between({ 2026, 12, 5 }, { 2026, 12, 7 }); check("Sat to Mon: only the Saturday and Sunday pass", r.weekdays, 0)
r = D.between({ 2026, 12, 4 }, { 2026, 12, 7 }); check("Fri to Mon counts the Friday", r.weekdays, 1)
r = D.between({ 2026, 1, 31 }, { 2026, 3, 1 }); check("month end borrow: 1 month", r.months, 1); check("month end borrow: 1 day", r.rem_days, 1)
check("30 days later", select(3, D.add_days(2026, 12, 2, 30)), 1); check("30 days later month", select(2, D.add_days(2026, 12, 2, 30)), 1)
check("year rolls over", select(1, D.add_days(2026, 12, 31, 1)), 2027); check("back a day over the leap day", select(3, D.add_days(2024, 3, 1, -1)), 29)
print(string.format("%d checks, %d failures", total, fails))
os.exit(fails == 0 and 0 or 1)
