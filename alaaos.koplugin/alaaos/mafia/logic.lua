-- Mafia (the party game), with no KOReader code. The Kindle deals secret roles and plays the narrator.
--   roles: mafia, doctor, detective, citizen
--   night: each mafia member picks a victim (the most picks wins, ties are broken at random), the doctor saves one player,
--          the detective learns whether one player is mafia
--   day:   everybody talks, the group votes one player out (or nobody)
--   the citizens win when no mafia is left; the mafia wins when it is as many as everybody else
local Logic = {}

Logic.MIN_PLAYERS, Logic.MAX_PLAYERS = 5, 12
Logic.MAFIA, Logic.DOCTOR, Logic.DETECTIVE, Logic.CITIZEN = "mafia", "doctor", "detective", "citizen"

--- How many mafia for n players: 5-6 -> 1, 7-9 -> 2, 10-12 -> 3.
function Logic.mafia_count(n)
    if n <= 6 then return 1 elseif n <= 9 then return 2 else return 3 end
end

local function shuffle(list, rng)
    for i = #list, 2, -1 do
        local j = rng(i)
        list[i], list[j] = list[j], list[i]
    end
    return list
end

--- A new game: { n =, roles = {1..n}, alive = {1..n}, day = 1 }.
function Logic.new(n, rng)
    assert(n >= Logic.MIN_PLAYERS and n <= Logic.MAX_PLAYERS, "players")
    rng = rng or math.random
    local roles = {}
    for _ = 1, Logic.mafia_count(n) do roles[#roles + 1] = Logic.MAFIA end
    roles[#roles + 1] = Logic.DOCTOR
    roles[#roles + 1] = Logic.DETECTIVE
    while #roles < n do roles[#roles + 1] = Logic.CITIZEN end
    shuffle(roles, rng)
    local alive = {}
    for p = 1, n do alive[p] = true end
    return { n = n, roles = roles, alive = alive, day = 1, rng = rng }
end

function Logic.alive_players(g)
    local out = {}
    for p = 1, g.n do if g.alive[p] then out[#out + 1] = p end end
    return out
end

function Logic.players_with(g, role, only_alive)
    local out = {}
    for p = 1, g.n do
        if g.roles[p] == role and (not only_alive or g.alive[p]) then out[#out + 1] = p end
    end
    return out
end

--- Who a player may pick at night: mafia: living players who are not mafia; doctor: any living player (also themself);
--- detective and citizen: any living player but themself.
function Logic.targets(g, p)
    local out = {}
    local role = g.roles[p]
    for q = 1, g.n do
        if g.alive[q] then
            local ok
            if role == Logic.MAFIA then ok = g.roles[q] ~= Logic.MAFIA
            elseif role == Logic.DOCTOR then ok = true
            else ok = q ~= p end
            if ok then out[#out + 1] = q end
        end
    end
    return out
end

--- The detective's answer: is player q mafia?
function Logic.is_mafia(g, q) return g.roles[q] == Logic.MAFIA end

--- Resolve a night. picks = list of the mafia's picks, saved = the doctor's pick (or nil).
--- Returns { victim = player or nil, saved = true when the doctor saved the victim }. The victim is killed unless saved.
function Logic.resolve_night(g, picks, saved)
    local counts, best = {}, 0
    for _, q in ipairs(picks) do
        if g.alive[q] and g.roles[q] ~= Logic.MAFIA then
            counts[q] = (counts[q] or 0) + 1
            if counts[q] > best then best = counts[q] end
        end
    end
    local tied = {}
    for p = 1, g.n do if counts[p] == best and best > 0 then tied[#tied + 1] = p end end
    if #tied == 0 then return { victim = nil, saved = false } end
    local victim = #tied == 1 and tied[1] or tied[g.rng(#tied)]
    if saved == victim then return { victim = nil, saved = true, target = victim } end
    g.alive[victim] = false
    return { victim = victim, saved = false, target = victim }
end

--- The group votes a player out. Returns that player's role.
function Logic.vote_out(g, p)
    assert(g.alive[p], "not alive")
    g.alive[p] = false
    return g.roles[p]
end

--- nil while the game goes on, "citizens" or "mafia".
function Logic.winner(g)
    local mafia, others = 0, 0
    for p = 1, g.n do
        if g.alive[p] then
            if g.roles[p] == Logic.MAFIA then mafia = mafia + 1 else others = others + 1 end
        end
    end
    if mafia == 0 then return "citizens" end
    if mafia >= others then return "mafia" end
    return nil
end

return Logic
