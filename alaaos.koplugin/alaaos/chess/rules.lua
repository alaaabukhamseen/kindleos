-- Chess rules: move generation, legality, make/unmake, FEN. Plain Lua (LuaJIT), no KOReader dependencies.
--
-- Squares are numbered 1..64: s = rank*8 + file + 1, with file 0..7 = a..h and rank 0..7 = ranks 1..8.
-- Pieces: 1 pawn, 2 knight, 3 bishop, 4 rook, 5 queen, 6 king. White is positive, black negative.
-- turn: 1 = white to move, -1 = black to move.
-- Castling rights are a bitmask: 1 white king side, 2 white queen side, 4 black king side, 8 black queen side.

local bit = require("bit")
local abs = math.abs

local Rules = {}

local P, N, B, R, Q, K = 1, 2, 3, 4, 5, 6
Rules.PAWN, Rules.KNIGHT, Rules.BISHOP, Rules.ROOK, Rules.QUEEN, Rules.KING = P, N, B, R, Q, K

-- move flags
local F_DOUBLE, F_EP, F_CASTLE_K, F_CASTLE_Q = 1, 2, 3, 4
Rules.F_DOUBLE, Rules.F_EP, Rules.F_CASTLE_K, Rules.F_CASTLE_Q = F_DOUBLE, F_EP, F_CASTLE_K, F_CASTLE_Q

local function sq(file, rank) return rank * 8 + file + 1 end
local function file_of(s) return (s - 1) % 8 end
local function rank_of(s) return math.floor((s - 1) / 8) end
Rules.sq, Rules.file_of, Rules.rank_of = sq, file_of, rank_of

function Rules.square_name(s)
    return string.char(97 + file_of(s)) .. tostring(rank_of(s) + 1)
end

function Rules.parse_square(name)
    if type(name) ~= "string" or #name ~= 2 then return nil end
    local f, r = name:byte(1) - 96, name:byte(2) - 48
    if f < 1 or f > 8 or r < 1 or r > 8 then return nil end
    return sq(f - 1, r - 1)
end

---------------------------------------------------------------------------
-- Precomputed tables
---------------------------------------------------------------------------
local KNIGHT, KING, ORTH, DIAG = {}, {}, {}, {}
local PAWN_FROM = { [1] = {}, [-1] = {} } -- squares from which a pawn of that colour attacks s

local function onboard(f, r) return f >= 0 and f < 8 and r >= 0 and r < 8 end

