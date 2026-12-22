-- The checkers screen: the board, the status line and the buttons. Play the computer (three levels) or a friend.
local AI = require("kindleos.checkers.ai")
local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local ButtonTable = require("ui/widget/buttontable")
local CenterContainer = require("ui/widget/container/centercontainer")
local ConfirmBox = require("ui/widget/confirmbox")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local Rules = require("kindleos.checkers.rules")
local TextWidget = require("ui/widget/textwidget")
local TitleBar = require("kindleos.uikit").TitleBar -- (with a Back arrow)
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("gettext")

local Screen = Device.screen
local floor = math.floor

local COLOR_DARK = Blitbuffer.Color8(0xB4)
local COLOR_LAST = Blitbuffer.Color8(0x8C)

-- ---------------------------------------------------------------------------------------------
-- the board
-- ---------------------------------------------------------------------------------------------
local Board = InputContainer:extend{ pos = nil, size = 800, flipped = false, selected = nil, targets = nil, last = nil, on_tap = nil }

function Board:init()
    self.sq = floor(self.size / 8)
    self.size = self.sq * 8
    self.dimen = Geom:new{ w = self.size, h = self.size }
    self.targets = self.targets or {}
    self.king_mark = TextWidget:new{ text = "K", face = Font:getFace("cfont", 26), bold = true, fgcolor = Blitbuffer.COLOR_BLACK, padding = 0 }
    self.king_mark_white = TextWidget:new{ text = "K", face = Font:getFace("cfont", 26), bold = true, fgcolor = Blitbuffer.COLOR_WHITE, padding = 0 }
    self.ges_events = { TapBoard = { GestureRange:new{ ges = "tap", range = function() return self.dimen end } } }
end

function Board:getSize() return self.dimen end

function Board:squareAt(col, row)
    if self.flipped then col, row = 7 - col, 7 - row end
    return Rules.square(row, col)
end

function Board:cellOf(s)
    local row, col = Rules.row_of(s), Rules.col_of(s)
    if self.flipped then return 7 - col, 7 - row end
    return col, row
end

function Board:onTapBoard(arg, ges)
    local x, y = ges.pos.x - self.dimen.x, ges.pos.y - self.dimen.y
    if x < 0 or y < 0 or x >= self.size or y >= self.size then return false end
    if self.on_tap then self.on_tap(self:squareAt(floor(x / self.sq), floor(y / self.sq))) end
    return true
end

function Board:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local sq = self.sq
    local last = {}
    for _, s in ipairs(self.last or {}) do last[s] = true end
    for row = 0, 7 do
        for col = 0, 7 do
            local s = self:squareAt(col, row)
            local colour = Blitbuffer.COLOR_WHITE
            if Rules.is_dark(s) then colour = last[s] and COLOR_LAST or COLOR_DARK end
            bb:paintRect(x + col * sq, y + row * sq, sq, sq, colour)
        end
    end
    local r = floor(sq * 0.38)
    for i = 0, 63 do
        local p = self.pos.b[i]
        if p ~= 0 then
            local col, row = self:cellOf(i)
            local cx, cy = x + col * sq + floor(sq / 2), y + row * sq + floor(sq / 2)
            if p > 0 then -- White: white disc with a black ring
                bb:paintCircle(cx, cy, r, Blitbuffer.COLOR_BLACK)
                bb:paintCircle(cx, cy, r - math.max(3, floor(sq * 0.05)), Blitbuffer.COLOR_WHITE)
            else -- Black: black disc with a white inner ring
                bb:paintCircle(cx, cy, r, Blitbuffer.COLOR_BLACK)
                bb:paintCircle(cx, cy, r - math.max(5, floor(sq * 0.09)), Blitbuffer.COLOR_WHITE, math.max(2, floor(sq * 0.03)))
            end
            if math.abs(p) == Rules.KING then
                local mark = p > 0 and self.king_mark or self.king_mark_white
                local ms = mark:getSize()
                mark:paintTo(bb, cx - floor(ms.w / 2), cy - floor(ms.h / 2))
            end
            if i == self.selected then
                bb:paintBorder(x + col * sq + 2, y + row * sq + 2, sq - 4, sq - 4, math.max(4, floor(sq * 0.06)), Blitbuffer.COLOR_BLACK, 0)
            end
        end
    end
    for s in pairs(self.targets) do
        local col, row = self:cellOf(s)
        bb:paintCircle(x + col * sq + floor(sq / 2), y + row * sq + floor(sq / 2), floor(sq * 0.12), Blitbuffer.COLOR_BLACK)
    end
