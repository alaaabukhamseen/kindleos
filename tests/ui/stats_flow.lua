-- Runs inside headless KOReader: builds a small reading-history database like KOReader's own, then checks the numbers
-- and the screen. Also a missing database and a corrupt one give a plain message instead of a crash.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local Stats = require("kindleos.stats")
local Screen = require("kindleos.tools.stats_screen")
local SQ3 = require("lua-ljsqlite3/init")

local dir = os.getenv("KO_HOME")
local path = dir .. "/stats_test.sqlite3"
local now = os.time()
local function at(days_ago, hour) return now - days_ago * 86400 - ((tonumber(os.date("%H", now)) - hour) * 3600) end

H.step(0.2, function()
    H.dismiss_popups()
    local s, err = Stats.summary(dir .. "/nothing.sqlite3")
    H.check("no database gives a plain message", s == nil and err:find("No reading history") ~= nil, true)
    local f = io.open(dir .. "/bad.sqlite3", "w"); f:write("not a database"); f:close()
    s, err = Stats.summary(dir .. "/bad.sqlite3")
    H.check("a broken database gives a message, not a crash", s == nil and type(err) == "string", true)
    H.check("minutes text", Stats.minutes_text(65 * 60) .. "," .. Stats.minutes_text(23 * 60) .. "," .. Stats.minutes_text(0), "1h 05m,23m,0m")

    local db = SQ3.open(path)
    db:exec("CREATE TABLE book (id integer PRIMARY KEY, title text, authors text, pages integer, last_open integer, total_read_time integer, total_read_pages integer)")
    db:exec("CREATE TABLE page_stat_data (id_book integer, page integer, start_time integer, duration integer, total_pages integer)")
    db:exec("INSERT INTO book VALUES (1, 'Dune', 'Herbert', 10, 0, 0, 0), (2, 'Emma', 'Austen', 100, 0, 0, 0)")
    -- Dune: all 10 pages read (finished). Emma: 3 of 100 pages.
    -- today 20 min, yesterday 10 min, two days ago 5 min => a 3 day streak; 20 days ago 30 min (in the month only)
    local ins = function(book, page, t, dur) db:exec(string.format("INSERT INTO page_stat_data VALUES (%d, %d, %d, %d, 10)", book, page, t, dur)) end
    for p = 1, 10 do ins(1, p, at(0, 12), 120) end              -- 20 min today
    for p = 1, 3 do ins(2, p, at(1, 12), 200) end                -- 10 min yesterday
    ins(2, 4, at(2, 12), 300)                                    -- 5 min two days ago
    ins(2, 5, at(20, 12), 1800)                                  -- 30 min, 20 days ago
    db:close()
end)
H.step(0.2, function()
    local s = Stats.summary(path, now)
    H.check("summary reads", s ~= nil, true)
    H.check("today = 20 minutes", s.today, 1200)
    H.check("7 days = 35 minutes", s.week, 2100)
    H.check("30 days = 65 minutes", s.month, 3900)
    H.check("streak is 3 days", s.streak, 3)
    H.check("one book finished", s.finished, 1)
    H.check("two books tracked", s.books, 2)
    H.check("per-day has 7 entries, today last", #s.per_day == 7 and s.per_day[7] == 1200, true)
    H.check("top book is Emma (more time this month)", s.top[1].title, "Emma")
    H.check("the file was not changed (still readable twice)", Stats.summary(path, now) ~= nil, true)
    -- streak counts from yesterday when today has no reading yet
    H.check("streak survives a day with no reading yet", Stats.streak({ [os.date("%Y-%m-%d", now - 86400)] = true, [os.date("%Y-%m-%d", now - 2 * 86400)] = true }, now), 2)
    H.check("a gap breaks the streak", Stats.streak({ [os.date("%Y-%m-%d", now - 2 * 86400)] = true }, now), 0)
    H.scr = Screen.open(path)
end)
H.step(0.8, function()
    H.shot("stats")
    H.scr:onClose()
    local missing = Screen.open(dir .. "/nothing.sqlite3")
end)
H.step(0.6, function() H.shot("stats_empty") end)
H.run()
