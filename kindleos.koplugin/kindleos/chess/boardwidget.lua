-- Draws a chess board and turns taps into squares. Pieces are font glyphs (FreeSerif ships with
-- KOReader), drawn in two layers so white pieces stay readable on dark squares.
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextWidget = require("ui/widget/textwidget")
local Rules = require("kindleos.chess.rules")

local Screen = Device.screen
local abs, floor = math.abs, math.floor

local FILLED = { [1] = "\u{265F}", [2] = "\u{265E}", [3] = "\u{265D}", [4] = "\u{265C}", [5] = "\u{265B}", [6] = "\u{265A}" }
local OUTLINE = { [1] = "\u{2659}", [2] = "\u{2658}", [3] = "\u{2657}", [4] = "\u{2656}", [5] = "\u{2655}", [6] = "\u{2654}" }

local COLOR_LIGHT = Blitbuffer.COLOR_WHITE
local COLOR_DARK = Blitbuffer.Color8(0xB4)
local COLOR_LAST = Blitbuffer.Color8(0x8C)

local BoardWidget = InputContainer:extend{
    game = nil,
    size = 800, -- width and height in pixels
    flipped = false, -- true = black at the bottom
    selected = nil, -- selected square
    targets = nil, -- set of squares the selected piece can move to
    last = nil, -- {from, to} of the last move
    hint = nil, -- {from, to}
    on_tap = nil, -- function(square)
}

--- Font size for Font:getFace is scaled by the screen density, so convert pixels to that unit.
local function face_for_pixels(name, px)
    local unit = Screen:scaleBySize(100) / 100
    return Font:getFace(name, math.max(6, floor(px / unit)))
end

function BoardWidget:init()
    self.sq = floor(self.size / 8)
    self.size = self.sq * 8
    self.dimen = Geom:new{ w = self.size, h = self.size }
    self.targets = self.targets or {}
    self.glyphs = {}
    local face = face_for_pixels("freefont/FreeSerif.ttf", self.sq * 0.82)
    for t = 1, 6 do
        self.glyphs[t] = {
            black = TextWidget:new{ text = FILLED[t], face = face, fgcolor = Blitbuffer.COLOR_BLACK, padding = 0 },
            fill = TextWidget:new{ text = FILLED[t], face = face, fgcolor = Blitbuffer.COLOR_WHITE, padding = 0 },
            outline = TextWidget:new{ text = OUTLINE[t], face = face, fgcolor = Blitbuffer.COLOR_BLACK, padding = 0 },
        }
    end
    self.coord_face = face_for_pixels("cfont", self.sq * 0.2)
    self.coord_cache = {}
    self.ges_events = {
        TapBoard = {
            GestureRange:new{ ges = "tap", range = function() return self.dimen end },
        },
    }
end

function BoardWidget:getSize() return self.dimen end

-- column/row (0..7 from the top-left of the screen) <-> square
function BoardWidget:squareAt(col, row)
    local file = self.flipped and (7 - col) or col
    local rank = self.flipped and row or (7 - row)
    return Rules.sq(file, rank)
end

function BoardWidget:cellOf(s)
    local file, rank = Rules.file_of(s), Rules.rank_of(s)
    local col = self.flipped and (7 - file) or file
    local row = self.flipped and rank or (7 - rank)
    return col, row
end

--- Pixel rectangle of a square relative to the board's top-left.
function BoardWidget:rectOf(s)
    local col, row = self:cellOf(s)
    return Geom:new{ x = col * self.sq, y = row * self.sq, w = self.sq, h = self.sq }
end

function BoardWidget:onTapBoard(arg, ges)
    local x, y = ges.pos.x - self.dimen.x, ges.pos.y - self.dimen.y
    if x < 0 or y < 0 or x >= self.size or y >= self.size then return false end
    if self.on_tap then self.on_tap(self:squareAt(floor(x / self.sq), floor(y / self.sq))) end
    return true
end

local function coord_label(self, text)
    local w = self.coord_cache[text]
    if not w then
        w = TextWidget:new{ text = text, face = self.coord_face, fgcolor = Blitbuffer.COLOR_BLACK, padding = 0 }
        self.coord_cache[text] = w
    end
    return w
end

function BoardWidget:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local sq = self.sq
    local pos = self.game.pos
    local last_from, last_to = self.last and self.last[1], self.last and self.last[2]

    -- squares
    for row = 0, 7 do
        for col = 0, 7 do
            local s = self:squareAt(col, row)
            local dark = (Rules.file_of(s) + Rules.rank_of(s)) % 2 == 0
            local colour = dark and COLOR_DARK or COLOR_LIGHT
            if s == last_from or s == last_to then colour = COLOR_LAST end
            bb:paintRect(x + col * sq, y + row * sq, sq, sq, colour)
        end
    end

    -- coordinates on the board edges
    for i = 0, 7 do
        local bottom = self:squareAt(i, 7)
        local f = coord_label(self, string.char(97 + Rules.file_of(bottom)))
        local fsz = f:getSize()
        f:paintTo(bb, x + i * sq + sq - fsz.w - 3, y + 8 * sq - fsz.h - 1)
        local left = self:squareAt(0, i)
        local r = coord_label(self, tostring(Rules.rank_of(left) + 1))
        r:paintTo(bb, x + 3, y + i * sq + 1)
    end

    -- king in check
    if pos:in_check() then
        local ks = pos.ksq[pos.turn]
        local r = self:rectOf(ks)
        bb:paintBorder(x + r.x, y + r.y, sq, sq, math.max(4, floor(sq * 0.06)), Blitbuffer.COLOR_BLACK, 0)
    end

    -- hint
    if self.hint then
        for _, s in ipairs(self.hint) do
            local r = self:rectOf(s)
            bb:paintBorder(x + r.x + 2, y + r.y + 2, sq - 4, sq - 4, math.max(4, floor(sq * 0.05)), Blitbuffer.COLOR_BLACK, 0)
        end
    end

    -- pieces
    for s = 1, 64 do
        local p = pos.b[s]
        if p ~= 0 then
            local g = self.glyphs[abs(p)]
            local r = self:rectOf(s)
            local sz = g.black:getSize()
            local gx = x + r.x + floor((sq - sz.w) / 2)
            local gy = y + r.y + floor((sq - sz.h) / 2)
            if p > 0 then
                g.fill:paintTo(bb, gx, gy)
                g.outline:paintTo(bb, gx, gy)
            else
                g.black:paintTo(bb, gx, gy)
            end
        end
    end

    -- selection and legal targets
    if self.selected then
        local r = self:rectOf(self.selected)
        bb:paintBorder(x + r.x, y + r.y, sq, sq, math.max(5, floor(sq * 0.07)), Blitbuffer.COLOR_BLACK, 0)
        for s in pairs(self.targets) do
            local t = self:rectOf(s)
            if pos.b[s] ~= 0 or (abs(pos.b[self.selected]) == 1 and Rules.file_of(s) ~= Rules.file_of(self.selected)) then
                bb:paintBorder(x + t.x + 3, y + t.y + 3, sq - 6, sq - 6, math.max(4, floor(sq * 0.05)), Blitbuffer.COLOR_BLACK, 0)
            else
                bb:paintCircle(x + t.x + floor(sq / 2), y + t.y + floor(sq / 2), floor(sq * 0.14), Blitbuffer.COLOR_BLACK)
            end
        end
    end

    -- frame
    bb:paintBorder(x, y, self.size, self.size, 2, Blitbuffer.COLOR_BLACK, 0)
end

return BoardWidget
