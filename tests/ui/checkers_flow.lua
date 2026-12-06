local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local Screen = require("kindleos.checkers.screen")
local Rules = require("kindleos.checkers.rules")
local Games = require("kindleos.games")
local sq = Rules.square
local screen

local function tap(s)
    local b = screen.board
    local col, row = b:cellOf(s)
    return b:onTapBoard(nil, { pos = { x = b.dimen.x + col * b.sq + b.sq / 2, y = b.dimen.y + row * b.sq + b.sq / 2 } })
end

H.step(0.5, function()
    H.dismiss_popups()
    local old = H.find("kindleos_home"); if old then UIManager:close(old) end
    local names = {}
    for _, g in ipairs(Games) do names[#names + 1] = g.id end
    H.check("checkers is in the games list", table.concat(names, ","):find("checkers", 1, true) ~= nil, true)
    for _, g in ipairs(Games) do if g.id == "checkers" then g.open() end end
end)
H.step(0.6, function()
    screen = H.find("kindleos_checkers")
    H.check("the checkers screen opens", screen ~= nil, true)
    local top = UIManager:getTopmostVisibleWidget()
    H.check("it asks how to play first", top and top.title, "New game")
    H.shot("100_checkers_new_game")
    UIManager:close(top)
    screen:start("two")
end)
H.step(0.4, function()
    H.check("a fresh game: 12 pieces each", screen.counts.text, "White: 12   Black: 12")
    H.check("White starts", screen.status.text, "White's move")
    H.shot("101_checkers_start")
    -- a piece with no moves cannot be selected
    tap(sq(7, 0))
    H.check("a blocked piece is not selected", screen.board.selected, nil)
    -- tapping the other side's piece does nothing
    tap(sq(2, 1))
    H.check("the other side's piece cannot be picked", screen.board.selected, nil)
    -- select a movable man and look at its targets
    tap(sq(5, 0))
    H.check("tapping a movable man selects it", screen.board.selected, sq(5, 0))
    local n = 0 for _ in pairs(screen.board.targets) do n = n + 1 end
    H.check("it shows where it can go", n, 1)
    H.shot("102_checkers_selected")
    tap(sq(4, 1))
    H.check("the move was played", screen.pos.b[sq(4, 1)], Rules.MAN)
    H.check("it is Black's turn", screen.status.text, "Black's move")
    -- an illegal target does nothing
    tap(sq(2, 3)); tap(sq(5, 4))
    H.check("an illegal destination is ignored", #screen.history, 1)
    screen:clearSelection()
    tap(sq(2, 1)); tap(sq(3, 0))
    H.check("Black moved", screen.pos.b[sq(3, 0)], -Rules.MAN)
    H.check("two moves in the history", #screen.history, 2)
end)
H.step(0.2, function()
    -- undo takes back one move in a two-player game
    screen:onUndo()
    H.check("undo takes back one move", #screen.history, 1)
    H.check("and it is Black's turn again", screen.pos.turn, -1)
    -- play a capture: set up a position through the real rules and tap it
    screen.pos = Rules.from_rows({ "........", "........", "........", "...b....", "..w.....", "........", "........", "........" }, 1)
    screen.board.pos = screen.pos
    screen:refresh()
    tap(sq(4, 2))
    H.check("the jumping man is selectable", screen.board.selected, sq(4, 2))
    H.check("the only target is the landing square", screen.board.targets[sq(2, 4)], true)
    tap(sq(2, 4))
    H.check("the jump was played and the man is gone", screen.pos.b[sq(3, 3)], 0)
    H.check("White wins when Black has no pieces left", screen.status.text, "White wins!")
    H.shot("103_checkers_win")
end)
H.step(0.2, function()
    UIManager:close(screen)
    -- against the computer
    screen = Screen:new{ mode = "computer", level = "easy", human = 1 }
    UIManager:show(screen)
end)
H.step(0.5, function()
    H.check("you play first as White", screen.status.text, "Your move (White)")
    tap(sq(5, 2)); tap(sq(4, 3))
    H.check("your move was played", screen.pos.b[sq(4, 3)], Rules.MAN)
    H.check("the computer is thinking", screen.status.text, "The computer is thinking...")
    H.check("taps are ignored while it thinks", (function() tap(sq(5, 4)); return screen.board.selected end)(), nil)
end)
H.step(2.0, function()
    H.check("the computer answered", #screen.history, 2)
    H.check("and it is your move again", screen.pos.turn, 1)
    H.shot("104_checkers_vs_computer")
    -- undo takes back both the computer's move and yours
    screen:onUndo()
    H.check("undo takes back both moves against the computer", #screen.history, 0)
    UIManager:close(screen)
    -- playing Black: the board is turned and the computer opens
    screen = Screen:new{ mode = "computer", level = "easy", human = -1 }
    UIManager:show(screen)
end)
H.step(2.0, function()
    H.check("the board faces Black", screen.board.flipped, true)
    H.check("the computer (White) has opened", #screen.history, 1)
    H.check("it is Black's (your) move", screen.status.text, "Your move (Black)")
    H.shot("105_checkers_as_black")
    screen:onClose()
    H.check("closing removes the screen", H.find("kindleos_checkers"), nil)
end)
H.run()
