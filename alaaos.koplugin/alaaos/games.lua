-- Games shown in Alaa OS > Games. To add a game: create a module that can open a screen, then add one
-- entry here. `open` is only called when the player taps the game, so a game costs nothing until used.
local UIManager = require("ui/uimanager")
local _ = require("gettext")

return {
    {
        id = "chess",
        name = _("Chess"),
        open = function()
            local ChessScreen = require("alaaos.chess.screen")
            UIManager:show(ChessScreen:new{})
        end,
    },
}
