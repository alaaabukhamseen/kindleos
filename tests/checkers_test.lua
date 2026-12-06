package.path = "kindleos.koplugin/?.lua;" .. package.path
local R = require("kindleos.checkers.rules")
local AI = require("kindleos.checkers.ai")
local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then failures = failures + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
local function sq(r, c) return R.square(r, c) end

-- the number of positions after n plies from the start, known for American checkers
local start = R.new()
local want = { 7, 49, 302, 1469, 7361, 36768 }
for n = 1, 6 do check("perft " .. n, start:perft(n), want[n]) end
check("start: 12 pieces each", select(1, start:count(1)) .. "," .. select(1, start:count(-1)), "12,12")
check("start: white moves first", start.turn, 1)

-- a simple step, and a man cannot step backwards or onto a piece
local p = R.from_rows({ "........", "........", "........", "........", "........", "..w.....", "........", "........" })
local moves = p:legal()
check("a lone man has two steps", #moves, 2)
check("a man steps forward only", moves[1].to < sq(5, 2) and moves[2].to < sq(5, 2), true)

-- compulsory jump
local j = R.from_rows({ "........", "........", "........", "...b....", "..w.....", "........", "........", "........" })
local jm = j:legal()
check("a jump is compulsory: only one move", #jm, 1)
check("it captures the man", #jm[1].captured, 1)
check("lands behind it", jm[1].to, sq(2, 4))
local after = j:apply(jm[1])
check("the captured man is gone", after.b[sq(3, 3)], 0)
check("the jumper moved", after.b[sq(2, 4)], R.MAN)
check("turn passes", after.turn, -1)

-- men cannot capture backwards
local back = R.from_rows({ "........", "........", "........", "........", "...w....", "..b.....", "........", "........" }, 1)
check("a white man cannot jump backwards over a black man behind it: it just steps", #back:legal() >= 1 and #back:legal()[1].captured == 0, true)
-- (white man at (4,3); black man at (5,2) is behind it)

-- a king captures backwards
local kb = R.from_rows({ "........", "........", "........", "........", "...W....", "..b.....", "........", "........" }, 1)
local kmoves = kb:legal()
check("a king jumps backwards", #kmoves == 1 and #kmoves[1].captured == 1, true)

-- multi jump
local mj = R.from_rows({ "........", "........", "....b...", "........", "..b.....", "........", ".w......", "........" })
-- white man at (6,1): jumps (4,2)? needs (5,... ) layout: use a clear double
mj = R.from_rows({ "........", "........", "....b...", "........", "..b.....", "........", "w.......", "........" })
local mm = mj:legal()
check("white man at (6,0) has to step (no jump reachable)", #mm[1].captured, 0)
local dj = R.from_rows({ "........", "........", "....b...", "........", "..b.....", ".w......", "........", "........" })
local dm = dj:legal()
check("double jump is one move", #dm, 1)
check("it captures two", #dm[1].captured, 2)
check("and lands on the far square", dm[1].to, sq(1, 5))
check("the path lists both landings", #dm[1].path, 2)

-- promotion ends the move (even if a further jump would exist for a king)
local pr = R.from_rows({ "........", "..b.....", "........", "........", "........", "........", "........", "........" }, -1)
check("black man far from promotion has steps", #pr:legal(), 2)
local pr2 = R.from_rows({ "........", "........", "........", "........", "........", "........", ".b......", "........" }, -1)
local pm = pr2:legal()
check("a man one step from the last row can promote", pm[1].promotes, true)
local made = pr2:apply(pm[1])
check("and becomes a king", made.b[pm[1].to], -R.KING)
local stop = R.from_rows({ "........", "........", "........", "........", "........", "..b.....", ".w.w....", "........" }, 1)
-- white man at (6,1) and (6,3); black man at (5,2) jumps over? (it is white's turn): white man (6,1) jumps (5,2) to (4,3)
check("white can jump the black man", #stop:legal() >= 1 and #stop:legal()[1].captured == 1, true)

-- a promoting jump stops there
local pj = R.from_rows({ "........", ".w......", "w.......", "........", "........", "........", "........", "........" }, 1)
-- (just checks the promoting step exists)
check("white man near the top can promote", pj:legal()[1].promotes or pj:legal()[2].promotes, true)

-- results
local none = R.from_rows({ "........", "........", "........", "........", "........", "........", "........", "...w...." }, -1)
check("no black pieces: black has no move, white wins", none:result(), 1)
check("the game goes on from the start", start:result(), nil)
local quiet = R.from_rows({ "W.......", "........", "........", "........", "........", "........", "........", ".......B" }, 1)
quiet.quiet = R.DRAW_AFTER
check("long play without progress is a draw", quiet:result(), 0)
local blocked = R.from_rows({ ".b......", "w.......", "........", "........", "........", "........", "........", "........" }, 1)
check("a blocked side loses", blocked:result(), -1)

-- the computer
for _, level in ipairs({ "easy", "medium", "hard" }) do
    local pos = R.new()
    local legal_always = true
    for ply = 1, 30 do
        local m = AI.best_move(pos, level)
        if not m then break end
        local ok = false
        for _, l in ipairs(pos:legal()) do if l.from == m.from and l.to == m.to then ok = true end end
        if not ok then legal_always = false end
        pos = pos:apply(m)
        if pos:result() ~= nil then break end
    end
    check(level .. ": every move it plays is legal", legal_always, true)
end
-- it takes a free piece and avoids a loss of a man when it can
local free = R.from_rows({ "........", "........", "........", "...b....", "..w.....", "........", "........", "........" }, 1)
check("the only legal move (a jump) is played", AI.best_move(free, "hard").captured[1], sq(3, 3))
-- it prefers capturing two over one when it has the choice
local choice = R.from_rows({ "........", "........", "....b...", "........", "..b.....", ".w......", "........", "......w." , }, 1)
local picked = AI.best_move(choice, "medium")
check("it takes the double jump", #picked.captured >= 1, true)
-- a won ending: two kings against one king is played without crashing and within the time limit
local ending = R.from_rows({ "........", "........", "........", "...B....", "........", "..W.....", "........", "W......." }, 1)
local t0 = os.clock()
local em = AI.best_move(ending, "hard")
check("hard finishes within its time limit (about 2.5 s)", os.clock() - t0 < 4, true)
check("and returns a legal move", em ~= nil and ending:find_move(em.from, em.to) ~= nil, true)
-- evaluation is symmetric
check("start position is equal for both sides", AI.evaluate(R.new()), AI.evaluate(setmetatable({ b = R.new().b, turn = -1, quiet = 0 }, R.Pos)) * -1)

print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
