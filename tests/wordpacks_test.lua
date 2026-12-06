package.path = "kindleos.koplugin/?.lua;" .. package.path
-- The words are checked and cached without KOReader: only the little bits it needs are faked here.
package.preload["datastorage"] = function() return { getSettingsDir = function() return "/tmp/kindleos-wordpacks-test" end } end
package.preload["json"] = function() return { encode = function() return "" end, decode = function() return nil end } end
package.preload["libs/libkoreader-lfs"] = function() return { attributes = function() return nil end } end
local W = require("kindleos.wordpacks")

local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then failures = failures + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end

local function doc(packs) return { version = 1, revision = "abc", packs = packs } end
local function good()
    return doc({
        hangman = { en = { { category = "Animals", words = { "cat", "dog" } } } },
        barra = { ar = { { category = "أكلات", words = { "كبسة", "مندي" } } } },
    })
end

-- a good document -----------------------------------------------------------------------------
local ok, packs = W.validate(good())
check("a good set is accepted", ok, true)
check("the category survives", packs.hangman.en[1].category, "Animals")
check("the words survive", table.concat(packs.hangman.en[1].words, ","), "cat,dog")
check("Arabic survives", packs.barra.ar[1].words[1], "كبسة")

-- what a hacked or broken website could send ------------------------------------------------
local function bad(d, why)
    local good_doc, reason = W.validate(d)
    check("refused: " .. why, good_doc, false)
    check("and it says why: " .. why, type(reason), "string")
end
bad(nil, "nothing")
bad("hello", "not a table")
bad({}, "no packs")
bad({ packs = "x" }, "packs is text")
bad({ packs = {} }, "no words at all")
bad(doc({ poker = { en = { { category = "A", words = { "x" } } } } }), "unknown game")
bad(doc({ hangman = { fr = { { category = "A", words = { "x" } } } } }), "unknown language")
bad(doc({ hangman = { en = {} } }), "no categories")
bad(doc({ hangman = { en = { { category = "", words = { "x" } } } } }), "category with no name")
bad(doc({ hangman = { en = { { category = "A", words = {} } } } }), "category with no words")
bad(doc({ hangman = { en = { { category = "A", words = { "", "  " } } } } }), "only empty words")
bad(doc({ hangman = { en = { { category = "A", words = { ("x"):rep(61) } } } } }), "a word that is too long")
bad(doc({ hangman = { en = { { category = ("x"):rep(41), words = { "x" } } } } }), "a category name that is too long")
local many_cats = {}
for i = 1, W.MAX_CATEGORIES + 1 do many_cats[i] = { category = "c" .. i, words = { "x" } } end
bad(doc({ hangman = { en = many_cats } }), "too many categories")
local many_words = {}
for i = 1, W.MAX_WORDS + 1 do many_words[i] = "w" .. i end
bad(doc({ hangman = { en = { { category = "A", words = many_words } } } }), "too many words")
bad(doc({ hangman = { en = { { category = "A", words = { 5, {}, true } } } } }), "words that are not text")

-- tidy-up -------------------------------------------------------------------------------------
local _, tidy = W.validate(doc({ hangman = { en = { { category = "  My   Animals  ", words = { " Cat ", "cat", "DOG", "" } } } } }))
check("spaces inside a name are collapsed", tidy and tidy.hangman.en[1].category, "My Animals")
check("a word is trimmed", tidy and tidy.hangman.en[1].words[1], "Cat")
check("the same word twice counts once", tidy and #tidy.hangman.en[1].words, 2)
check("no empty word is kept", tidy and tidy.hangman.en[1].words[2], "DOG")

-- which words a game gets ---------------------------------------------------------------------
W._doc = nil
check("with nothing saved, hangman uses its built-in words", require("kindleos.hangman.logic").lists("english")[1].category, "Animals")
check("with nothing saved, barra uses its built-in words", require("kindleos.barra.logic").categories("ar")[1].name, "أكلات")
W._doc = { revision = "r1", packs = { hangman = { en = { { category = "Website", words = { "sent" } } } }, barra = { en = { { category = "W", words = { "one", "two" } } } } } }
check("a saved list is used by hangman", require("kindleos.hangman.logic").lists("english")[1].category, "Website")
check("a saved list is used by barra", require("kindleos.barra.logic").categories("en")[1].name, "W")
check("barra can deal from the saved words", require("kindleos.barra.logic").deal(3, 1, function() return 1 end, "en").category, "W")
check("the other language still has the built-in words", require("kindleos.hangman.logic").lists("arabic")[1].category, "حيوانات")
check("hangman can pick from the saved words", require("kindleos.hangman.logic").pick("english", 1, function() return 1 end).word, "sent")
W._doc = nil

-- saving refuses nonsense before it touches the file ------------------------------------------
local saved, why = W.save("not json at all", "r")
check("saving nonsense is refused", saved, false)
check("with a reason", type(why), "string")
check("saving an empty answer is refused", (W.save("", "r")), false)
check("saving something too big is refused", (W.save(("x"):rep(W.MAX_BYTES + 1), "r")), false)

print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
