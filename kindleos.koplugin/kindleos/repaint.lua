-- A full-screen flash repaint a moment after something opens (a book, the terminal, the library, ...): it clears the
-- ghost of the previous screen that e-ink leaves behind. Games and the terminal's typing do not use it while they run.
local UIManager = require("ui/uimanager")

local Repaint = {}

local function fire() UIManager:setDirty("all", "full") end

--- Flash-repaint the whole screen after `delay` seconds (the new screen is drawn first). Calling it again before
--- that only restarts the wait: one flash, not several.
function Repaint.full(delay)
    UIManager:unschedule(fire)
    UIManager:scheduleIn(delay or 0.25, fire)
end

--- Redraw the whole screen without the flash (for screens whose flash is switched off).
local function redraw() UIManager:setDirty("all", "ui") end
function Repaint.redraw(delay)
    UIManager:unschedule(redraw)
    UIManager:scheduleIn(delay or 0.05, redraw)
end

--- Wrap a function (a tile's action) so the screen is repainted after it ran.
function Repaint.after(fn)
    return function(...)
        local a, b, c = fn(...)
        Repaint.full()
        return a, b, c
    end
end

return Repaint