local function build_ray(f, r, df, dr)
    local ray = {}
    f, r = f + df, r + dr
    while onboard(f, r) do
        ray[#ray + 1] = sq(f, r)
        f, r = f + df, r + dr
    end
    return ray
end

for r = 0, 7 do
    for f = 0, 7 do
        local s = sq(f, r)
        KNIGHT[s], KING[s], ORTH[s], DIAG[s] = {}, {}, {}, {}
        for _, d in ipairs({ { 1, 2 }, { 2, 1 }, { -1, 2 }, { -2, 1 }, { 1, -2 }, { 2, -1 }, { -1, -2 }, { -2, -1 } }) do
            if onboard(f + d[1], r + d[2]) then KNIGHT[s][#KNIGHT[s] + 1] = sq(f + d[1], r + d[2]) end
        end
        for df = -1, 1 do
            for dr = -1, 1 do
                if (df ~= 0 or dr ~= 0) and onboard(f + df, r + dr) then
                    KING[s][#KING[s] + 1] = sq(f + df, r + dr)
                end
            end
        end
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do ORTH[s][#ORTH[s] + 1] = build_ray(f, r, d[1], d[2]) end
        for _, d in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do DIAG[s][#DIAG[s] + 1] = build_ray(f, r, d[1], d[2]) end
        PAWN_FROM[1][s], PAWN_FROM[-1][s] = {}, {}
        for _, df in ipairs({ -1, 1 }) do
            if onboard(f + df, r - 1) then PAWN_FROM[1][s][#PAWN_FROM[1][s] + 1] = sq(f + df, r - 1) end
            if onboard(f + df, r + 1) then PAWN_FROM[-1][s][#PAWN_FROM[-1][s] + 1] = sq(f + df, r + 1) end
        end
    end
end

---------------------------------------------------------------------------
-- Position
---------------------------------------------------------------------------
local Position = {}
Position.__index = Position
Rules.Position = Position

local START_FEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
Rules.START_FEN = START_FEN

local PIECE_CHARS = { [P] = "p", [N] = "n", [B] = "b", [R] = "r", [Q] = "q", [K] = "k" }
local CHAR_PIECES = { p = P, n = N, b = B, r = R, q = Q, k = K }

--- Build a position from FEN. Returns position, or nil + error message.
function Rules.from_fen(fen)
    local fields = {}
    for w in tostring(fen):gmatch("%S+") do fields[#fields + 1] = w end
    if #fields < 4 then return nil, "FEN needs at least 4 fields" end
    local pos = setmetatable({ b = {}, stack = {}, ksq = {} }, Position)
    for s = 1, 64 do pos.b[s] = 0 end

    local rows = {}
    for row in fields[1]:gmatch("[^/]+") do rows[#rows + 1] = row end
    if #rows ~= 8 then return nil, "FEN board needs 8 ranks" end
    local kings = { [1] = 0, [-1] = 0 }
    for i, row in ipairs(rows) do
        local rank, file = 8 - i, 0
        for c in row:gmatch(".") do
            local n = tonumber(c)
            if n then
                if n < 1 or n > 8 then return nil, "bad digit in FEN" end
                file = file + n
            else
                local t = CHAR_PIECES[c:lower()]
                if not t or file > 7 then return nil, "bad piece in FEN" end
                local colour = (c == c:upper()) and 1 or -1
                if t == P and (rank == 0 or rank == 7) then return nil, "pawn on first or last rank" end
                pos.b[sq(file, rank)] = t * colour
                if t == K then kings[colour] = kings[colour] + 1; pos.ksq[colour] = sq(file, rank) end
                file = file + 1
            end
        end
        if file ~= 8 then return nil, "FEN rank does not have 8 squares" end
    end
    if kings[1] ~= 1 or kings[-1] ~= 1 then return nil, "each side needs exactly one king" end

    if fields[2] == "w" then pos.turn = 1 elseif fields[2] == "b" then pos.turn = -1 else return nil, "bad side to move" end

    pos.castle = 0
    if fields[3] ~= "-" then
        for c in fields[3]:gmatch(".") do
            local m = ({ K = 1, Q = 2, k = 4, q = 8 })[c]
            if not m then return nil, "bad castling field" end
            pos.castle = bit.bor(pos.castle, m)
        end
    end
    -- drop rights that the pieces on the board cannot support
    local b = pos.b
    if b[5] ~= K then pos.castle = bit.band(pos.castle, 12) end
    if b[61] ~= -K then pos.castle = bit.band(pos.castle, 3) end
    if b[8] ~= R then pos.castle = bit.band(pos.castle, 14) end
    if b[1] ~= R then pos.castle = bit.band(pos.castle, 13) end
    if b[64] ~= -R then pos.castle = bit.band(pos.castle, 11) end
    if b[57] ~= -R then pos.castle = bit.band(pos.castle, 7) end

    pos.ep = 0
    if fields[4] ~= "-" then
        local e = Rules.parse_square(fields[4])
        if not e then return nil, "bad en passant square" end
        pos.ep = e
    end
    pos.half = tonumber(fields[5]) or 0
    pos.full = tonumber(fields[6]) or 1
    -- the side NOT to move must not be in check (illegal position)
    if pos:attacked(pos.ksq[-pos.turn], pos.turn) then return nil, "side not to move is in check" end
    return pos
end

function Rules.new_game()
    return Rules.from_fen(START_FEN)
end

function Position:to_fen()
    local rows = {}
    for rank = 7, 0, -1 do
        local row, empty = {}, 0
        for file = 0, 7 do
            local p = self.b[sq(file, rank)]
            if p == 0 then
                empty = empty + 1
            else
                if empty > 0 then row[#row + 1] = tostring(empty); empty = 0 end
                local c = PIECE_CHARS[abs(p)]
                row[#row + 1] = p > 0 and c:upper() or c
            end
        end
        if empty > 0 then row[#row + 1] = tostring(empty) end
        rows[#rows + 1] = table.concat(row)
    end
    local cs = ""
    if bit.band(self.castle, 1) ~= 0 then cs = cs .. "K" end
    if bit.band(self.castle, 2) ~= 0 then cs = cs .. "Q" end
    if bit.band(self.castle, 4) ~= 0 then cs = cs .. "k" end
    if bit.band(self.castle, 8) ~= 0 then cs = cs .. "q" end
    if cs == "" then cs = "-" end
    return string.format("%s %s %s %s %d %d", table.concat(rows, "/"), self.turn == 1 and "w" or "b", cs,
        self.ep ~= 0 and Rules.square_name(self.ep) or "-", self.half, self.full)
end

--- Copy without the undo stack.
function Position:clone()
    local c = setmetatable({ b = {}, stack = {}, ksq = { [1] = self.ksq[1], [-1] = self.ksq[-1] } }, Position)
    for s = 1, 64 do c.b[s] = self.b[s] end
    c.turn, c.castle, c.ep, c.half, c.full = self.turn, self.castle, self.ep, self.half, self.full
    return c
end

--- Is square s attacked by a piece of colour `by` (1 or -1)?
function Position:attacked(s, by)
    local b = self.b
    for _, f in ipairs(PAWN_FROM[by][s]) do if b[f] == by * P then return true end end
    for _, t in ipairs(KNIGHT[s]) do if b[t] == by * N then return true end end
    for _, t in ipairs(KING[s]) do if b[t] == by * K then return true end end
    local rook, bishop, queen = by * R, by * B, by * Q
    for _, ray in ipairs(ORTH[s]) do
        for _, t in ipairs(ray) do
            local p = b[t]
            if p ~= 0 then
                if p == rook or p == queen then return true end
                break
            end
        end
    end
    for _, ray in ipairs(DIAG[s]) do
        for _, t in ipairs(ray) do
            local p = b[t]
            if p ~= 0 then
                if p == bishop or p == queen then return true end
                break
            end
        end
    end
    return false
end

function Position:in_check()
    return self:attacked(self.ksq[self.turn], -self.turn)
end

local function add(out, from, to, piece, cap, promo, flag)
    out[#out + 1] = { from = from, to = to, piece = piece, cap = cap, promo = promo, flag = flag }
end

local PROMOS = { Q, R, B, N }

--- Pseudo-legal moves (may leave own king in check). captures_only: captures and promotions only.
function Position:pseudo(captures_only)
    local out, b, turn = {}, self.b, self.turn
    local fwd = 8 * turn
    local start_rank = turn == 1 and 1 or 6
    local last_rank = turn == 1 and 7 or 0
    for s = 1, 64 do
        local p = b[s]
        if p ~= 0 and p * turn > 0 then
            local t = abs(p)
            if t == P then
                local to = s + fwd
                if b[to] == 0 then
                    if rank_of(to) == last_rank then
                        for _, pr in ipairs(PROMOS) do add(out, s, to, p, 0, pr, nil) end
                    elseif not captures_only then
                        add(out, s, to, p, 0, nil, nil)
                        if rank_of(s) == start_rank and b[to + fwd] == 0 then add(out, s, to + fwd, p, 0, nil, F_DOUBLE) end
                    end
                end
                local f = file_of(s)
                for df = -1, 1, 2 do
                    if f + df >= 0 and f + df <= 7 then
                        local c = to + df
                        local target = b[c]
                        if target ~= 0 and target * turn < 0 then
                            if rank_of(c) == last_rank then
                                for _, pr in ipairs(PROMOS) do add(out, s, c, p, target, pr, nil) end
                            else
                                add(out, s, c, p, target, nil, nil)
                            end
                        elseif c == self.ep and target == 0 then
                            add(out, s, c, p, -turn * P, nil, F_EP)
                        end
                    end
                end
            elseif t == N or t == K then
                for _, c in ipairs(t == N and KNIGHT[s] or KING[s]) do
                    local target = b[c]
                    if target == 0 then
                        if not captures_only then add(out, s, c, p, 0, nil, nil) end
                    elseif target * turn < 0 then
                        add(out, s, c, p, target, nil, nil)
                    end
                end
            else
                local function slide(rays)
                    for _, ray in ipairs(rays) do
                        for _, c in ipairs(ray) do
                            local target = b[c]
                            if target == 0 then
                                if not captures_only then add(out, s, c, p, 0, nil, nil) end
                            else
                                if target * turn < 0 then add(out, s, c, p, target, nil, nil) end
                                break
                            end
                        end
                    end
                end
                if t == R or t == Q then slide(ORTH[s]) end
                if t == B or t == Q then slide(DIAG[s]) end
            end
        end
    end

    if not captures_only then
        local base = turn == 1 and 0 or 56
        local ks = base + 5 -- e1 / e8
        if b[ks] == K * turn then
            local k_right = turn == 1 and 1 or 4
            local q_right = turn == 1 and 2 or 8
            local enemy = -turn
            if bit.band(self.castle, k_right) ~= 0 and b[base + 6] == 0 and b[base + 7] == 0
                and not self:attacked(ks, enemy) and not self:attacked(base + 6, enemy) and not self:attacked(base + 7, enemy) then
                add(out, ks, base + 7, K * turn, 0, nil, F_CASTLE_K)
            end
            if bit.band(self.castle, q_right) ~= 0 and b[base + 2] == 0 and b[base + 3] == 0 and b[base + 4] == 0
                and not self:attacked(ks, enemy) and not self:attacked(base + 4, enemy) and not self:attacked(base + 3, enemy) then
                add(out, ks, base + 3, K * turn, 0, nil, F_CASTLE_Q)
            end
        end
    end
    return out
end

function Position:make(m)
    local b, turn = self.b, self.turn
    self.stack[#self.stack + 1] = { castle = self.castle, ep = self.ep, half = self.half, m = m }
    local piece = b[m.from]
    b[m.from] = 0
    if m.flag == F_EP then b[m.to - 8 * turn] = 0 end
    b[m.to] = m.promo and m.promo * turn or piece
    if m.flag == F_CASTLE_K then
        local base = turn == 1 and 0 or 56
        b[base + 8], b[base + 6] = 0, R * turn
    elseif m.flag == F_CASTLE_Q then
        local base = turn == 1 and 0 or 56
        b[base + 1], b[base + 4] = 0, R * turn
    end
    if abs(piece) == K then
        self.ksq[turn] = m.to
        self.castle = bit.band(self.castle, turn == 1 and 12 or 3)
    end
    local from, to = m.from, m.to
    if from == 1 or to == 1 then self.castle = bit.band(self.castle, 13) end
    if from == 8 or to == 8 then self.castle = bit.band(self.castle, 14) end
    if from == 57 or to == 57 then self.castle = bit.band(self.castle, 7) end
    if from == 64 or to == 64 then self.castle = bit.band(self.castle, 11) end
    self.ep = m.flag == F_DOUBLE and (m.from + 8 * turn) or 0
    if abs(piece) == P or m.cap ~= 0 then self.half = 0 else self.half = self.half + 1 end
    if turn == -1 then self.full = self.full + 1 end
    self.turn = -turn
end

function Position:unmake()
    local u = table.remove(self.stack)
    local m, b = u.m, self.b
    self.turn = -self.turn
    local turn = self.turn
    local piece = m.promo and P * turn or b[m.to]
    b[m.from] = piece
    if m.flag == F_EP then
        b[m.to] = 0
        b[m.to - 8 * turn] = m.cap
    else
        b[m.to] = m.cap
    end
    if m.flag == F_CASTLE_K then
        local base = turn == 1 and 0 or 56
        b[base + 8], b[base + 6] = R * turn, 0
    elseif m.flag == F_CASTLE_Q then
        local base = turn == 1 and 0 or 56
        b[base + 1], b[base + 4] = R * turn, 0
    end
    if abs(piece) == K then self.ksq[turn] = m.from end
    self.castle, self.ep, self.half = u.castle, u.ep, u.half
    if turn == -1 then self.full = self.full - 1 end
end

--- Legal moves for the side to move.
function Position:legal(captures_only)
    local out, turn = {}, self.turn
    for _, m in ipairs(self:pseudo(captures_only)) do
        self:make(m)
        if not self:attacked(self.ksq[turn], -turn) then out[#out + 1] = m end
        self:unmake()
    end
    return out
end

function Position:perft(depth)
    if depth == 0 then return 1 end
    local n = 0
    for _, m in ipairs(self:legal()) do
        if depth == 1 then
            n = n + 1
        else
            self:make(m)
            n = n + self:perft(depth - 1)
            self:unmake()
        end
    end
    return n
end

--- true when neither side can possibly deliver mate (K v K, K+minor v K, bishops all on one colour).
function Position:insufficient_material()
    local minors, bishops_light, bishops_dark = 0, 0, 0
    for s = 1, 64 do
        local t = abs(self.b[s])
        if t == P or t == R or t == Q then return false end
        if t == N then minors = minors + 1 end
        if t == B then
            minors = minors + 1
            if (file_of(s) + rank_of(s)) % 2 == 0 then bishops_dark = bishops_dark + 1 else bishops_light = bishops_light + 1 end
        end
    end
    if minors <= 1 then return true end
    local knights = minors - bishops_light - bishops_dark
    return knights == 0 and (bishops_light == 0 or bishops_dark == 0)
end

--- Position identity for repetition: board, side to move, castling, and en passant only if usable.
function Position:key()
    local parts = {}
    for s = 1, 64 do parts[s] = string.char(self.b[s] + 70) end
    local ep = 0
    if self.ep ~= 0 then
        for _, m in ipairs(self:pseudo()) do
            if m.flag == F_EP then ep = self.ep; break end
        end
    end
    return table.concat(parts) .. self.turn .. "," .. self.castle .. "," .. ep
end

return Rules
