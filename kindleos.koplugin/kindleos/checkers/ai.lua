-- The computer's moves in checkers: alpha-beta search with a time limit, more depth when jumps are forced.
local Rules = require("kindleos.checkers.rules")

local AI = {}

AI.LEVELS = {
    easy = { depth = 2, seconds = 0.3, mistakes = 0.35 },
    medium = { depth = 5, seconds = 1.0, mistakes = 0 },
    hard = { depth = 9, seconds = 2.5, mistakes = 0 },
}

local MAN_VALUE, KING_VALUE = 100, 175
local WIN = 100000

--- How good the position is for the side to move (positive = good).
local function evaluate(pos)
    local score = 0
    local b = pos.b
    for i = 0, 63 do
        local p = b[i]
        if p ~= 0 then
            local side = p > 0 and 1 or -1
            local r, c = Rules.row_of(i), Rules.col_of(i)
            local v
            if math.abs(p) == Rules.KING then
                v = KING_VALUE
                if c >= 2 and c <= 5 and r >= 2 and r <= 5 then v = v + 6 end -- kings like the middle
            else
                local advance = side == 1 and (7 - r) or r
                v = MAN_VALUE + advance * 4
                if c >= 2 and c <= 5 then v = v + 3 end
                if (side == 1 and r == 7) or (side == -1 and r == 0) then v = v + 8 end -- keep the back row
            end
            score = score + side * v
        end
    end
    return pos.turn == 1 and score or -score
end
AI.evaluate = evaluate

--- Best move for the side to move. level: "easy" | "medium" | "hard". Returns the move, or nil when there is none.
function AI.best_move(pos, level, rng)
    local cfg = AI.LEVELS[level] or AI.LEVELS.medium
    local moves = pos:legal()
    if #moves == 0 then return nil end
    if #moves == 1 then return moves[1] end
    rng = rng or math.random
    if cfg.mistakes > 0 and rng() < cfg.mistakes then return moves[rng(#moves)] end

    local deadline = os.clock() + cfg.seconds
    local timed_out = false

    local function search(p, depth, alpha, beta, ply)
        local list = p:legal()
        if #list == 0 then return -WIN + ply end
        if p.quiet >= Rules.DRAW_AFTER then return 0 end
        if depth <= 0 and #list[1].captured == 0 then return evaluate(p) end -- (a pending jump is always played out)
        if os.clock() > deadline then timed_out = true return evaluate(p) end
        if ply > 40 then return evaluate(p) end
        local best = -math.huge
        for _, m in ipairs(list) do
            local v = -search(p:apply(m), depth - 1, -beta, -alpha, ply + 1)
            if timed_out then return best == -math.huge and v or best end
            if v > best then best = v end
            if best > alpha then alpha = best end
            if alpha >= beta then break end
        end
        return best
    end

    local best_move = moves[1]
    for depth = 1, cfg.depth do -- deeper and deeper until the time is up
        local alpha, current, current_score = -math.huge, nil, -math.huge
        for _, m in ipairs(moves) do
            local v = -search(pos:apply(m), depth - 1, -math.huge, -alpha, 1)
            if timed_out then break end
            if v > current_score then current, current_score = m, v end
            if v > alpha then alpha = v end
        end
        if timed_out then break end
        best_move = current or best_move
        -- keep the best move first for the next round
        for i, m in ipairs(moves) do if m == best_move then table.remove(moves, i); table.insert(moves, 1, m); break end end
        if current_score >= WIN - 100 then break end -- a forced win was found
    end
    return best_move
end

return AI
