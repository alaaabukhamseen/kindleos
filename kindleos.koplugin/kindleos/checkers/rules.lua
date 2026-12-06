-- American checkers (draughts) on 8x8, plain Lua with no KOReader code (so it is tested without KOReader).
--   * squares are 0..63 (row * 8 + column, row 0 at the top); only the dark squares are used: (row + column) is odd
--   * side 1 = White, at the bottom, moving up; side -1 = Black, at the top, moving down. White moves first.
--   * a man moves one step diagonally forward; a king one step in any diagonal direction
--   * jumping is compulsory; a piece keeps jumping while it can; a man that reaches the far row becomes a king and its move ends
--   * the side that cannot move loses; 40 moves each without a capture or a man move is a draw
local Rules = {}

local MAN, KING = 1, 2
Rules.MAN, Rules.KING = MAN, KING
Rules.WHITE, Rules.BLACK = 1, -1
Rules.DRAW_AFTER = 80 -- plies without a capture or a man move

local function row_of(i) return math.floor(i / 8) end
local function col_of(i) return i % 8 end
Rules.row_of, Rules.col_of = row_of, col_of
function Rules.square(row, col) return row * 8 + col end
function Rules.is_dark(i) return (row_of(i) + col_of(i)) % 2 == 1 end

local Pos = {}
Pos.__index = Pos
Rules.Pos = Pos

--- The starting position: Black on the top three rows, White on the bottom three, White to move.
function Rules.new()
    local b = {}
    for i = 0, 63 do
        b[i] = 0
        if Rules.is_dark(i) then
            local r = row_of(i)
            if r <= 2 then b[i] = -MAN elseif r >= 5 then b[i] = MAN end
        end
    end
    return setmetatable({ b = b, turn = 1, quiet = 0 }, Pos)
end

--- A position from 8 strings of 8 characters (row 0 first): . empty, w white man, W white king, b black man, B black king.
function Rules.from_rows(rows, turn)
    local map = { ["."] = 0, w = MAN, W = KING, b = -MAN, B = -KING }
    local b = {}
    for r = 1, 8 do
        for c = 1, 8 do b[(r - 1) * 8 + (c - 1)] = map[rows[r]:sub(c, c)] or 0 end
    end
    return setmetatable({ b = b, turn = turn or 1, quiet = 0 }, Pos)
end

function Pos:copy()
    local b = {}
    for i = 0, 63 do b[i] = self.b[i] end
    return setmetatable({ b = b, turn = self.turn, quiet = self.quiet }, Pos)
end

local function in_board(r, c) return r >= 0 and r <= 7 and c >= 0 and c <= 7 end

local DIRS_KING = { { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } }

local function dirs_for(piece, side)
    if math.abs(piece) == KING then return DIRS_KING end
    return { { -side, -1 }, { -side, 1 } } -- a man only goes forward (White up = row - 1, Black down = row + 1)
end

local function last_row(side) return side == 1 and 0 or 7 end

-- all jump sequences for the piece that stands on `from` (the board is not changed)
local function jumps(b, side, from)
    local out = {}
    local piece = b[from]
    local taken = {}
    local function walk(at, is_king, path, captured)
        local found = false
        for _, d in ipairs(dirs_for(is_king and KING * side or MAN * side, side)) do
            local r, c = row_of(at), col_of(at)
            local mr, mc, lr, lc = r + d[1], c + d[2], r + 2 * d[1], c + 2 * d[2]
            if in_board(lr, lc) then
                local mid, land = mr * 8 + mc, lr * 8 + lc
                local over = b[mid]
                -- an enemy piece not yet jumped, and an empty landing square (the square we started from counts as empty)
                if over ~= 0 and (over > 0) ~= (side > 0) and not taken[mid] and (b[land] == 0 or land == from) then
                    found = true
                    taken[mid] = true
                    path[#path + 1], captured[#captured + 1] = land, mid
                    local becomes_king = not is_king and lr == last_row(side)
                    if becomes_king then
                        out[#out + 1] = { from = from, to = land, path = { table.unpack(path) }, captured = { table.unpack(captured) }, promotes = true }
                    else
                        walk(land, is_king, path, captured)
                    end
                    path[#path], captured[#captured] = nil, nil
                    taken[mid] = nil
                end
            end
        end
        if not found and #path > 0 then
            out[#out + 1] = { from = from, to = at, path = { table.unpack(path) }, captured = { table.unpack(captured) }, promotes = false }
        end
    end
    walk(from, math.abs(piece) == KING, {}, {})
    return out
end

--- Every legal move for the side to move: { from =, to =, path = {landing squares}, captured = {squares}, promotes = bool }.
--- When any jump exists, only jumps are returned (jumping is compulsory).
function Pos:legal()
    local side, b = self.turn, self.b
    local jumping, stepping = {}, {}
    for from = 0, 63 do
        local p = b[from]
        if p ~= 0 and (p > 0) == (side > 0) then
            for _, m in ipairs(jumps(b, side, from)) do jumping[#jumping + 1] = m end
            if #jumping == 0 then
                for _, d in ipairs(dirs_for(p, side)) do
                    local r, c = row_of(from) + d[1], col_of(from) + d[2]
                    if in_board(r, c) and b[r * 8 + c] == 0 then
                        local to = r * 8 + c
                        stepping[#stepping + 1] = { from = from, to = to, path = { to }, captured = {},
                            promotes = math.abs(p) == MAN and r == last_row(side) }
                    end
                end
            end
        end
    end
    return #jumping > 0 and jumping or stepping
end

--- The position after a legal move (this position is not changed).
function Pos:apply(m)
    local n = self:copy()
    local piece = n.b[m.from]
    n.b[m.from] = 0
    for _, s in ipairs(m.captured) do n.b[s] = 0 end
    if m.promotes then piece = KING * self.turn end
    n.b[m.to] = piece
    n.turn = -self.turn
    if #m.captured > 0 or math.abs(self.b[m.from]) == MAN then n.quiet = 0 else n.quiet = self.quiet + 1 end
    return n
end

--- Number of men and kings of a side: men, kings.
function Pos:count(side)
    local men, kings = 0, 0
    for i = 0, 63 do
        local p = self.b[i]
        if p ~= 0 and (p > 0) == (side > 0) then
            if math.abs(p) == KING then kings = kings + 1 else men = men + 1 end
        end
    end
    return men, kings
end

--- nil while the game goes on, otherwise 1 (White won), -1 (Black won) or 0 (draw).
function Pos:result()
    if #self:legal() == 0 then return -self.turn end
    if self.quiet >= Rules.DRAW_AFTER then return 0 end
    return nil
end

--- The legal move that goes from `from` to `to` (several paths can end on the same square: the first is used), or nil.
function Pos:find_move(from, to)
    for _, m in ipairs(self:legal()) do
        if m.from == from and m.to == to then return m end
    end
end

--- Count of positions after n plies (to check the rules against the known numbers: 7, 49, 302, 1469, 7361, 36768).
function Pos:perft(n)
    if n == 0 then return 1 end
    local total = 0
    for _, m in ipairs(self:legal()) do total = total + self:apply(m):perft(n - 1) end
    return total
end

return Rules
