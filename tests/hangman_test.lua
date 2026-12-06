package.path = "kindleos.koplugin/?.lua;" .. package.path
local L = require("kindleos.hangman.logic")
local Words = require("kindleos.hangman.words")
local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then failures = failures + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end

-- every word is playable: only letters from its keyboard, no repeats of a word within a list
for _, lang in ipairs({ "english", "arabic" }) do
    local on_keyboard = {}
    for _, l in ipairs(L.ALPHABET[lang]) do on_keyboard[l] = true end
    for _, list in ipairs(Words[lang]) do
        check(lang .. " " .. list.category .. ": has enough words", #list.words >= 10, true)
        local seen = {}
        for _, word in ipairs(list.words) do
            check(lang .. ": no duplicate " .. word, seen[word], nil)
            seen[word] = true
            for _, ch in ipairs(L.chars(word)) do
                local key = L.normalize(ch)
                if ch ~= " " then check(lang .. ": '" .. word .. "' letter '" .. ch .. "' is on the keyboard", on_keyboard[key], true) end
            end
        end
    end
end

-- English game
local g = L.new("Hello", "english")
check("masked at the start", table.concat(L.masked(g), ""), "_____")
check("a hit", L.guess(g, "l"), "hit")
check("both l are shown", table.concat(L.masked(g), ""), "__ll_")
check("the same letter again", L.guess(g, "L"), "repeat")
check("a miss", L.guess(g, "z"), "miss")
check("one wrong", g.wrong, 1)
check("not a letter", L.guess(g, "5"), "invalid")
check("an Arabic letter on an English keyboard", L.guess(g, "ب"), "invalid")
for _, c in ipairs({ "h", "e", "o" }) do L.guess(g, c) end
check("won", L.won(g), true)
check("the original capital is kept when shown", table.concat(L.masked(g), ""), "Hello")
check("no guesses after the game is over", L.guess(g, "q"), "invalid")
-- losing
local lose = L.new("cat", "english")
for _, c in ipairs({ "x", "y", "z", "q", "w", "v", "u" }) do L.guess(lose, c) end
check("seven wrong letters lose", L.lost(lose), true)
check("the word can be revealed", table.concat(L.masked(lose, true), ""), "cat")
check("wrong letters are listed", table.concat(lose.wrong_letters, ""), "XYZQWVU")
-- spaces
local sp = L.new("ice cream", "english")
check("spaces are shown from the start", table.concat(L.masked(sp), ""), "___ _____")
for _, c in ipairs({ "i", "c", "e", "r", "a", "m" }) do L.guess(sp, c) end
check("a phrase is won without guessing the space", L.won(sp), true)

-- Arabic
local a = L.new("أسد", "arabic")
check("arabic masked", #L.masked(a), 3)
check("a guess of bare alef finds the hamza alef", L.guess(a, "ا"), "hit")
check("and shows the real letter", L.masked(a)[1], "أ")
check("hamza alef is the same guess", L.guess(a, "أ"), "repeat")
check("alef with madda counts as alef too", L.normalize("آ"), "ا")
check("alef maqsura counts as ya", L.normalize("ى"), "ي")
check("diacritics are ignored", L.normalize("َ"), "")
check("a word with diacritics plays like one without", #L.new("كَتَبَ", "arabic").letters, 3)
check("an English letter on the Arabic keyboard", L.guess(a, "a"), "invalid")
L.guess(a, "س"); L.guess(a, "د")
check("arabic won", L.won(a), true)
check("teh marbuta is its own letter", L.guess(L.new("سلحفاة", "arabic"), "ة"), "hit")
check("an empty word is never 'won'", L.won(L.new("", "english")), false)

-- picking
local fixed = function(n) return n and 1 or 0.5 end
local pick = L.pick("english", 2, function(n) return 1 end)
check("pick from a chosen category", pick.category, "Food")
local any = L.pick("arabic", nil, function(n) return 1 end)
check("pick any category (arabic)", any.category, Words.arabic[1].category)
check("a picked word is from the list", any.word, Words.arabic[1].words[1])

-- website words: only words that can be won are kept
check("plain English word is playable", L.playable("elephant", "english"), true)
check("a phrase with a space is playable", L.playable("ice cream", "english"), true)
check("a hyphen cannot be guessed", L.playable("Spider-Man", "english"), false)
check("an accent cannot be guessed", L.playable("café", "english"), false)
check("a digit cannot be guessed", L.playable("R2D2", "english"), false)
check("an apostrophe cannot be guessed", L.playable("don't", "english"), false)
check("an Arabic word on the English keyboard is not playable", L.playable("جمل", "english"), false)
check("Arabic word is playable", L.playable("جمل", "arabic"), true)
check("Arabic hamza and diacritics are playable", L.playable("أَسَد", "arabic"), true)
check("an English word on the Arabic keyboard is not playable", L.playable("cat", "arabic"), false)
check("an empty word is not playable", L.playable("", "english"), false)
check("only spaces is not playable", L.playable("   ", "english"), false)
package.loaded["kindleos.wordpacks"] = { lists = function(game, lang)
    if game == "hangman" and lang == "en" then
        return { { category = "Mixed", words = { "cat", "Spider-Man", "R2D2", "dog" } }, { category = "Bad", words = { "x-y", "3D" } } }
    end
end }
local web = L.lists("english")
check("the website's list is used", web[1].category, "Mixed")
check("unplayable words are dropped", table.concat(web[1].words, ","), "cat,dog")
check("a category with nothing playable is dropped", #web, 1)
package.loaded["kindleos.wordpacks"] = { lists = function() return { { category = "Bad", words = { "x-y" } } } end }
check("when nothing is playable the built-in words are used", L.lists("english")[1].category, Words.english[1].category)
package.loaded["kindleos.wordpacks"] = nil

print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
