-- Player names for the party games: type them once (one per line), the Kindle remembers them for the next game.
-- parse() is plain Lua (tested without KOReader); ask() shows the typing box.
local Names = {}

Names.MAX_CHARS = 14

local function chars(s)
    local out = {}
    for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do out[#out + 1] = ch end
    return out
end

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

--- "Player 3" / "لاعب 3"
function Names.default(k, language)
    return (language == "ar" and "لاعب " or "Player ") .. k
end

--- Names from the typed text (separated by new lines or commas, Arabic comma too). Gives exactly `count` names:
--- empty or missing ones become "Player k"; extra ones are ignored; names are cut to 14 letters; a repeated name gets " 2", " 3".
function Names.parse(text, count, language)
    local typed = {}
    for piece in (text or ""):gsub("،", ","):gsub("[\r\n]", ","):gmatch("[^,]+") do
        piece = trim(piece:gsub("[%z\1-\8\11\12\14-\31\127]", ""))
        if piece ~= "" then typed[#typed + 1] = table.concat(chars(piece), "", 1, math.min(#chars(piece), Names.MAX_CHARS)) end
    end
    local out, used = {}, {}
    for k = 1, count do
        local name = typed[k] or Names.default(k, language)
        local base, n = name, 1
        while used[name:lower()] do n = n + 1; name = base .. " " .. n end
        used[name:lower()] = true
        out[k] = name
    end
    return out
end

--- Show the typing box. on_done(names) is called with exactly `count` names.
function Names.ask(count, language, on_done)
    local InputDialog = require("ui/widget/inputdialog")
    local UIManager = require("ui/uimanager")
    local remembered = G_reader_settings:readSetting("kindleos_party_names")
    local prefill = type(remembered) == "table" and table.concat(remembered, "\n") or ""
    local dialog
    -- the typing box opens with the keyboard of the game's language (Arabic or English); the globe key switches
    local Keyboard = require("kindleos.keyboard")
    local previous_layout = Keyboard.use(language == "ar" and "ar" or "en")
    local function done(text)
        Keyboard.restore(previous_layout)
        UIManager:close(dialog)
        local list = {}
        for piece in (text or ""):gsub("،", ","):gsub("[\r\n]", ","):gmatch("[^,]+") do
            if trim(piece) ~= "" then list[#list + 1] = trim(piece) end
        end
        if #list > 0 then G_reader_settings:saveSetting("kindleos_party_names", list) end
        on_done(Names.parse(text, count, language))
    end
    local hint = language == "ar" and "اكتب الأسماء، كل اسم في سطر (أو اتركها فاضية)" or "Type the names, one per line (or leave empty)"
    dialog = InputDialog:new{
        title = language == "ar" and ("\u{200F}أسماء اللاعبين (" .. count .. ")") or string.format("Player names (%d)", count),
        input = prefill, input_hint = hint, allow_newline = true, fullscreen = true,
        buttons = { {
            { text = language == "ar" and "بدون أسماء" or "Use numbers", callback = function() done("") end },
            { text = language == "ar" and "تم" or "Done", callback = function() done(dialog:getInputText()) end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
    return dialog
end

--- The last language chosen for the party games ("ar" or "en"), remembered between games.
function Names.language() return G_reader_settings:readSetting("kindleos_party_language") or "ar" end
function Names.set_language(l) G_reader_settings:saveSetting("kindleos_party_language", l) end

return Names
