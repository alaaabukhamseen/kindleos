package.path = "kindleos.koplugin/?.lua;" .. package.path
local Rules = require("kindleos.chess.rules")
local Game = require("kindleos.chess.game")
local AI = require("kindleos.chess.ai")

local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then
        failures = failures + 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end
math.randomseed(12345)

local function best(fen, level, opts)
    local g = assert(Game.new(fen))
    local m, info = AI.choose(g.pos, level, opts)
    return m and Rules.uci(m), info, g
end

-- Mate in one, at every level
for _, level in ipairs(AI.LEVEL_ORDER) do
    check("back-rank mate (" .. level .. ")", (best("6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1", level)), "a1a8")
    check("scholar's mate (" .. level .. ")",
        (best("r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4", level)), "h5f7")
end

-- Win a free queen (medium and hard; easy is allowed to be human-like)
check("free queen (medium)", (best("4k3/8/8/3q4/8/8/8/3QK3 w - - 0 1", "medium")), "d1d5")
check("free queen (hard)", (best("4k3/8/8/3q4/8/8/8/3QK3 w - - 0 1", "hard", { time = 2 })), "d1d5")

-- Black can also find mate in one (colour handling)
check("black mate in one", (best("r5k1/5ppp/8/8/8/8/5PPP/6K1 b - - 0 1", "medium")), "a8a1")

-- Wikipedia mate in two: 1.Ra6 bxa6 2.b7#
local _, info = best("kbK5/pp6/1P6/8/8/8/8/R7 w - - 0 1", "hard", { time = 20 })
check("mate in two found (score)", info.score > 99900, true)

-- Do not hang the queen to a pawn: capturing b5 loses the queen to ...a6 ... here Qxb5?? is met by axb5?
-- Simpler: with a free pawn guarded by a pawn, a sound level must not take with the queen.
local mv = best("4k3/p7/1p6/8/8/8/1Q6/4K3 w - - 0 1", "hard", { time = 2 }) -- Qxb6?? axb6 loses the queen
check("does not trade queen for a pawn", mv ~= "b2b6", true)

-- Only legal move is returned instantly
mv = best("7k/8/8/8/8/8/6q1/7K w - - 0 1", "hard")
check("single legal move", mv, "h1g2")

-- No legal moves -> nil
check("no move when mated", (best("7k/6Q1/6K1/8/8/8/8/8 b - - 0 1", "hard")), nil)

-- Evaluation is symmetric: mirrored position has the same score from the mover's view
local a = assert(Rules.from_fen("r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 2 3"))
local b = assert(Rules.from_fen("rnbqkb1r/pppp1ppp/5n2/4p3/4P3/2N5/PPPP1PPP/R1BQKBNR b KQkq - 2 3"))
check("evaluation symmetric", AI.evaluate(a), AI.evaluate(b))

-- Self-play: every move the AI returns must be legal, and games must reach a verdict or the move cap
local function selfplay(white, black, cap, time)
    local g = Game.new()
    for ply = 1, cap do
        if g:is_over() then break end
        local level = g:turn() == 1 and white or black
        local m = AI.choose(g.pos, level, { time = time, keys = g:key_counts() })
        if not m then return g, "no move" end
        local legal = g:parse_uci(Rules.uci(m))
        if not legal then return g, "illegal move " .. Rules.uci(m) end
        g:play(legal)
    end
    return g, "ok"
end
for _, pair in ipairs({ { "easy", "easy" }, { "medium", "easy" }, { "easy", "medium" } }) do
    local g, res = selfplay(pair[1], pair[2], 80, 0.15)
    check(string.format("selfplay %s vs %s legal", pair[1], pair[2]), res, "ok")
end

-- K+Q vs K: the AI must mate (never stalemate) against a random defender
local function kq_vs_random(limit, seed)
    math.randomseed(seed)
    local g = Game.new("8/8/8/5k2/8/8/8/Q3K3 w - - 0 1")
    for ply = 1, limit do
        if g:is_over() then break end
        if g:turn() == 1 then
            local m = AI.choose(g.pos, "medium", { max_depth = 3, time = 60, keys = g:key_counts() })
            g:play(g:parse_uci(Rules.uci(m)))
        else
            local moves = g:legal()
            g:play(moves[math.random(#moves)])
        end
    end
    local st, detail = g:status()
    return st, detail, g.pos:to_fen()
end
local mates, other = 0, {}
for i = 1, 6 do
    local st, detail, fen = kq_vs_random(120, 2000 + i)
    if st == "checkmate" then mates = mates + 1 else other[#other + 1] = string.format("seed %d: %s %s %s", 2000 + i, st, tostring(detail), fen) end
end
check("K+Q vs K mates every time: " .. table.concat(other, "; "), mates, 6)

-- Speed report
local g = Game.new()
local m, inf = AI.choose(g.pos, "hard", { time = 2, max_depth = 5 })
print(string.format("speed: depth %d, %d nodes in %.2fs (%.0f nodes/s)", inf.depth, inf.nodes, inf.seconds, inf.nodes / math.max(inf.seconds, 1e-6)))

print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
