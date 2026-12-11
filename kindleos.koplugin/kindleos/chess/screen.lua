-- The chess game screen: header, status line, board, last moves, buttons. Plays against the
-- built-in computer (chess/ai.lua) and remembers the game between sessions.
local AI = require("kindleos.chess.ai")
local BoardWidget = require("kindleos.chess.boardwidget")
local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local ButtonTable = require("ui/widget/buttontable")
local CenterContainer = require("ui/widget/container/centercontainer")
local ConfirmBox = require("ui/widget/confirmbox")
local InfoMessage = require("ui/widget/infomessage")
local DataStorage = require("datastorage")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Game = require("kindleos.chess.game")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local LuaSettings = require("luasettings")
local Rules = require("kindleos.chess.rules")
local TextWidget = require("ui/widget/textwidget")
local TitleBar = require("kindleos.uikit").TitleBar -- (with a Back arrow)
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("gettext")

local Screen = Device.screen

local ChessScreen = InputContainer:extend{
    name = "kindleos_chess",
    covers_fullscreen = true,
    settings_file = nil, -- override in tests
}

local function settings_path(self)
    return self.settings_file or (DataStorage:getSettingsDir() .. "/kindleos_chess.lua")
end

-- ---------------------------------------------------------------------------------------------
-- saving
-- ---------------------------------------------------------------------------------------------
function ChessScreen:save()
    local s = LuaSettings:open(settings_path(self))
    s:saveSetting("game", self.game:to_table())
    s:saveSetting("human", self.human)
    s:saveSetting("level", self.level)
    s:saveSetting("mode", self.mode)
    s:flush()
end

function ChessScreen:load()
    local s = LuaSettings:open(settings_path(self))
    local game = Game.from_table(s:readSetting("game"))
    self.level = s:readSetting("level", "medium")
    if not AI.LEVELS[self.level] then self.level = "medium" end
    local human = s:readSetting("human", 1)
    self.human = (human == -1) and -1 or 1
    self.mode = s:readSetting("mode", "computer") == "two" and "two" or "computer"
    self.game = game or assert(Game.new())
end

-- ---------------------------------------------------------------------------------------------
-- layout
-- ---------------------------------------------------------------------------------------------
--- swipe down from the top (or up from the bottom): date, time, battery, Wi-Fi
function ChessScreen:onSwipe(arg, ges)
    return require("kindleos.statuspanel").maybe_show(ges) or nil
end

function ChessScreen:init()
    self:load()
    self.busy = false
    self.closed = false
    -- computer game: your side at the bottom; two players: the side to move at the bottom
    self.flipped = (self.mode == "two") and (self.game:turn() == -1) or (self.mode ~= "two" and self.human == -1)

    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    local pad = Screen:scaleBySize(8)

    self.title_bar = TitleBar:new{
        width = sw,
        fullscreen = true,
        title = _("Chess"),
        with_bottom_line = true,
        close_callback = function() self:onClose() end,
        show_parent = self,
    }

    self.status = TextWidget:new{
        text = " ",
        face = Font:getFace("cfont", 24),
        max_width = sw - 2 * pad,
    }
    local status_h = self.status:getSize().h + 2 * pad
    self.status_box = CenterContainer:new{ dimen = Geom:new{ w = sw, h = status_h }, self.status }

    self.moves_text = TextWidget:new{
        text = " ",
        face = Font:getFace("smallinfofont", 20),
        max_width = sw - 2 * pad,
    }
    local moves_h = self.moves_text:getSize().h + pad
    self.moves_box = CenterContainer:new{ dimen = Geom:new{ w = sw, h = moves_h }, self.moves_text }

    self.buttons = ButtonTable:new{
        width = sw - 2 * pad,
        buttons = {
            {
                { text = _("Undo"), callback = function() self:onUndo() end },
                { text = _("Hint"), callback = function() self:onHint() end },
                { text = _("Flip"), callback = function() self:onFlip() end },
                { text = _("New game"), callback = function() self:onNewGame() end },
            },
        },
        show_parent = self,
    }
    local buttons_h = self.buttons:getSize().h

    local used = self.title_bar:getSize().h + status_h + moves_h + buttons_h + 2 * pad
    local board_size = math.min(sw - 2 * pad, sh - used)
    self.board = BoardWidget:new{
        game = self.game,
        size = board_size,
        flipped = self.flipped,
        on_tap = function(s) self:onBoardTap(s) end,
    }
    self:syncLast()

    local board_row = CenterContainer:new{ dimen = Geom:new{ w = sw, h = self.board:getSize().h + pad }, self.board }
    local buttons_row = CenterContainer:new{ dimen = Geom:new{ w = sw, h = buttons_h + pad }, self.buttons }

    self.ges_events = { Swipe = { GestureRange:new{ ges = "swipe", range = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() } } } }
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        bordersize = 0,
        padding = 0,
        margin = 0,
        width = sw,
        height = sh,
        VerticalGroup:new{
            align = "center",
            self.title_bar,
            self.status_box,
            board_row,
            self.moves_box,
            buttons_row,
            VerticalSpan:new{ width = pad },
        },
    }

    self:updateTexts()
    -- when a saved game is waiting for the computer's move, let it play
    UIManager:nextTick(function() self:maybeComputerMove() end)
