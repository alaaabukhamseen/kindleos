-- Per-screen refresh settings, against e-ink ghosting. For each screen KindleOS owns:
--   open  = flash the whole screen a moment after it opens
--   every = flash the whole screen after this many updates while you use it (0 = never)
-- The settings live in KOReader's own settings file under "kindleos_refresh".
local Repaint = require("kindleos.repaint")
local _ = require("gettext")

local Refresh = {}

Refresh.SCREENS = {
    { id = "home", name = _("Home screen"), every = 0 },
    { id = "books", name = _("Books (when one opens)"), every = 0, no_every = true },
    { id = "library", name = _("My library"), every = 0 },
    { id = "terminal", name = _("Terminal"), every = 40 },
    { id = "calculator", name = _("Calculator"), every = 0 },
    { id = "units", name = _("Unit converter"), every = 0 },
    { id = "dates", name = _("Days between dates"), every = 0 },
    { id = "wheel", name = _("Spin the wheel"), every = 0 },
    { id = "weather", name = _("Weather"), every = 0 },
    { id = "tv", name = _("TV remote"), every = 0 },
    { id = "ha", name = _("Smart home"), every = 0 },
    { id = "other", name = _("Other screens (Notes, Wallpapers, Connection)"), every = 0, no_every = true },
}
--- The choices for "flash after N updates".
Refresh.EVERY = { 0, 10, 25, 50, 100 }

local counters = {}

local function find(id)
    for __, s in ipairs(Refresh.SCREENS) do if s.id == id then return s end end
end

--- { open = true/false, every = number } for a screen.
function Refresh.get(id)
    local s = find(id)
    local saved = G_reader_settings and G_reader_settings:readSetting("kindleos_refresh")
    local mine = type(saved) == "table" and type(saved[id]) == "table" and saved[id] or {}
    local open = mine.open
    if open == nil then open = true end
    local every = mine.every
    if type(every) ~= "number" or every < 0 then every = s and s.every or 0 end
    return { open = open and true or false, every = every }
end

--- Change one setting: key is "open" (true/false) or "every" (a number).
function Refresh.set(id, key, value)
    if not find(id) or (key ~= "open" and key ~= "every") then return false end
    local saved = G_reader_settings:readSetting("kindleos_refresh")
    if type(saved) ~= "table" then saved = {} end
    saved[id] = type(saved[id]) == "table" and saved[id] or {}
    saved[id][key] = value
    G_reader_settings:saveSetting("kindleos_refresh", saved)
    counters[id] = 0
    return true
end

--- A screen has just opened: flash if that is wanted for this screen.
function Refresh.opened(id, delay)
    counters[id] = 0
    if Refresh.get(id).open then return Repaint.full(delay) end
    -- no flash wanted: still redraw the WHOLE screen (without the flash), or e-ink would only update the corner
    -- around the button that was tapped and keep showing the old screen everywhere else
    Repaint.redraw(delay)
end

--- The screen was updated (a key press, a new line of output): flash after every N of them.
function Refresh.tick(id)
    local every = Refresh.get(id).every
    if every <= 0 then return false end
    counters[id] = (counters[id] or 0) + 1
    if counters[id] >= every then
        counters[id] = 0
        Repaint.full(0.1)
        return true
    end
    return false
end

--- Wrap a function (a tile's action) so the screen flashes after it, if wanted for `id`.
function Refresh.after(id, fn)
    return function(...)
        local a, b, c = fn(...)
        Refresh.opened(id)
        return a, b, c
    end
end

--- One line for the settings list: "Terminal - flash on open, every 40 updates".
function Refresh.summary(id)
    local s, c = find(id), Refresh.get(id)
    local parts = { c.open and _("flash on open") or _("no flash on open") }
    if not (s and s.no_every) then
        parts[#parts + 1] = c.every > 0 and string.format(_("every %d updates"), c.every) or _("no flash while in use")
    end
    return table.concat(parts, ", ")
end

return Refresh
