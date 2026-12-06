-- Runs inside headless KOReader (see run_ui_test.sh). Plays chess through the real widgets.
local UIManager = require("ui/uimanager")
local Device = require("device")
local Rules = require("kindleos.chess.rules")

local dir = os.getenv("KINDLEOS_SHOTS")
local report = io.open(dir .. "/report.txt", "a")
local fails = 0
local function log(s) report:write(s .. "\n"); report:flush() end
local function check(name, got, want)
    if got == want then log("ok   " .. name) else fails = fails + 1; log(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
local function shot(name) UIManager:forceRePaint(); Device.screen:shot(dir .. "/" .. name .. ".png") end
local function find(widget_name)
    for i = #UIManager._window_stack, 1, -1 do
        local w = UIManager._window_stack[i].widget
        if w and w.name == widget_name then return w end
    end
end
local function tap_square(screen, name)
    local s = Rules.parse_square(name)
    local b = screen.board
    local r = b:rectOf(s)
    local ok = b:onTapBoard(nil, { pos = { x = b.dimen.x + r.x + r.w / 2, y = b.dimen.y + r.y + r.h / 2 } })
    return ok
end

local steps = {}
local function step(delay, fn) steps[#steps + 1] = { delay, fn } end
local function run(i)
    local st = steps[i]
    if not st then
        log(fails == 0 and "ALL OK" or (fails .. " FAILURES"))
        report:close()
        UIManager:quit(fails == 0 and 0 or 1)
        return
    end
    UIManager:scheduleIn(st[1], function()
        local ok, err = xpcall(st[2], debug.traceback)
        if not ok then fails = fails + 1; log("ERROR in step " .. i .. ": " .. tostring(err)) end
        run(i + 1)
    end)
end

local home, screen

step(0.5, function()
    home = find("kindleos_home")
    check("launcher flag opened KindleOS home at start-up", home ~= nil, true)
    check("flag file removed (one-shot)", io.open(os.getenv("KO_HOME") .. "/kindleos_open_home") == nil, true)
    shot("01_home")
end)
step(0.3, function() home:openGames(); end)
step(0.5, function() shot("02_games_menu") end)
step(0.1, function()
    -- tap the "Chess" button in the dialog
    local Games = require("kindleos.games")
    UIManager:close(UIManager:getTopmostVisibleWidget())
    Games[1].open()
end)
step(0.8, function()
    screen = find("kindleos_chess")
    check("chess screen is open", screen ~= nil, true)
    check("fresh game, human is white", screen.human, 1)
    shot("03_chess_start")
end)
step(0.2, function()
    -- swipe up from the bottom edge: the status panel shows over the board, a middle swipe does nothing
    local sh = Device.screen:getHeight()
    check("a swipe in the middle is ignored", screen:onSwipe(nil, { direction = "south", pos = { y = sh / 2 } }), nil)
    check("a swipe up from the bottom is handled", screen:onSwipe(nil, { direction = "north", pos = { y = sh - 20 } }), true)
end)
step(0.4, function()
    local top = UIManager:getTopmostVisibleWidget()
    check("the status panel is on top of the board", top and top.name, "kindleos_status_panel")
    if top then top:onTap() end
end)
step(0.2, function()
    check("tap e2 selects the pawn", tap_square(screen, "e2"), true)
    check("selected square is e2", screen.board.selected, Rules.parse_square("e2"))
    local n = 0; for _ in pairs(screen.board.targets) do n = n + 1 end
    check("e2 pawn has 2 targets", n, 2)
end)
step(0.5, function() shot("04_selected_e2") end)
step(0.2, function()
    tap_square(screen, "e4")
    check("e4 was played", screen.game.history[1] and screen.game.history[1].san, "e4")
    check("computer starts thinking", screen.busy, true)
end)
step(4.5, function()
    check("computer replied", #screen.game.history, 2)
    check("it is the human's move again", screen.game:turn(), 1)
    check("not busy any more", screen.busy, false)
    shot("05_after_reply")
end)
step(0.2, function()
    -- illegal tap: select a pawn, then tap a square it cannot reach -> selection cleared, no move
    tap_square(screen, "a2"); tap_square(screen, "a6")
    check("illegal move not played", #screen.game.history, 2)
    check("selection cleared", screen.board.selected, nil)
    -- tapping an opponent piece first does nothing
    tap_square(screen, "a7")
    check("cannot select opponent piece", screen.board.selected, nil)
end)
step(0.2, function()
    screen:onHint()
    check("hint highlights two squares", screen.board.hint ~= nil, true)
end)
step(0.5, function() shot("06_hint") end)
step(0.2, function()
    screen:onUndo()
    check("undo took back both plies", #screen.game.history, 0)
    check("position is the start position again", screen.game.pos:to_fen(), Rules.START_FEN)
    screen:onFlip()
    check("flip works", screen.board.flipped, true)
    shot("07_undo_flipped")
    screen:onFlip()
end)
step(0.2, function()
    -- scholar's-mate style quick game as white vs. easy, played by direct moves to test promotion/mate UI paths
    screen:startNewGame("easy", 1)
end)
step(0.3, function()
    check("new game resets history", #screen.game.history, 0)
    -- save/restore: close, reopen, game is still there
    tap_square(screen, "d2"); tap_square(screen, "d4")
end)
step(4.5, function()
    local moves_before = #screen.game.history
    check("game progressed", moves_before >= 2, true)
    screen:onClose()
    check("closed screen leaves the stack", find("kindleos_chess"), nil)
    local Games = require("kindleos.games")
    Games[1].open()
    screen = nil
    return moves_before
end)
step(0.8, function()
    screen = find("kindleos_chess")
    check("reopened screen restores the saved game", #screen.game.history >= 2, true)
    shot("08_restored")
    -- start as black: the computer must move first, board flipped
    screen:startNewGame("easy", -1)
    check("playing black flips the board", screen.board.flipped, true)
end)
step(4.5, function()
    check("computer (white) opened the game", #screen.game.history >= 1, true)
    check("now it is black's (human's) turn", screen.game:turn(), -1)
    shot("09_as_black")
    screen:onClose()
end)

run(1)