end

-- ---------------------------------------------------------------------------------------------
-- status and move list
-- ---------------------------------------------------------------------------------------------
local function colour_name(colour)
    return colour == 1 and _("White") or _("Black")
end

--- The side whose pieces may be moved by tapping right now.
function ChessScreen:moverColour()
    if self.mode == "two" then return self.game:turn() end
    return self.human
end

function ChessScreen:statusText()
    local g = self.game
    local state, detail = g:status()
    if state == "checkmate" then
        if self.mode == "two" then return string.format(_("Checkmate. %s wins!"), colour_name(detail)) end
        return detail == self.human and _("Checkmate. You win!") or _("Checkmate. Computer wins.")
    elseif state == "stalemate" then
        return _("Draw by stalemate.")
    elseif state == "draw" then
        local why = { fifty = _("Draw: 50 moves without a capture or pawn move."), material = _("Draw: not enough pieces to mate."),
            repetition = _("Draw by repetition.") }
        return why[detail] or _("Draw.")
    end
    local lvl = AI.LEVELS[self.level].name
    if self.busy then return _("Computer is thinking...") end
    local prefix = state == "check" and _("Check! ") or ""
    if self.mode == "two" then return prefix .. string.format(_("%s to move"), colour_name(g:turn())) end
    if g:turn() == self.human then return prefix .. _("Your move") .. " · " .. lvl end
    return prefix .. _("Computer's move")
end

