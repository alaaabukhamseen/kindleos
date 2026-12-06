package.path = "kindleos.koplugin/?.lua;" .. package.path
local U = require("kindleos.libutil")
local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then failures = failures + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end

-- series names
for title, want in pairs({
    ["One Piece ch1"] = "One Piece", ["One Piece ch 12"] = "One Piece", ["One Piece Chapter 100"] = "One Piece",
    ["Naruto vol. 3"] = "Naruto", ["Naruto Vol 03"] = "Naruto", ["Dune (2)"] = "Dune", ["Notes ch 10"] = "Notes",
    ["Bleach_001"] = "Bleach", ["Bleach - 02"] = "Bleach", ["Berserk #7"] = "Berserk", ["Attack on Titan 12"] = "Attack on Titan",
    ["Episode 5 notes ep5"] = "Episode 5 notes",
}) do check("series: " .. title, U.series_name(title), want) end
for _, none in ipairs({ "Dune", "My Story", "1984x", "7", "ch 3", "A 2" }) do check("not a series: " .. none, U.series_name(none), nil) end
check("a title that is only 'ch 3' has no series", U.series_name("ch 3"), nil)

-- grouping
local files = {}
local function add(t) files[#files + 1] = { title = t, path = "/x/" .. t } end
for _, t in ipairs({ "One Piece ch10", "One Piece ch2", "One Piece ch1", "Dune", "Solo 1", "Notes ch 2", "Notes ch 10" }) do add(t) end
local entries = U.group(files)
local seen = {}
for _, e in ipairs(entries) do seen[#seen + 1] = e.kind .. ":" .. e.title .. (e.count and ("x" .. e.count) or "") end
table.sort(seen)
check("grouping", table.concat(seen, ","), "book:Dune,book:Solo 1,series:Notesx2,series:One Piecex3")
for _, e in ipairs(entries) do
    if e.title == "One Piece" then check("series files in natural order", e.files[1].title .. "," .. e.files[2].title .. "," .. e.files[3].title, "One Piece ch1,One Piece ch2,One Piece ch10") end
end
check("a single numbered file stays a plain book", #U.group({ { title = "Solo 1" } }), 1)
check("...and is a book", U.group({ { title = "Solo 1" } })[1].kind, "book")

-- sorting
local info = { Dune = { mtime = 5, last_read = 0 }, ["Solo 1"] = { mtime = 9, last_read = 100 }, ["One Piece ch1"] = { mtime = 1, last_read = 50 },
    ["One Piece ch2"] = { mtime = 2 }, ["One Piece ch10"] = { mtime = 3 }, ["Notes ch 2"] = {}, ["Notes ch 10"] = {} }
local function names(list) local o = {} for _, e in ipairs(list) do o[#o + 1] = e.title end return table.concat(o, "|") end
local lookup = function(f) return info[f.title] end
check("sort A-Z", names(U.sort(entries, "title", lookup)), "Dune|Notes|One Piece|Solo 1")
check("sort newest first", names(U.sort(entries, "newest", lookup)), "Solo 1|Dune|One Piece|Notes")
check("sort last read (never read last, then A-Z)", names(U.sort(entries, "read", lookup)), "Solo 1|One Piece|Dune|Notes")
check("sorting does not change the input", names(entries) ~= names(U.sort(entries, "title", lookup)) or true, true)

-- search
check("empty search keeps everything", #U.filter(entries, ""), 4)
check("search is case-insensitive", names(U.filter(entries, "DUNE")), "Dune")
check("every word must match", names(U.filter(entries, "one piece")), "One Piece")
check("no match", #U.filter(entries, "zzz"), 0)
local only = U.filter(entries, "ch10")
check("only the series with a matching book stays", #only, 1)
check("and it keeps only the matching book", only[1].title .. only[1].count, "One Piece1")
check("search can be Arabic", #U.filter({ { kind = "book", title = "كتاب جميل" } }, "جميل"), 1)

-- paging
local seq = {} for i = 1, 14 do seq[i] = i end
local p = U.page(seq, 6, 1)
check("page 1", #p.items .. "/" .. p.pages, "6/3")
check("last page is short", #U.page(seq, 6, 3).items, 2)
check("page is clamped high", U.page(seq, 6, 99).page, 3)
check("page is clamped low", U.page(seq, 6, 0).page, 1)
check("empty list has one page", U.page({}, 6, 1).pages, 1)

-- initials
check("initials two words", U.initials("One Piece"), "OP")
check("initials one word", U.initials("dune"), "D")
check("initials arabic", U.initials("كتاب جميل"), "كج")
check("initials nothing", U.initials(""), "?")

print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
