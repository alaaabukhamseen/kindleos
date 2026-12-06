-- Small helpers for the tools screens.
local ButtonTable = require("ui/widget/buttontable")

local UI = {}

local overhead
--- How many pixels KOReader adds around a button of a given `height` (padding and the separator line).
--- Measured once, so rows can be sized to fill the screen exactly.
function UI.row_overhead()
    if not overhead then
        local probe = ButtonTable:new{ width = 400, buttons = { { { text = "x", height = 40, callback = function() end } } } }
        overhead = probe:getSize().h - 40
    end
    return overhead
end

return UI
