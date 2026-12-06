package.path = "kindleos.koplugin/?.lua;" .. package.path
local L = require("kindleos.barra.logic")
local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then failures = failures + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
-- the words, in both languages
for _, lang in ipairs({ "ar", "en" }) do
    check(lang .. ": at least 8 categories", #L.CATEGORIES[lang] >= 8, true)
    for _, c in ipairs(L.CATEGORIES[lang]) do
        check(lang .. " " .. c.name .. ": at least 10 words", #c.words >= 10, true)
        local seen = {}
        for _, w in ipairs(c.words) do check(c.name .. ": no duplicate " .. w, seen[w], nil); seen[w] = true end
    end
end
check("both languages have the same number of categories", #L.CATEGORIES.ar, #L.CATEGORIES.en)
-- dealing
local round = L.deal(5, 2, function(n) return n end, "ar") -- the rng always picks the last one
check("the chosen category is used", round.category, L.CATEGORIES.ar[2].name)
check("the outsider is the last player with this rng", round.outsider, 5)
check("the word is from the category", round.word, L.CATEGORIES.ar[2].words[#L.CATEGORIES.ar[2].words])
check("english rounds use english words", L.deal(4, 1, function(n) return 1 end, "en").word, "pizza")
check("the language defaults to arabic", L.deal(4, 1, function(n) return 1 end).category, "أكلات")
local counts = {}
for i = 1, 600 do local r = L.deal(4, nil); counts[r.outsider] = (counts[r.outsider] or 0) + 1 end
for p = 1, 4 do check("player " .. p .. " is sometimes the outsider", (counts[p] or 0) > 80, true) end
check("too few players refused", pcall(L.deal, 2), false)
check("too many players refused", pcall(L.deal, 11), false)
-- the choices for the outsider
for _ = 1, 50 do
    local r = L.deal(5, nil, nil, "en")
    local opts = L.options(r, 8)
    local has, seen, dup = false, {}, false
    for _, w in ipairs(opts) do if w == r.word then has = true end; if seen[w] then dup = true end; seen[w] = true end
    check("8 choices", #opts, 8)
    check("the real word is among the choices", has, true)
    check("no word twice", dup, false)
end
local r2 = L.deal(5, 1, function(n) return 1 end, "en")
local positions = {}
for _ = 1, 200 do for i, w in ipairs(L.options(r2, 8)) do if w == r2.word then positions[i] = true end end end
local spread = 0 for _ in pairs(positions) do spread = spread + 1 end
check("the real word is not always in the same place", spread >= 5, true)
check("asking for more choices than words gives all of them", #L.options(r2, 99), #r2.words)
-- cards
local c1, c2 = L.card(round, 5), L.card(round, 1)
check("the outsider sees no word", c1.word, nil)
check("the outsider knows he is outside", c1.outside, true)
check("the outsider sees the category", c1.category, round.category)
check("the others see the word", c2.word, round.word)
check("and are not outside", c2.outside, nil)
-- votes
local r = { n = 4, outsider = 3, word = "x", category = "y" }
local counts2, top = L.tally({ 3, 3, 1, 3 }, 4)
check("tally counts", table.concat(counts2, ","), "1,0,3,0")
check("a single top suspect", #top == 1 and top[1], 3)
check("the outsider is caught", L.caught({ 3, 3, 1, 3 }, r), true)
check("a tie does not catch him", L.caught({ 3, 3, 2, 2 }, r), false)
check("a wrong suspect does not catch him", L.caught({ 2, 1, 2, 2 }, r), false)
check("self votes are ignored", select(1, L.tally({ 1, 2, 3, 4 }, 4))[1], 0)
check("missing votes are fine", #select(2, L.tally({}, 4)), 0)
check("no votes: nobody caught", L.caught({}, r), false)
-- outcome and points: the outsider always picks the word
local caught_votes, free_votes = { 3, 3, 1, 3 }, { 2, 1, 2, 2 }
local c_right, c_wrong = L.resolve(caught_votes, r, true), L.resolve(caught_votes, r, false)
local f_right, f_wrong = L.resolve(free_votes, r, true), L.resolve(free_votes, r, false)
check("caught and right: the outsider wins", c_right.outsider_wins, true)
check("caught and wrong: the others win", c_wrong.outsider_wins, false)
check("not caught but right: the outsider wins", f_right.outsider_wins, true)
check("not caught and wrong: the outsider does not win", f_wrong.outsider_wins, false)
check("caught is remembered", c_wrong.caught and not f_wrong.caught, true)
check("points: caught, right word", table.concat(L.points(r, c_right), ","), "0,0,2,0")
check("points: caught, wrong word", table.concat(L.points(r, c_wrong), ","), "1,1,0,1")
check("points: not caught, right word", table.concat(L.points(r, f_right), ","), "0,0,2,0")
check("points: not caught, wrong word", table.concat(L.points(r, f_wrong), ","), "0,0,1,0")
check("a missing answer counts as wrong", L.resolve(caught_votes, r, nil).guessed, false)
print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
