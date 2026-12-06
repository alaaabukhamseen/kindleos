package.path = "kindleos.koplugin/?.lua;" .. package.path
local L = require("kindleos.mafia.logic")
local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then failures = failures + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
local function count(g, role) return #L.players_with(g, role) end

-- roles for every game size
for n = L.MIN_PLAYERS, L.MAX_PLAYERS do
    local g = L.new(n)
    check(n .. " players: mafia count", count(g, L.MAFIA), L.mafia_count(n))
    check(n .. " players: one doctor", count(g, L.DOCTOR), 1)
    check(n .. " players: one detective", count(g, L.DETECTIVE), 1)
    check(n .. " players: the rest are citizens", count(g, L.CITIZEN), n - L.mafia_count(n) - 2)
    check(n .. " players: everyone has a role", #g.roles, n)
    check(n .. " players: nobody has won yet", L.winner(g), nil)
end
check("mafia: 5 and 6 -> 1, 7 to 9 -> 2, 10 to 12 -> 3", L.mafia_count(5) .. L.mafia_count(6) .. L.mafia_count(7) .. L.mafia_count(9) .. L.mafia_count(10) .. L.mafia_count(12), "112233")
check("too few players refused", pcall(L.new, 4), false)
check("too many players refused", pcall(L.new, 13), false)
-- the shuffle is fair enough: every player is sometimes the mafia
local was_mafia = {}
for _ = 1, 800 do local g = L.new(6); for _, p in ipairs(L.players_with(g, L.MAFIA)) do was_mafia[p] = (was_mafia[p] or 0) + 1 end end
for p = 1, 6 do check("player " .. p .. " is sometimes mafia", (was_mafia[p] or 0) > 60, true) end

-- a fixed game to test the rules: players 1..7: mafia 1, 2; doctor 3; detective 4; citizens 5, 6, 7
local function fixed()
    local g = L.new(7, function(n) return n end)
    g.roles = { L.MAFIA, L.MAFIA, L.DOCTOR, L.DETECTIVE, L.CITIZEN, L.CITIZEN, L.CITIZEN }
    return g
end
local g = fixed()
check("mafia cannot pick their own", table.concat(L.targets(g, 1), ","), "3,4,5,6,7")
check("the doctor can save anyone including themself", table.concat(L.targets(g, 3), ","), "1,2,3,4,5,6,7")
check("a citizen picks anyone but themself", table.concat(L.targets(g, 5), ","), "1,2,3,4,6,7")
check("the detective picks anyone but themself", table.concat(L.targets(g, 4), ","), "1,2,3,5,6,7")
check("detective finds mafia", L.is_mafia(g, 1), true)
check("detective finds a citizen", L.is_mafia(g, 5), false)

-- the night
local night = L.resolve_night(g, { 5, 5 }, nil)
check("the mafia's pick dies", night.victim, 5)
check("and is no longer alive", g.alive[5], false)
local g2 = fixed()
local saved = L.resolve_night(g2, { 5, 5 }, 5)
check("the doctor saves the victim", saved.saved, true)
check("nobody dies", saved.victim, nil)
check("the saved player is alive", g2.alive[5], true)
local g3 = fixed()
local wrong_save = L.resolve_night(g3, { 5 }, 6)
check("saving someone else does not help", wrong_save.victim, 5)
local g4 = fixed()
check("most picks wins", L.resolve_night(g4, { 6, 7, 7 }, nil).victim, 7)
local g5 = fixed()
local tie = L.resolve_night(g5, { 6, 7 }, nil)
check("a tie still kills one of the two", tie.victim == 6 or tie.victim == 7, true)
local g6 = fixed()
check("no picks: nobody dies", L.resolve_night(g6, {}, nil).victim, nil)
local g7 = fixed()
check("the mafia cannot kill one of their own", L.resolve_night(g7, { 2 }, nil).victim, nil)
local g8 = fixed(); g8.alive[6] = false
check("a dead player cannot be picked", L.resolve_night(g8, { 6 }, nil).victim, nil)

-- the day and the winner
local d = fixed()
check("voting out a citizen reveals the role", L.vote_out(d, 6), L.CITIZEN)
check("the game goes on", L.winner(d), nil)
check("voting out a mafia reveals it", L.vote_out(d, 1), L.MAFIA)
check("one mafia is left, the game goes on", L.winner(d), nil)
check("a dead player cannot be voted out", pcall(L.vote_out, d, 1), false)
L.vote_out(d, 2)
check("the citizens win when no mafia is left", L.winner(d), "citizens")
local m = fixed()
m.alive[3], m.alive[4], m.alive[5] = false, false, false -- mafia 1, 2 and citizens 6, 7 alive: 2 vs 2
check("the mafia wins when it equals the others", L.winner(m), "mafia")
local close = fixed()
close.alive[3], close.alive[4] = false, false -- mafia 2 vs 3 others
check("2 mafia against 3 others: still playing", L.winner(close), nil)
check("alive list", table.concat(L.alive_players(close), ","), "1,2,5,6,7")
-- a whole game by the rules ends
local full = L.new(8)
local guard = 0
while not L.winner(full) and guard < 30 do
    local alive = L.alive_players(full)
    local victim
    for _, p in ipairs(alive) do if full.roles[p] ~= L.MAFIA then victim = p break end end
    L.resolve_night(full, { victim }, nil)
    if L.winner(full) then break end
    L.vote_out(full, L.alive_players(full)[1])
    guard = guard + 1
end
check("a game always ends", L.winner(full) ~= nil, true)
print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
