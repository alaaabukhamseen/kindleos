-- Reading numbers from KOReader's own statistics database (settings/statistics.sqlite3).
-- Stats.summary() never changes that file: it opens it read-only.
local DataStorage = require("datastorage")

local Stats = {}

function Stats.db_path() return DataStorage:getSettingsDir() .. "/statistics.sqlite3" end

--- Seconds -> "1h 05m" / "23m" / "0m".
function Stats.minutes_text(sec)
    sec = tonumber(sec) or 0
    local m = math.floor(sec / 60 + 0.5)
    if m >= 60 then return string.format("%dh %02dm", math.floor(m / 60), m % 60) end
    return m .. "m"
end

--- Days in a row (counting back from today, or from yesterday if today has no reading yet) with any reading.
--- `days` is a set of "YYYY-MM-DD" strings.
function Stats.streak(days, now)
    local d = now
    if not days[os.date("%Y-%m-%d", d)] then d = d - 86400 end
    local n = 0
    while days[os.date("%Y-%m-%d", d)] do
        n = n + 1
        d = d - 86400
        if n > 3660 then break end
    end
    return n
end

--- Returns { today, week, month, streak, finished, top = { {title, seconds}... }, per_day = { [1..7] = seconds (oldest first) }, books }
--- or nil and a plain message.
function Stats.summary(path, now)
    path = path or Stats.db_path()
    now = now or os.time()
    local lfs = require("libs/libkoreader-lfs")
    if lfs.attributes(path, "mode") ~= "file" then
        return nil, "No reading history yet. Read a book for a while and come back."
    end
    local ok, SQ3 = pcall(require, "lua-ljsqlite3/init")
    if not ok then return nil, "This KOReader cannot read its statistics." end
    local okdb, conn = pcall(SQ3.open, path, "ro")
    if not okdb or not conn then return nil, "Could not open the reading history." end
    local out = { today = 0, week = 0, month = 0, streak = 0, finished = 0, top = {}, per_day = {}, books = 0 }
    local okq, err = pcall(function()
        local since = now - 365 * 86400
        local rows, n = conn:exec(string.format(
            "SELECT strftime('%%Y-%%m-%%d', start_time, 'unixepoch', 'localtime') AS d, SUM(duration) AS s FROM page_stat_data WHERE start_time >= %d GROUP BY d", since))
        local by_day = {}
        if rows then for i = 1, n do by_day[rows[1][i]] = tonumber(rows[2][i]) or 0 end end
        local set = {}
        for d, s in pairs(by_day) do if s > 0 then set[d] = true end end
        out.streak = Stats.streak(set, now)
        for back = 0, 29 do
            local s = by_day[os.date("%Y-%m-%d", now - back * 86400)] or 0
            if back == 0 then out.today = s end
            if back < 7 then out.week = out.week + s end
            out.month = out.month + s
        end
        for i = 1, 7 do out.per_day[i] = by_day[os.date("%Y-%m-%d", now - (7 - i) * 86400)] or 0 end
        local t, tn = conn:exec(string.format(
            "SELECT b.title, SUM(p.duration) AS s FROM page_stat_data p JOIN book b ON b.id = p.id_book WHERE p.start_time >= %d GROUP BY p.id_book ORDER BY s DESC LIMIT 3",
            now - 30 * 86400))
        if t then for i = 1, tn do out.top[#out.top + 1] = { title = t[1][i], seconds = tonumber(t[2][i]) or 0 } end end
        local f = conn:exec([[SELECT COUNT(*) FROM book b WHERE b.pages > 0 AND
            (SELECT COUNT(DISTINCT page) FROM page_stat_data p WHERE p.id_book = b.id) >= 0.9 * b.pages]])
        if f then out.finished = tonumber(f[1][1]) or 0 end
        local c = conn:exec("SELECT COUNT(*) FROM book")
        if c then out.books = tonumber(c[1][1]) or 0 end
    end)
    pcall(function() conn:close() end)
    if not okq then return nil, "The reading history could not be read (" .. tostring(err):sub(1, 60) .. ")." end
    return out
end

return Stats
