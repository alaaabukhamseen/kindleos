-- Run: ./run_tests.sh   (uses the LuaJIT that ships with KOReader)
package.path = "kindleos.koplugin/?.lua;" .. package.path
local Rules = require("kindleos.chess.rules")

local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then
        failures = failures + 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

-- Well-known perft positions (chessprogramming.org "Perft Results")
local cases = {
    { "start", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", { 20, 400, 8902, 197281 } },
    { "kiwipete", "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", { 48, 2039, 97862 } },
    { "pos3 (en passant, pins)", "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", { 14, 191, 2812, 43238 } },
    { "pos4 (promotion, castling)", "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", { 6, 264, 9467 } },
    { "pos4 mirrored", "r2q1rk1/pP1p2pp/Q4n2/bbp1p3/Np6/1B3NBn/pPPP1PPP/R3K2R b KQ - 0 1", { 6, 264, 9467 } },
    { "pos5", "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", { 44, 1486, 62379 } },
    { "pos6", "r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P1b1/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10", { 46, 2079, 89890 } },
}

local t0 = os.clock()
for _, c in ipairs(cases) do
    local pos, err = Rules.from_fen(c[2])
    check(c[1] .. " parses", pos ~= nil, true)
    if pos then
        check(c[1] .. " fen roundtrip", pos:to_fen(), c[2])
        for depth, want in ipairs(c[3]) do
            check(string.format("%s perft(%d)", c[1], depth), pos:perft(depth), want)
        end
        check(c[1] .. " position restored after perft", pos:to_fen(), c[2])
    else
        print("  parse error: " .. tostring(err))
    end
end

-- bad FENs are refused
for _, bad in ipairs({
    "", "8/8/8/8/8/8/8/8 w - - 0 1", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBN w KQkq - 0 1",
    "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR x KQkq - 0 1",
}) do
    check("bad fen refused: " .. bad, (Rules.from_fen(bad)), nil)
end
-- side not to move in check = illegal position
check("illegal check position refused", (Rules.from_fen("4k3/8/8/8/8/8/4R3/4K3 w - - 0 1")), nil)

print(string.format("%d checks, %d failures, %.1fs", checks, failures, os.clock() - t0))
os.exit(failures == 0 and 0 or 1)
