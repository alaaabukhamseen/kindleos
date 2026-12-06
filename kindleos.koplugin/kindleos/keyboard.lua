-- Keyboards for typing Arabic. KOReader has an Arabic layout, but only the layouts in the "keyboard_layouts" list get
-- the globe key, and that list normally holds just English. KindleOS adds Arabic to the list (once, never removing anything).
local K = {}

local MAX_LAYOUTS = 4 -- KOReader keeps at most 4

--- Add `layout` (e.g. "ar") to the enabled layouts, keeping the ones already there (English is kept if the list was empty).
--- Returns true when something was added.
function K.enable(layout)
    local list = {}
    local current = G_reader_settings:readSetting("keyboard_layouts")
    if type(current) == "table" then for _, l in ipairs(current) do list[#list + 1] = l end end
    if #list == 0 then list[1] = G_reader_settings:readSetting("keyboard_layout") or "en" end
    for _, l in ipairs(list) do if l == layout then return false end end
    if #list >= MAX_LAYOUTS then return false end
    list[#list + 1] = layout
    G_reader_settings:saveSetting("keyboard_layouts", list)
    G_reader_settings:flush()
    return true
end

--- Done once, when KindleOS opens: Arabic gets added to the keyboard's globe key. If you remove it later it stays removed.
function K.enable_arabic_once()
    if G_reader_settings:isTrue("kindleos_arabic_keyboard_added") then return false end
    G_reader_settings:saveSetting("kindleos_arabic_keyboard_added", true)
    return K.enable("ar")
end

--- Make `layout` the one the keyboard opens with. Returns the previous one, to give back with K.restore().
function K.use(layout)
    K.enable(layout)
    local previous = G_reader_settings:readSetting("keyboard_layout")
    G_reader_settings:saveSetting("keyboard_layout", layout)
    return previous
end

function K.restore(previous)
    if previous then G_reader_settings:saveSetting("keyboard_layout", previous) else G_reader_settings:delSetting("keyboard_layout") end
end

return K