function ChessScreen:movesText()
    local h = self.game.history
    if #h == 0 then return _("No moves yet") end
    local first = math.max(1, #h - 5) -- show the last few moves
    local parts = {}
    for i = first, #h do
        local number = math.floor((i + 1) / 2)
        if i % 2 == 1 then -- white's move
            parts[#parts + 1] = string.format("%d. %s", number, h[i].san)
        elseif i == first then -- starts on black's move: show "12… Nc6"
            parts[#parts + 1] = string.format("%d… %s", number, h[i].san)
        else
            parts[#parts + 1] = h[i].san
        end
    end
    return table.concat(parts, "  ")
end

function ChessScreen:updateTexts()
    self.status:setText(self:statusText())
    self.moves_text:setText(self:movesText())
end

function ChessScreen:syncLast()
    local h = self.game.history
    local m = h[#h] and h[#h].move
    self.board.last = m and { m.from, m.to } or nil
end

function ChessScreen:refresh()
    self:updateTexts()
    self:syncLast()
    UIManager:setDirty(self, "ui")
end

-- ---------------------------------------------------------------------------------------------
-- playing
-- ---------------------------------------------------------------------------------------------
function ChessScreen:clearSelection()
    self.board.selected, self.board.targets, self.board.hint = nil, {}, nil
end

function ChessScreen:select(s)
    self.board.selected = s
    local targets = {}
    for _, m in ipairs(self.game:legal_from(s)) do targets[m.to] = true end
    self.board.targets = targets
    self.board.hint = nil
end

function ChessScreen:onBoardTap(s)
    local me = self:moverColour()
    if self.busy or self.closed or self.game:is_over() or self.game:turn() ~= me then return end
    local b = self.game.pos.b
    local p = b[s]
    local sel = self.board.selected
    if sel then
        if self.board.targets[s] then
            return self:tryMove(sel, s)
        elseif p ~= 0 and p * me > 0 and s ~= sel then
            self:select(s)
        else
            self:clearSelection()
        end
    elseif p ~= 0 and p * me > 0 then
        self:select(s)
    else
        return
    end
    UIManager:setDirty(self, "ui")
end

function ChessScreen:tryMove(from, to)
    if self.game:is_promotion(from, to) then
        local function choose(piece)
            local m = self.game:find(from, to, piece)
            if m then self:playMove(m) end
        end
        local dialog
        local function btn(text, piece)
            return { text = text, callback = function() UIManager:close(dialog); choose(piece) end }
        end
        dialog = ButtonDialog:new{
            title = _("Promote pawn to"),
            buttons = {
                { btn(_("Queen"), Rules.QUEEN), btn(_("Rook"), Rules.ROOK) },
                { btn(_("Bishop"), Rules.BISHOP), btn(_("Knight"), Rules.KNIGHT) },
            },
        }
        UIManager:show(dialog)
        return
    end
    local m = self.game:find(from, to, nil)
    if m then self:playMove(m) end
end

function ChessScreen:playMove(m)
    self.game:play(m)
    self:clearSelection()
    self:save()
    if self.game:is_over() then
        self:refresh()
        self:announceResult()
        return
    end
    self:refresh()
    if self.mode == "two" then
        self:handOver()
    else
        self:maybeComputerMove()
    end
end

--- Two players: after a move, ask to pass the Kindle; the board turns to face the next player.
function ChessScreen:handOver()
    local nxt = self.game:turn()
    local dialog
    local function ready()
        UIManager:close(dialog)
        self.flipped = (nxt == -1)
        self.board.flipped = self.flipped
        self:clearSelection()
        UIManager:setDirty(self, "ui")
    end
    dialog = ButtonDialog:new{
        title = string.format(_("%s's turn.\nHand the Kindle to %s."), colour_name(nxt), colour_name(nxt)),
        title_align = "center",
        dismissable = false,
        buttons = { { { text = string.format(_("%s is ready"), colour_name(nxt)), callback = ready } } },
    }
    self.handover_dialog = dialog
    UIManager:show(dialog)
end

function ChessScreen:announceResult()
    UIManager:show(ConfirmBox:new{
        text = self:statusText() .. "\n\n" .. _("Start a new game?"),
        ok_text = _("New game"),
        cancel_text = _("Close"),
        ok_callback = function() self:onNewGame() end,
    })
end

function ChessScreen:maybeComputerMove()
    if self.mode == "two" then return end
    if self.closed or self.busy or self.game:is_over() or self.game:turn() == self.human then return end
    self.busy = true
    self:refresh()
    -- give the screen a moment to show "thinking" before the search blocks the UI
    UIManager:scheduleIn(0.3, function()
        if self.closed then return end
        local m = AI.choose(self.game.pos, self.level, { keys = self.game:key_counts() })
        self.busy = false
        if self.closed or not m then return end
        local legal = self.game:parse_uci(Rules.uci(m))
        if legal then
            self:playMove(legal)
        else
            self:refresh()
        end
    end)
end

-- ---------------------------------------------------------------------------------------------
-- buttons
-- ---------------------------------------------------------------------------------------------
function ChessScreen:onUndo()
    if self.busy or #self.game.history == 0 then return end
    -- take back the computer's reply as well, so it is the player's move again
    self.game:undo()
    if self.mode == "two" then
        -- one move back, and the board turns to whoever has to move again
        self.flipped = (self.game:turn() == -1)
        self.board.flipped = self.flipped
    elseif self.game:turn() ~= self.human and #self.game.history > 0 then
        self.game:undo()
    end
    self.board.game = self.game
    self:clearSelection()
    self:save()
    self:refresh()
    self:maybeComputerMove()
end

function ChessScreen:onHint()
    if self.mode == "two" then
        UIManager:show(InfoMessage:new{ text = _("Hints are off in two-player games."), timeout = 2 })
        return
    end
    if self.busy or self.game:is_over() or self.game:turn() ~= self.human then return end
    local m = AI.choose(self.game.pos, "medium", { time = 1.5 })
    if not m then return end
    self.board.selected, self.board.targets = nil, {}
    self.board.hint = { m.from, m.to }
    self.status:setText(_("Hint: ") .. self.game:san(m))
    UIManager:setDirty(self, "ui")
end

function ChessScreen:onFlip()
    self.flipped = not self.flipped
    self.board.flipped = self.flipped
    UIManager:setDirty(self, "ui")
end

function ChessScreen:startTwoPlayerGame()
    self.mode = "two"
    self.human = 1
    self.game = assert(Game.new())
    self.board.game = self.game
    self.flipped = false
    self.board.flipped = false
    self:clearSelection()
    self.board.last = nil
    self:save()
    self:refresh()
end

function ChessScreen:startNewGame(level, colour)
    self.mode = "computer"
    self.level = level
    self.human = colour
    self.game = assert(Game.new())
    self.board.game = self.game
    self.flipped = colour == -1
    self.board.flipped = self.flipped
    self:clearSelection()
    self.board.last = nil
    self:save()
    self:refresh()
    self:maybeComputerMove()
end

function ChessScreen:onNewGame()
    if self.busy then return end
    local function pick_side(level)
        local dialog
        local function side(text, colour)
            return { text = text, callback = function() UIManager:close(dialog); self:startNewGame(level, colour) end }
        end
        dialog = ButtonDialog:new{
            title = _("You play") .. " (" .. AI.LEVELS[level].name .. ")",
            buttons = { { side(_("White"), 1), side(_("Black"), -1) } },
        }
        UIManager:show(dialog)
    end
    local function pick_level()
        local dialog
        local row = {}
        for _, id in ipairs(AI.LEVEL_ORDER) do
            local name = AI.LEVELS[id].name
            row[#row + 1] = { text = (id == self.level and "● " or "") .. name, callback = function() UIManager:close(dialog); pick_side(id) end }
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
                { { text = _("Two players (pass the Kindle)"), callback = function() UIManager:close(dialog); self:startTwoPlayerGame() end } },
            },
        }
        UIManager:show(dialog)
    end
    if #self.game.history > 0 and not self.game:is_over() then
        UIManager:show(ConfirmBox:new{
            text = _("Start a new game? The current game will be lost."),
            ok_text = _("New game"),
            ok_callback = pick_mode,
        })
    else
        pick_mode()
    end
end

function ChessScreen:onClose()
    self.closed = true
    self:save()
    UIManager:close(self)
    UIManager:setDirty("all", "ui")
    return true
end

return ChessScreen