end

-- ---------------------------------------------------------------------------------------------
-- the screen
-- ---------------------------------------------------------------------------------------------
local Checkers = InputContainer:extend{
    name = "kindleos_checkers",
    covers_fullscreen = true,
    mode = nil,   -- "computer" | "two" (nil: ask when the screen opens)
    level = "medium",
    human = 1,    -- 1 = White, -1 = Black (against the computer)
}

local function side_name(side) return side == 1 and _("White") or _("Black") end

function Checkers:init()
    self.pos = Rules.new()
    self.history = {}
    self.busy, self.closed = false, false
    self.flipped = self.mode == "computer" and self.human == -1
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    local pad = Screen:scaleBySize(8)

    self.title_bar = TitleBar:new{
        width = sw, fullscreen = true, title = _("Checkers"), with_bottom_line = true,
        close_callback = function() self:onClose() end, show_parent = self,
    }
    self.status = TextWidget:new{ text = " ", face = Font:getFace("cfont", 26), max_width = sw - 2 * pad }
    local status_h = self.status:getSize().h + 2 * pad
    self.status_box = CenterContainer:new{ dimen = Geom:new{ w = sw, h = status_h }, self.status }
    self.counts = TextWidget:new{ text = " ", face = Font:getFace("smallinfofont", 22), max_width = sw - 2 * pad }
    local counts_h = self.counts:getSize().h + pad
    self.counts_box = CenterContainer:new{ dimen = Geom:new{ w = sw, h = counts_h }, self.counts }
    self.buttons = ButtonTable:new{
        width = sw - 2 * pad,
        buttons = { {
            { text = _("Undo"), callback = function() self:onUndo() end },
            { text = _("New game"), callback = function() self:onNewGame() end },
        } },
        show_parent = self,
    }
    local used = self.title_bar:getSize().h + status_h + counts_h + self.buttons:getSize().h + 2 * pad
    self.board = Board:new{
        pos = self.pos, size = math.min(sw - 2 * pad, sh - used), flipped = self.flipped,
        on_tap = function(s) self:onBoardTap(s) end,
    }
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = sw, height = sh,
        VerticalGroup:new{
            align = "center", self.title_bar, self.status_box,
            CenterContainer:new{ dimen = Geom:new{ w = sw, h = self.board:getSize().h + pad }, self.board },
            self.counts_box, VerticalSpan:new{ width = pad },
            CenterContainer:new{ dimen = Geom:new{ w = sw, h = self.buttons:getSize().h + pad }, self.buttons },
        },
    }
    self:updateTexts()
    require("kindleos.uikit").with_status_swipe(self)
    if self.mode == nil then
        UIManager:nextTick(function() if not self.closed then self:onNewGame() end end)
    else
        UIManager:nextTick(function() self:maybeComputerMove() end)
    end
end

function Checkers:statusText()
    local result = self.pos:result()
    if result == 1 or result == -1 then return side_name(result) .. " " .. _("wins!") end
    if result == 0 then return _("Draw.") end
    if self.mode == "computer" then
        if self.pos.turn == self.human then return _("Your move") .. " (" .. side_name(self.human) .. ")" end
        return _("The computer is thinking...")
    end
    return side_name(self.pos.turn) .. _("'s move")
end

function Checkers:updateTexts()
    self.status:setText(self:statusText())
    local wm, wk = self.pos:count(1)
    local bm, bk = self.pos:count(-1)
    self.counts:setText(string.format(_("White: %d   Black: %d"), wm + wk, bm + bk))
end

function Checkers:refresh()
    self:updateTexts()
    self.board.pos = self.pos
    UIManager:setDirty(self, "ui")
end

function Checkers:clearSelection()
    self.board.selected, self.board.targets = nil, {}
