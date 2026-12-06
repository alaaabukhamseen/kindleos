package.path = "kindleos.koplugin/?.lua;" .. package.path
local Rules = require("kindleos.chess.rules")
local Game = require("kindleos.chess.game")

local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then
        failures = failures + 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

local function play_all(g, ucis)
    local sans = {}
    for _, u in ipairs(ucis) do
        local m = g:parse_uci(u)
        if not m then error("illegal test move " .. u .. " in " .. g.pos:to_fen()) end
        sans[#sans + 1] = g:play(m)
    end
    return sans
end

-- Notation: opening, castling, captures, check
local g = Game.new()
local sans = play_all(g, { "e2e4", "e7e5", "g1f3", "b8c6", "f1c4", "g8f6", "e1g1", "f6e4", "f1e1", "d7d5", "c4d5", "d8d5", "b1c3", "d5a5" })
check("san line", table.concat(sans, " "), "e4 e5 Nf3 Nc6 Bc4 Nf6 O-O Nxe4 Re1 d5 Bxd5 Qxd5 Nc3 Qa5")

-- Fool's mate -> checkmate, '#' suffix, black wins
g = Game.new()
sans = play_all(g, { "f2f3", "e7e5", "g2g4", "d8h4" })
check("fool's mate san", sans[4], "Qh4#")
local st, winner = g:status()
check("fool's mate status", st, "checkmate"); check("fool's mate winner is black", winner, -1)
check("game over", g:is_over(), true)

-- Scholar's mate, white wins
g = Game.new()
sans = play_all(g, { "e2e4", "e7e5", "d1h5", "b8c6", "f1c4", "g8f6", "h5f7" })
check("scholar's mate san", sans[7], "Qxf7#")
st, winner = g:status(); check("scholar status", st, "checkmate"); check("scholar winner white", winner, 1)

-- Check (not mate)
g = Game.new(); play_all(g, { "e2e4", "f7f6", "d1h5" })
check("check status", (g:status()), "check")

-- Disambiguation by file, by rank, by both
g = Game.new("4k3/8/8/8/8/8/8/1N2KN2 w - - 0 1")
check("knights by file", g:san(g:parse_uci("b1d2")), "Nbd2")
check("knights by file 2", g:san(g:parse_uci("f1d2")), "Nfd2")
g = Game.new("6k1/8/8/8/8/8/K7/R6R w - - 0 1")
check("rook disambig", g:san(g:parse_uci("a1d1")), "Rad1")
check("rook disambig 2", g:san(g:parse_uci("h1d1")), "Rhd1")
g = Game.new("4k3/R7/8/8/8/8/R7/4K3 w - - 0 1")
check("disambig by rank", g:san(g:parse_uci("a7a4")), "R7a4")
check("disambig by rank 2", g:san(g:parse_uci("a2a4")), "R2a4")
g = Game.new("6k1/8/8/8/Q6Q/8/8/Q3K3 w - - 0 1")
check("disambig by square", g:san(g:parse_uci("a4d4")), "Qa4d4")
check("disambig by file when unique", g:san(g:parse_uci("h4d4")), "Qhd4")
check("disambig by rank when file shared", g:san(g:parse_uci("a1d4")), "Q1d4")
g = Game.new("6k1/8/8/8/8/8/8/R2KR3 w - - 0 1")
check("no disambig when blocked by own king", g:san(g:parse_uci("a1c1")), "Rc1")

-- Promotion, with and without capture
g = Game.new("r3k3/1P6/8/8/8/8/8/4K3 w - - 0 1")
check("is_promotion", g:is_promotion(Rules.parse_square("b7"), Rules.parse_square("b8")), true)
check("promotion needs a piece", g:find(Rules.parse_square("b7"), Rules.parse_square("b8"), nil), nil)
check("promotion capture san", g:san(g:parse_uci("b7a8q")), "bxa8=Q+")
check("underpromotion san", g:san(g:parse_uci("b7b8n")), "b8=N")
check("bad promotion char", g:parse_uci("b7b8k"), nil)

-- En passant is legal exactly one move
g = Game.new(); play_all(g, { "e2e4", "a7a6", "e4e5", "d7d5" })
check("ep available", g:parse_uci("e5d6") ~= nil, true)
check("ep san", g:san(g:parse_uci("e5d6")), "exd6")
play_all(g, { "h2h3", "h7h6" })
check("ep gone later", g:parse_uci("e5d6"), nil)

-- Stalemate
g = Game.new("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")
check("stalemate", (g:status()), "stalemate")

-- Insufficient material
for _, fen in ipairs({ "8/8/8/4k3/8/8/8/4K3 w - - 0 1", "8/8/8/4k3/8/8/8/3NK3 w - - 0 1", "8/8/8/4k3/8/8/8/3BK3 w - - 0 1",
    "8/8/8/4kb2/8/8/8/3BK3 w - - 0 1" }) do
    local gg = Game.new(fen)
    local s, d = gg:status()
    check("insufficient: " .. fen, s .. ":" .. tostring(d), "draw:material")
end
for _, fen in ipairs({ "8/8/8/4k3/8/8/8/3QK3 w - - 0 1", "8/8/8/4k3/8/8/4P3/4K3 w - - 0 1", "8/8/8/4k3/8/8/8/2NNK3 w - - 0 1",
    "8/8/8/4kb2/8/8/8/2B1K3 w - - 0 1" }) do
    local s = Game.new(fen):status()
    check("sufficient: " .. fen, s == "draw", false)
end

-- Threefold repetition
g = Game.new()
play_all(g, { "g1f3", "g8f6", "f3g1", "f6g8", "g1f3", "g8f6", "f3g1" })
check("not yet", (g:status()), "playing")
play_all(g, { "f6g8" })
local s, d = g:status()
check("threefold", s .. ":" .. tostring(d), "draw:repetition")

-- Fifty-move rule
g = Game.new("4k3/8/8/8/8/8/8/R3K3 w - - 99 80")
check("49.5 moves still playing", (g:status()), "playing")
play_all(g, { "a1a2" })
s, d = g:status(); check("fifty", s .. ":" .. tostring(d), "draw:fifty")

-- Undo restores everything
g = Game.new()
play_all(g, { "e2e4", "e7e5", "g1f3" })
local fen3 = g.pos:to_fen()
play_all(g, { "b8c6" })
check("undo ok", g:undo(), true)
check("undo restores position", g.pos:to_fen(), fen3)
check("undo shortens history", #g.history, 3)
check("undo all", (function() while g:undo() do end return g.pos:to_fen() end)(), Rules.START_FEN)
check("undo on empty", g:undo(), false)

-- Save / load roundtrip
g = Game.new(); play_all(g, { "e2e4", "c7c5", "g1f3", "d7d6", "d2d4", "c5d4", "f3d4", "g8f6" })
local saved = g:to_table()
local g2 = Game.from_table(saved)
check("load same position", g2.pos:to_fen(), g.pos:to_fen())
check("load same history", #g2.history, 8)
check("load bad move refused", (Game.from_moves(Rules.START_FEN, { "e2e4", "e2e4" })), nil)
check("load nothing", (Game.from_table(nil)), nil)
check("load bad fen", (Game.from_moves("garbage", {})), nil)

print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
