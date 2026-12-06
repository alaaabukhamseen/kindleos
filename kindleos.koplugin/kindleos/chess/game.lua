-- A chess game: position + move history, notation, game status, undo, save/load.
local Rules = require("kindleos.chess.rules")

local abs = math.abs
local Game = {}
Game.__index = Game

local LETTERS = { [Rules.KNIGHT] = "N", [Rules.BISHOP] = "B", [Rules.ROOK] = "R", [Rules.QUEEN] = "Q", [Rules.KING] = "K" }
local PROMO_CHARS = { [Rules.KNIGHT] = "n", [Rules.BISHOP] = "b", [Rules.ROOK] = "r", [Rules.QUEEN] = "q" }
local CHAR_PROMOS = { n = Rules.KNIGHT, b = Rules.BISHOP, r = Rules.ROOK, q = Rules.QUEEN }

--- New game from FEN (defaults to the standard start). Returns game, or nil + error.
function Game.new(fen)
    local pos, err = Rules.from_fen(fen or Rules.START_FEN)
    if not pos then return nil, err end
    local g = setmetatable({ start_fen = pos:to_fen(), pos = pos, history = {}, keys = { pos:key() } }, Game)
    return g
end

function Game:turn() return self.pos.turn end
function Game:legal() return self.pos:legal() end

function Game:legal_from(s)
    local out = {}
    for _, m in ipairs(self.pos:legal()) do
        if m.from == s then out[#out + 1] = m end
    end
    return out
end

--- Find the legal move from->to (promo = piece type or nil). nil if illegal.
function Game:find(from, to, promo)
    for _, m in ipairs(self.pos:legal()) do
        if m.from == from and m.to == to and m.promo == promo then return m end
    end
    return nil
end

--- true when from->to is a promotion move (several legal moves share from/to).
function Game:is_promotion(from, to)
    for _, m in ipairs(self.pos:legal()) do
        if m.from == from and m.to == to and m.promo then return true end
    end
    return false
end

function Rules.uci(m)
    return Rules.square_name(m.from) .. Rules.square_name(m.to) .. (m.promo and PROMO_CHARS[m.promo] or "")
end
Game.uci = Rules.uci

--- Standard algebraic notation of legal move m in the current position (before playing it).
function Game:san(m)
    local pos = self.pos
    local t = abs(m.piece)
    local s
    if m.flag == Rules.F_CASTLE_K then
        s = "O-O"
    elseif m.flag == Rules.F_CASTLE_Q then
        s = "O-O-O"
    else
        local capture = m.cap ~= 0
        local dest = Rules.square_name(m.to)
        if t == Rules.PAWN then
            s = (capture and (string.char(97 + Rules.file_of(m.from)) .. "x") or "") .. dest
            if m.promo then s = s .. "=" .. LETTERS[m.promo] end
        else
            local same_file, same_rank, ambiguous = false, false, false
            for _, o in ipairs(pos:legal()) do
                if o.to == m.to and o.from ~= m.from and o.piece == m.piece then
                    ambiguous = true
                    if Rules.file_of(o.from) == Rules.file_of(m.from) then same_file = true end
                    if Rules.rank_of(o.from) == Rules.rank_of(m.from) then same_rank = true end
                end
            end
            local dis = ""
            if ambiguous then
                if not same_file then
                    dis = string.char(97 + Rules.file_of(m.from))
                elseif not same_rank then
                    dis = tostring(Rules.rank_of(m.from) + 1)
                else
                    dis = Rules.square_name(m.from)
                end
            end
            s = LETTERS[t] .. dis .. (capture and "x" or "") .. dest
        end
    end
    pos:make(m)
    if pos:in_check() then
        s = s .. (#pos:legal() == 0 and "#" or "+")
    end
    pos:unmake()
    return s
end

--- Play a legal move. Returns its SAN.
function Game:play(m)
    local san = self:san(m)
    self.pos:make(m)
    self.pos.stack = {} -- history is kept by the game; no need to keep the undo stack growing
    self.history[#self.history + 1] = { move = m, san = san, uci = Rules.uci(m) }
    self.keys[#self.keys + 1] = self.pos:key()
    return san
end

--- Take back the last move. Returns true when something was undone.
function Game:undo()
    if #self.history == 0 then return false end
    -- replay from the start: simple and always consistent
    local moves = {}
    for i = 1, #self.history - 1 do moves[i] = self.history[i].uci end
    local g = Game.from_moves(self.start_fen, moves)
    self.pos, self.history, self.keys = g.pos, g.history, g.keys
    return true
end

--- Parse a move like "e2e4" or "e7e8q" in the current position. nil if illegal.
function Game:parse_uci(str)
    if type(str) ~= "string" or (#str ~= 4 and #str ~= 5) then return nil end
    local from, to = Rules.parse_square(str:sub(1, 2)), Rules.parse_square(str:sub(3, 4))
    if not from or not to then return nil end
    local promo = #str == 5 and CHAR_PROMOS[str:sub(5, 5)] or nil
    if #str == 5 and not promo then return nil end
    return self:find(from, to, promo)
end

function Game:count_repetitions()
    local cur, n = self.keys[#self.keys], 0
    for _, k in ipairs(self.keys) do if k == cur then n = n + 1 end end
    return n
end

--- Counts of each position key so far (used by the computer to avoid repeating).
function Game:key_counts()
    local counts = {}
    for _, k in ipairs(self.keys) do counts[k] = (counts[k] or 0) + 1 end
    return counts
end

--- Returns state, detail:
---   "playing"   | "check" | "checkmate" (detail = winner colour 1/-1) | "stalemate"
---   "draw"      (detail = "fifty", "material" or "repetition")
function Game:status()
    local pos = self.pos
    local check = pos:in_check()
    if #pos:legal() == 0 then
        if check then return "checkmate", -pos.turn end
        return "stalemate"
    end
    if pos.half >= 100 then return "draw", "fifty" end
    if pos:insufficient_material() then return "draw", "material" end
    if self:count_repetitions() >= 3 then return "draw", "repetition" end
    return check and "check" or "playing"
end

function Game:is_over()
    local st = self:status()
    return st == "checkmate" or st == "stalemate" or st == "draw"
end

--- Plain table for saving: {fen = start position, moves = {"e2e4", ...}}
function Game:to_table()
    local moves = {}
    for i, h in ipairs(self.history) do moves[i] = h.uci end
    return { fen = self.start_fen, moves = moves }
end

--- Rebuild a game from a start FEN and a list of UCI moves. Returns game, or nil + error.
function Game.from_moves(fen, moves)
    local g, err = Game.new(fen)
    if not g then return nil, err end
    for i, str in ipairs(moves or {}) do
        local m = g:parse_uci(str)
        if not m then return nil, "illegal move " .. tostring(str) .. " at move " .. i end
        g:play(m)
    end
    return g
end

function Game.from_table(t)
    if type(t) ~= "table" then return nil, "no saved game" end
    return Game.from_moves(t.fen, t.moves)
end

return Game