end

function Checkers:mine(s)
    local p = self.pos.b[s]
    return p ~= 0 and (p > 0) == (self.pos.turn > 0)
end

function Checkers:onBoardTap(s)
    if self.busy or self.pos:result() ~= nil then return end
    if self.mode == "computer" and self.pos.turn ~= self.human then return end
    if self.board.targets[s] and self.board.selected then
        local m = self.pos:find_move(self.board.selected, s)
        if m then return self:play(m) end
    end
    self:clearSelection()
    if self:mine(s) then
        local targets, any = {}, false
        for _, m in ipairs(self.pos:legal()) do
            if m.from == s then targets[m.to] = true; any = true end
        end
        if any then self.board.selected, self.board.targets = s, targets end
    end
    self:refresh()
end

function Checkers:play(m)
    self.history[#self.history + 1] = { pos = self.pos, last = self.board.last }
    self.pos = self.pos:apply(m)
    self.board.last = { m.from, m.to }
    self:clearSelection()
    self:refresh()
    if self.pos:result() ~= nil then return end
    self:maybeComputerMove()
end

function Checkers:maybeComputerMove()
    if self.mode ~= "computer" or self.closed or self.busy or self.pos:result() ~= nil or self.pos.turn == self.human then return end
    self.busy = true
    self:refresh()
    UIManager:scheduleIn(0.3, function()
        if self.closed then return end
        local m = AI.best_move(self.pos, self.level)
        self.busy = false
        if m then self:play(m) else self:refresh() end
    end)
end

function Checkers:onUndo()
    if self.busy or #self.history == 0 then return end
    local back = (self.mode == "computer" and #self.history >= 2) and 2 or 1
    if self.mode == "computer" and self.pos.turn == self.human and #self.history >= 2 then back = 2 end
    local entry
    for _ = 1, back do entry = table.remove(self.history) end
    self.pos, self.board.last = entry.pos, entry.last
    self:clearSelection()
    self:refresh()
    self:maybeComputerMove() -- if it is the computer's turn again, let it play
end

function Checkers:start(mode, level, human)
    self.mode, self.level, self.human = mode, level or self.level, human or 1
    self.pos, self.history = Rules.new(), {}
    self.board.flipped = mode == "computer" and self.human == -1
    self.board.last = nil
    self:clearSelection()
    self:refresh()
    self:maybeComputerMove()
end

local LEVEL_NAMES = { easy = _("Easy"), medium = _("Medium"), hard = _("Hard") }

function Checkers:onNewGame()
    if self.busy then return end
    local function pick_side(level)
        local dialog
        local function side(text, who) return { text = text, callback = function() UIManager:close(dialog); self:start("computer", level, who) end } end
        dialog = ButtonDialog:new{ title = _("You play") .. " (" .. LEVEL_NAMES[level] .. ")", buttons = { { side(_("White"), 1), side(_("Black"), -1) } } }
        UIManager:show(dialog)
    end
    local function pick_level()
        local dialog
        local row = {}
        for _, id in ipairs({ "easy", "medium", "hard" }) do
            row[#row + 1] = { text = LEVEL_NAMES[id], callback = function() UIManager:close(dialog); pick_side(id) end }
        end
        dialog = ButtonDialog:new{ title = _("Computer level"), buttons = { row } }
        UIManager:show(dialog)
    end
    local function pick_mode()
        local dialog
        dialog = ButtonDialog:new{
            title = _("New game"),
            buttons = {
                { { text = _("Play the computer"), callback = function() UIManager:close(dialog); pick_level() end } },
                { { text = _("Two players (pass the Kindle)"), callback = function() UIManager:close(dialog); self:start("two") end } },
            },
        }
        UIManager:show(dialog)
    end
    if #self.history > 0 and self.pos:result() == nil then
        UIManager:show(ConfirmBox:new{ text = _("Start a new game? The current game will be lost."), ok_text = _("New game"), ok_callback = pick_mode })
    else
        pick_mode()
    end
end

function Checkers:onClose()
    self.closed = true
    UIManager:close(self)
    UIManager:setDirty("all", "ui")
    return true
end

Checkers.Board = Board
return Checkers
