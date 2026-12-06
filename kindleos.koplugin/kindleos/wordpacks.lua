-- The words Hangman and Barra Alsalfa play with, as sent by the website.
-- The website keeps the lists, so adding words does not need a new KindleOS release: the next sync brings them.
-- Everything here is checked before it is used: a wrong or hacked website cannot make the games read or write
-- anything outside this one small JSON file, and a broken list is ignored (the built-in words are used instead).
local DataStorage = require("datastorage")
local JSON = require("json")
local lfs = require("libs/libkoreader-lfs")

local W = {}

W.MAX_BYTES = 300 * 1024
W.MAX_CATEGORIES = 40
W.MAX_WORDS = 200
W.MAX_WORD = 60
W.MAX_CATEGORY = 40

local GAMES = { hangman = true, barra = true }
local LANGS = { en = true, ar = true }

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

local function clean(v, max)
    if type(v) ~= "string" then return nil end
    local s = trim(v:gsub("%s+", " "))
    if #s == 0 or #s > max then return nil end
    return s
end

local function clean_list(list, name)
    if type(list) ~= "table" then return nil, name .. " is not a list" end
    if #list == 0 then return nil, name .. " has no categories" end
    if #list > W.MAX_CATEGORIES then return nil, name .. " has too many categories" end
    local out = {}
    for i, cat in ipairs(list) do
        if type(cat) ~= "table" then return nil, name .. " has a broken category" end
        local category = clean(cat.category, W.MAX_CATEGORY)
        if not category then return nil, name .. ": a category has no name" end
        if type(cat.words) ~= "table" then return nil, name .. "/" .. category .. " has no words" end
        local words, seen = {}, {}
        for _, raw in ipairs(cat.words) do
            local word = clean(raw, W.MAX_WORD)
            if word then
                local key = word:lower()
                if not seen[key] then
                    seen[key] = true
                    words[#words + 1] = word
                end
            end
        end
        if #words == 0 then return nil, name .. "/" .. category .. " has no usable words" end
        if #words > W.MAX_WORDS then return nil, name .. "/" .. category .. " has too many words" end
        out[i] = { category = category, words = words }
    end
    return out
end

--- Check a decoded document. Returns true, packs or false, reason.
function W.validate(doc)
    if type(doc) ~= "table" then return false, "not a table" end
    if type(doc.packs) ~= "table" then return false, "no lists" end
    local packs, any = {}, false
    for game, by_lang in pairs(doc.packs) do
        if not GAMES[game] then return false, "unknown game " .. tostring(game) end
        if type(by_lang) ~= "table" then return false, "bad list for " .. tostring(game) end
        packs[game] = {}
        for lang, list in pairs(by_lang) do
            if not LANGS[lang] then return false, "unknown language " .. tostring(lang) end
            local checked, why = clean_list(list, game .. "." .. lang)
            if not checked then return false, why end
            packs[game][lang] = checked
            any = true
        end
    end
    if not any then return false, "no words" end
    return true, packs
end

function W.path()
    return DataStorage:getSettingsDir() .. "/kindleos_wordpacks.json"
end

--- The words currently on the Kindle: { revision =, packs = } or nil when there are none (or they are broken).
function W.read()
    if W._doc ~= nil then return W._doc or nil end
    W._doc = false
    local f = io.open(W.path(), "rb")
    if not f then return nil end
    local text = f:read(W.MAX_BYTES + 1)
    f:close()
    if not text or #text == 0 or #text > W.MAX_BYTES then return nil end
    local ok, doc = pcall(JSON.decode, text)
    if not ok or type(doc) ~= "table" then return nil end
    local good, packs = W.validate(doc)
    if not good then return nil end
    local revision = type(doc.revision) == "string" and #doc.revision > 0 and #doc.revision <= 64 and doc.revision or nil
    W._doc = { revision = revision, packs = packs }
    return W._doc
end

function W.revision()
    local doc = W.read()
    return doc and doc.revision or nil
end

--- The list for one game and language ("en" / "ar"), or nil to use the built-in words.
function W.lists(game, lang)
    local doc = W.read()
    local list = doc and doc.packs[game] and doc.packs[game][lang]
    return list
end

--- Replace the words with what the website sent (already downloaded text). Returns true, or false + reason.
--- The file is written next to the old one first and only then swapped in, so a half-written file is never used.
function W.save(text, revision)
    if type(text) ~= "string" or #text == 0 or #text > W.MAX_BYTES then
        return false, "the answer was empty or too big"
    end
    local ok, doc = pcall(JSON.decode, text)
    if not ok or type(doc) ~= "table" then return false, "it was not readable" end
    local good, packs = W.validate(doc)
    if not good then return false, tostring(packs) end
    if type(revision) ~= "string" or #revision == 0 or #revision > 64 then
        revision = type(doc.revision) == "string" and #doc.revision <= 64 and doc.revision or ""
    end
    local tmp = W.path() .. ".part"
    local f = io.open(tmp, "wb")
    if not f then return false, "cannot write on the Kindle" end
    f:write(JSON.encode({ version = 1, revision = revision, packs = packs }))
    f:close()
    local moved, err = os.rename(tmp, W.path()) -- on Linux this replaces the old file in one step
    if not moved then
        os.remove(tmp)
        return false, "cannot save on the Kindle: " .. tostring(err)
    end
    W._doc = nil
    return true
end

--- Forget the saved words (tests, and "go back to the built-in words" if ever needed).
function W.reset()
    W._doc = nil
    if lfs.attributes(W.path(), "mode") == "file" then os.remove(W.path()) end
    return true
end

return W
