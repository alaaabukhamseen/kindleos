-- Games shown in KindleOS > Games. To add a game: create a module that can open a screen, then add one
-- entry here. `open` is only called when the player taps the game, so a game costs nothing until used.
local UIManager = require("ui/uimanager")
local _ = require("gettext")

return {
    {
        id = "chess",
        name = _("Chess"),
        open = function()
            local ChessScreen = require("kindleos.chess.screen")
            UIManager:show(ChessScreen:new{})
        end,
    },
    {
        id = "checkers",
        name = _("Checkers"),
        open = function()
            UIManager:show(require("kindleos.checkers.screen"):new{})
        end,
    },
    {
        id = "hangman",
        name = _("Hangman"),
        open = function()
            UIManager:show(require("kindleos.hangman.screen"):new{})
        end,
    },
    {
        id = "barra",
        name = "برا السالفة",
        open = function()
            require("kindleos.barra.screen").start()
        end,
    },
    {
        id = "mafia",
        name = _("Mafia"),
        open = function()
            require("kindleos.mafia.screen").start()
        end,
    },
}
