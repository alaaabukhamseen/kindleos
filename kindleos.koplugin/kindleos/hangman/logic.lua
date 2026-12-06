-- Hangman rules, with no KOReader code (tested without KOReader). Works for English and Arabic words.
local Logic = {}

Logic.MAX_WRONG = 7

Logic.ALPHABET = {
    english = { "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z" },
    arabic = { "ا", "ب", "ت", "ث", "ج", "ح", "خ", "د", "ذ", "ر", "ز", "س", "ش", "ص", "ض", "ط", "ظ", "ع", "غ", "ف", "ق", "ك", "ل", "م", "ن", "ه", "و", "ي", "ة", "ء" },
}

local function chars(s)
    local out = {}
    for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do out[#out + 1] = ch end
    return out
end
Logic.chars = chars

-- Arabic letters that are the same letter for a guess: the hamza forms of alef, and alef maqsura for ya
local SAME = { ["أ"] = "ا", ["إ"] = "ا", ["آ"] = "ا", ["ٱ"] = "ا", ["ى"] = "ي", ["ئ"] = "ء", ["ؤ"] = "و" }

--- The letter as it is guessed: upper case for English, hamza forms folded for Arabic. Diacritics and tatweel give "".
function Logic.normalize(ch)
    if ch:match("^[a-zA-Z]$") then return ch:upper() end
    if ch:byte(1) == 0xD9 and ch:byte(2) >= 0x8B and ch:byte(2) <= 0x92 then return "" end -- tashkeel
    if ch == "ـ" then return "" end
    return SAME[ch] or ch
end

--- A new game for a word (letters and spaces). Returns the game table.
function Logic.new(word, language)
    local letters = {}
    for _, ch in ipairs(chars(word)) do
        if ch == " " then letters[#letters + 1] = { shown = " ", key = " " }
        else
            local key = Logic.normalize(ch)
            if key ~= "" then letters[#letters + 1] = { shown = ch, key = key } end
        end
    end
    return { word = word, language = language or "english", letters = letters, guessed = {}, wrong = 0, wrong_letters = {} }
end

--- Guess a letter. Returns "hit", "miss", "repeat" (already tried) or "invalid" (not a letter on this keyboard / game over).
function Logic.guess(g, ch)
    if Logic.over(g) then return "invalid" end
    local key = Logic.normalize(ch)
    local ok = false
    for _, l in ipairs(Logic.ALPHABET[g.language] or {}) do if l == key then ok = true end end
    if not ok then return "invalid" end
    if g.guessed[key] then return "repeat" end
    g.guessed[key] = true
    for _, l in ipairs(g.letters) do
        if l.key == key then return "hit" end
    end
    g.wrong = g.wrong + 1
    g.wrong_letters[#g.wrong_letters + 1] = key
    return "miss"
end

--- The word as shown: unguessed letters are "_", spaces stay spaces. With reveal = true everything is shown.
function Logic.masked(g, reveal)
    local out = {}
    for _, l in ipairs(g.letters) do
        if l.key == " " or reveal or g.guessed[l.key] then out[#out + 1] = l.shown else out[#out + 1] = "_" end
    end
    return out
end

function Logic.won(g)
    for _, l in ipairs(g.letters) do
        if l.key ~= " " and not g.guessed[l.key] then return false end
    end
    return #g.letters > 0
end

function Logic.lost(g) return g.wrong >= Logic.MAX_WRONG end
function Logic.over(g) return Logic.lost(g) or Logic.won(g) end

local PACK_LANG = { english = "en", arabic = "ar" }

--- Can this word be played? Every letter must be on this language's keyboard (a space is shown, never guessed).
--- "Spider-Man", "café", "R2D2" and "don't" cannot: the hyphen, accent, digit or apostrophe could never be guessed.
function Logic.playable(word, language)
    if type(word) ~= "string" then return false end
    local alphabet = {}
    for _, l in ipairs(Logic.ALPHABET[language] or {}) do alphabet[l] = true end
    local letters = 0
    for _, ch in ipairs(chars(word)) do
        if ch ~= " " then
            local key = Logic.normalize(ch)
            if key ~= "" then
                if not alphabet[key] then return false end
                letters = letters + 1
            end
        end
    end
    return letters > 0
end

--- The website's lists with only the playable words (a category left empty is dropped), or nil when nothing is left.
local function playable_lists(lists, language)
    local out = {}
    for _, cat in ipairs(lists) do
        local words = {}
        for _, w in ipairs(cat.words) do
            if Logic.playable(w, language) then words[#words + 1] = w end
        end
        if #words > 0 then out[#out + 1] = { category = cat.category, words = words } end
    end
    if #out > 0 then return out end
end

--- The words the website sent for this language, or the built-in list. The website's list wins when it exists.
function Logic.lists(language)
    local ok, packs = pcall(require, "kindleos.wordpacks")
    if ok then
        local list = packs.lists("hangman", PACK_LANG[language] or language)
        local usable = list and #list > 0 and playable_lists(list, language)
        if usable then return usable end
    end
    return require("kindleos.hangman.words")[language]
end

--- A random word: { word =, category = }. category_index (optional) picks one list; rng is math.random by default.
function Logic.pick(language, category_index, rng)
    rng = rng or math.random
    local lists = Logic.lists(language)
    local list = lists[category_index or rng(#lists)]
    return { word = list.words[rng(#list.words)], category = list.category }
end

return Logic
