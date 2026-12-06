-- Computer opponent: iterative-deepening negamax with alpha-beta, quiescence search, and a
-- piece-square evaluation. Needs no engine binary. Searches are limited by time, so a slow
-- device simply searches less deep instead of taking longer.
local Rules = require("kindleos.chess.rules")

local abs, floor = math.abs, math.floor
local AI = {}

local MATE = 100000
local INF = 1000000
local VALUE = { [1] = 100, [2] = 320, [3] = 330, [4] = 500, [5] = 900, [6] = 0 }

-- Piece-square tables (Michniewski's "Simplified Evaluation Function"), written from white's side,
-- first row = rank 8.
local PST = {
    [1] = { 0, 0, 0, 0, 0, 0, 0, 0, 50, 50, 50, 50, 50, 50, 50, 50, 10, 10, 20, 30, 30, 20, 10, 10, 5, 5, 10, 25, 25, 10, 5, 5,
        0, 0, 0, 20, 20, 0, 0, 0, 5, -5, -10, 0, 0, -10, -5, 5, 5, 10, 10, -20, -20, 10, 10, 5, 0, 0, 0, 0, 0, 0, 0, 0 },
    [2] = { -50, -40, -30, -30, -30, -30, -40, -50, -40, -20, 0, 0, 0, 0, -20, -40, -30, 0, 10, 15, 15, 10, 0, -30,
        -30, 5, 15, 20, 20, 15, 5, -30, -30, 0, 15, 20, 20, 15, 0, -30, -30, 5, 10, 15, 15, 10, 5, -30,
        -40, -20, 0, 5, 5, 0, -20, -40, -50, -40, -30, -30, -30, -30, -40, -50 },
    [3] = { -20, -10, -10, -10, -10, -10, -10, -20, -10, 0, 0, 0, 0, 0, 0, -10, -10, 0, 5, 10, 10, 5, 0, -10,
        -10, 5, 5, 10, 10, 5, 5, -10, -10, 0, 10, 10, 10, 10, 0, -10, -10, 10, 10, 10, 10, 10, 10, -10,
        -10, 5, 0, 0, 0, 0, 5, -10, -20, -10, -10, -10, -10, -10, -10, -20 },
    [4] = { 0, 0, 0, 0, 0, 0, 0, 0, 5, 10, 10, 10, 10, 10, 10, 5, -5, 0, 0, 0, 0, 0, 0, -5, -5, 0, 0, 0, 0, 0, 0, -5,
        -5, 0, 0, 0, 0, 0, 0, -5, -5, 0, 0, 0, 0, 0, 0, -5, -5, 0, 0, 0, 0, 0, 0, -5, 0, 0, 0, 5, 5, 0, 0, 0 },
    [5] = { -20, -10, -10, -5, -5, -10, -10, -20, -10, 0, 0, 0, 0, 0, 0, -10, -10, 0, 5, 5, 5, 5, 0, -10,
        -5, 0, 5, 5, 5, 5, 0, -5, 0, 0, 5, 5, 5, 5, 0, -5, -10, 5, 5, 5, 5, 5, 0, -10,
        -10, 0, 5, 0, 0, 0, 0, -10, -20, -10, -10, -5, -5, -10, -10, -20 },
    [6] = { -30, -40, -40, -50, -50, -40, -40, -30, -30, -40, -40, -50, -50, -40, -40, -30, -30, -40, -40, -50, -50, -40, -40, -30,
        -30, -40, -40, -50, -50, -40, -40, -30, -20, -30, -30, -40, -40, -30, -30, -20, -10, -20, -20, -20, -20, -20, -20, -10,
        20, 20, 0, 0, 0, 0, 20, 20, 20, 30, 10, 0, 0, 10, 30, 20 },
}
local KING_END = { -50, -40, -30, -20, -20, -30, -40, -50, -30, -20, -10, 0, 0, -10, -20, -30, -30, -10, 20, 30, 30, 20, -10, -30,
    -30, -10, 30, 40, 40, 30, -10, -30, -30, -10, 30, 40, 40, 30, -10, -30, -30, -10, 20, 30, 30, 20, -10, -30,
    -30, -30, 0, 0, 0, 0, -30, -30, -50, -30, -30, -30, -30, -30, -30, -50 }

-- Index into a PST for square s: white reads rank 8 first, black reads the mirrored table.
local function pst_index(s, colour)
    local rank, file = floor((s - 1) / 8), (s - 1) % 8
    if colour == 1 then return (7 - rank) * 8 + file + 1 end
    return rank * 8 + file + 1
end

-- Distance of a square from the board centre (0 in the middle, 6 in a corner) and between squares.
local function centre_distance(s)
    local f, r = (s - 1) % 8, floor((s - 1) / 8)
    return math.max(3 - f, f - 4) + math.max(3 - r, r - 4)
end
local function king_distance(a, b)
    return abs((a - 1) % 8 - (b - 1) % 8) + abs(floor((a - 1) / 8) - floor((b - 1) / 8))
end

--- Static score from the side to move's point of view (centipawns).
local function evaluate(pos)
    local b = pos.b
    local score, material = 0, 0
    local pieces = { [1] = 0, [-1] = 0 } -- non-pawn, non-king material per side
    local others = { [1] = 0, [-1] = 0 } -- every piece except the king, per side
    for s = 1, 64 do
        local p = b[s]
        if p ~= 0 then
            local t = abs(p)
            if t ~= 6 then others[p > 0 and 1 or -1] = others[p > 0 and 1 or -1] + 1 end
            if t ~= 1 and t ~= 6 then
                material = material + VALUE[t]
                pieces[p > 0 and 1 or -1] = pieces[p > 0 and 1 or -1] + VALUE[t]
            end
        end
    end
    local endgame = material <= 2600

    -- Lone king against real material: do not reward the lone king for staying central; instead
    -- drive it to the edge and bring our king close (otherwise a shallow search just shuffles).
    local winner = 0
    if others[-1] == 0 and pieces[1] >= 500 then winner = 1 end
    if others[1] == 0 and pieces[-1] >= 500 then winner = -1 end

    for s = 1, 64 do
        local p = b[s]
        if p ~= 0 then
            local t, colour = abs(p), p > 0 and 1 or -1
            local pst = 0
            if not (t == 6 and winner ~= 0 and colour == -winner) then
                pst = ((t == 6 and endgame) and KING_END or PST[t])[pst_index(s, colour)]
            end
            score = score + colour * (VALUE[t] + pst)
        end
    end
    if winner ~= 0 then
        local loser_king, winner_king = pos.ksq[-winner], pos.ksq[winner]
        score = score + winner * floor(10 * centre_distance(loser_king) + 4 * (14 - king_distance(winner_king, loser_king)))
    end
    return score * pos.turn
end
AI.evaluate = evaluate

local function order(moves, first)
    for _, m in ipairs(moves) do
        local sc = 0
        if m.cap ~= 0 then sc = 10 * VALUE[abs(m.cap)] - VALUE[abs(m.piece)] + 10000 end
        if m.promo then sc = sc + VALUE[m.promo] + 9000 end
        if first and m.from == first.from and m.to == first.to and m.promo == first.promo then sc = sc + 100000 end
        m.order = sc
    end
    table.sort(moves, function(a, c) return a.order > c.order end)
end

local function tick(ctx)
    ctx.nodes = ctx.nodes + 1
    if ctx.nodes % 256 == 0 and os.clock() > ctx.deadline then ctx.stop = true end
    return ctx.stop
end

local function quiesce(pos, alpha, beta, ply, ctx)
    if tick(ctx) then return 0 end
    local stand = evaluate(pos)
    if stand >= beta then return stand end
    if stand > alpha then alpha = stand end
    if ply >= 12 then return stand end
    local moves = pos:legal(true)
    order(moves)
    for _, m in ipairs(moves) do
        pos:make(m)
        local score = -quiesce(pos, -beta, -alpha, ply + 1, ctx)
        pos:unmake()
        if ctx.stop then return 0 end
        if score >= beta then return score end
        if score > alpha then alpha = score end
    end
    return alpha
end

local function search(pos, depth, alpha, beta, ply, ctx)
    if tick(ctx) then return 0 end
    local in_check = pos:in_check()
    if in_check then depth = depth + 1 end -- search checks deeper
    if depth <= 0 then return quiesce(pos, alpha, beta, ply, ctx) end
    local moves = pos:legal()
    if #moves == 0 then
        return in_check and (-MATE + ply) or 0
    end
    if pos.half >= 100 then return 0 end
    order(moves)
    for _, m in ipairs(moves) do
        pos:make(m)
        local score = -search(pos, depth - 1, -beta, -alpha, ply + 1, ctx)
        pos:unmake()
        if ctx.stop then return 0 end
        if score >= beta then return score end
        if score > alpha then alpha = score end
    end
    return alpha
end

-- level -> limits. noise = random centipawns added to each root move so games are not identical
-- (and the weaker levels make human-like mistakes).
AI.LEVELS = {
    easy = { name = "Easy", max_depth = 2, time = 1.0, noise = 120 },
    medium = { name = "Medium", max_depth = 4, time = 3.0, noise = 20 },
    hard = { name = "Hard", max_depth = 8, time = 8.0, noise = 0 },
}
AI.LEVEL_ORDER = { "easy", "medium", "hard" }

--- Choose a move for the side to move.
--- opts.keys: table position-key -> count already played (to avoid walking into repetitions)
--- opts.time / opts.max_depth override the level's limits.
--- Returns move, info{score, depth, nodes}. Returns nil when there are no legal moves.
function AI.choose(pos, level, opts)
    opts = opts or {}
    local cfg = AI.LEVELS[level] or AI.LEVELS.medium
    pos = pos:clone()
    local root = pos:legal()
    if #root == 0 then return nil end
    if #root == 1 then return root[1], { score = 0, depth = 0, nodes = 0 } end

    local ctx = { nodes = 0, stop = false, deadline = math.huge }
    local max_depth = opts.max_depth or cfg.max_depth
    local limit = opts.time or cfg.time
    local noise = cfg.noise
    -- Few pieces left: positions are cheap to search, and a shallow search cannot finish a won
    -- ending (it shuffles into a draw). Search deeper and play without random mistakes.
    local pieces_left = 0
    for s = 1, 64 do
        local p = pos.b[s]
        if p ~= 0 and abs(p) ~= 6 then pieces_left = pieces_left + 1 end
    end
    if pieces_left <= 4 then
        noise = 0
        if not opts.max_depth then max_depth = math.max(max_depth, 5) end
        if not opts.time then limit = math.max(limit, 4.0) end
    end
    local best_move, best_score, done_depth = root[1], -INF, 0
    local turn = pos.turn
    local keys = opts.keys

    order(root)
    local start = os.clock()
    for depth = 1, max_depth do
        ctx.deadline = depth == 1 and math.huge or (start + limit)
        local scored, alpha = {}, -INF
        local finished = true
        for _, m in ipairs(root) do
            pos:make(m)
            local score
            -- full window with noise so every move gets a real score; otherwise normal alpha-beta
            if noise > 0 then
                score = -search(pos, depth - 1, -INF, INF, 1, ctx)
            else
                score = -search(pos, depth - 1, -INF, -alpha, 1, ctx)
            end
            local repeated = keys and keys[pos:key()] and keys[pos:key()] >= 2
            pos:unmake()
            if ctx.stop then finished = false; break end
            if repeated and score > -50 then score = math.min(score, 0) end -- do not drift into a draw when ahead
            -- With a narrowed window a move that does not beat the best so far only reports an upper
            -- bound, not its real score; it must never rank equal to (or above) the real best move.
            if noise == 0 and score <= alpha then score = alpha - 1 end
            local noisy = score + (noise > 0 and math.random(-noise, noise) or 0)
            scored[#scored + 1] = { m = m, score = score, noisy = noisy }
            if score > alpha then alpha = score end
        end
        if not finished then break end
        table.sort(scored, function(a, c) return a.noisy > c.noisy end)
        best_move, best_score, done_depth = scored[1].m, scored[1].score, depth
        -- next iteration: best-so-far first, then by this iteration's order
        for i, e in ipairs(scored) do root[i] = e.m end
        if best_score > MATE - 100 then break end -- found a forced mate
    end
    return best_move, { score = best_score, depth = done_depth, nodes = ctx.nodes, seconds = os.clock() - start }
end

return AI
