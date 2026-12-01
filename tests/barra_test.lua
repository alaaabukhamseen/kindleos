package.path = "alaaos.koplugin/?.lua;" .. package.path
local L = require("alaaos.barra.logic")
local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then failures = failures + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
-- the words
check("eight categories", #L.CATEGORIES >= 8, true)
for _, c in ipairs(L.CATEGORIES) do
    check(c.name .. ": at least 10 words", #c.words >= 10, true)
    local seen = {}
    for _, w in ipairs(c.words) do check(c.name .. ": no duplicate " .. w, seen[w], nil); seen[w] = true end
end
-- dealing
local round = L.deal(5, 2, function(n) return n end) -- the rng always picks the last one
check("the chosen category is used", round.category, L.CATEGORIES[2].name)
check("the outsider is the last player with this rng", round.outsider, 5)
check("the word is from the category", round.word, L.CATEGORIES[2].words[#L.CATEGORIES[2].words])
local counts = {}
for i = 1, 600 do local r = L.deal(4, nil); counts[r.outsider] = (counts[r.outsider] or 0) + 1 end
for p = 1, 4 do check("player " .. p .. " is sometimes the outsider", (counts[p] or 0) > 80, true) end
check("too few players refused", pcall(L.deal, 2), false)
check("too many players refused", pcall(L.deal, 11), false)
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
-- outcome and points
local caught_votes, free_votes = { 3, 3, 1, 3 }, { 2, 1, 2, 2 }
local o1 = L.resolve(caught_votes, r, false)
check("caught and did not guess: the others win", o1.outsider_wins, false)
check("caught but guessed the word: the outsider wins", L.resolve(caught_votes, r, true).outsider_wins, true)
check("not caught: the outsider wins", L.resolve(free_votes, r, false).outsider_wins, true)
check("points when the others win", table.concat(L.points(r, o1), ","), "1,1,0,1")
check("points when the outsider wins", table.concat(L.points(r, L.resolve(free_votes, r, false)), ","), "0,0,2,0")
print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
