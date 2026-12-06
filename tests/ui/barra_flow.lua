local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local PartyUI = require("kindleos.partyui")
local Barra = require("kindleos.barra.screen")
local Logic = require("kindleos.barra.logic")
local Games = require("kindleos.games")
local game

local function page() return PartyUI.current() end
local function click(i) page().buttons[i].callback() end
local function body() return page().body end
local function has(s) return body():find(s, 1, true) ~= nil end
local function button_with(text)
    for i, b in ipairs(page().buttons) do if b.text:find(text, 1, true) then return i end end
end
local function only(n, fn) for _ = 1, n do H.step(0.25, fn) end end

H.step(0.5, function()
    H.dismiss_popups()
    G_reader_settings:delSetting("kindleos_party_names")
    local old = H.find("kindleos_home"); if old then UIManager:close(old) end
    -- the typing box for Arabic names opens with the Arabic keyboard, and gives the old layout back afterwards
    G_reader_settings:saveSetting("keyboard_layout", "en")
    G_reader_settings:saveSetting("keyboard_layouts", { "en" })
    local dlg = require("kindleos.partynames").ask(3, "ar", function(names) H.names_ar = names end)
    H.check("Arabic names: the Arabic keyboard is chosen", G_reader_settings:readSetting("keyboard_layout"), "ar")
    H.check("Arabic is in the globe key's list", (function() for _, l in ipairs(G_reader_settings:readSetting("keyboard_layouts")) do if l == "ar" then return true end end end)(), true)
    H.check("English stays in the list", G_reader_settings:readSetting("keyboard_layouts")[1], "en")
    dlg:setInputText("ريان\nسارة")
    H.shot("119_names_arabic")
    dlg.buttons[1][2].callback()
    H.check("the layout is given back after the names", G_reader_settings:readSetting("keyboard_layout"), "en")
    H.check("Arabic names were typed", H.names_ar[1] .. "|" .. H.names_ar[2] .. "|" .. H.names_ar[3], "ريان|سارة|لاعب 3")
    for _, g in ipairs(Games) do if g.id == "barra" then g.open() end end
end)
H.step(0.4, function()
    H.check("it asks for the language first", has("Language"), true)
    H.check("Arabic and English", #page().buttons, 2)
    H.shot("120_barra_language")
    click(2) -- English
end)
H.step(0.4, function()
    H.check("then how many players (in English)", has("How many players"), true)
    H.check("with buttons 3 to 10", #page().buttons, 8)
    click(1) -- 3 players
end)
H.step(0.6, function()
    local top = UIManager:getTopmostVisibleWidget()
    H.check("it asks for the names", tostring(top.title), "Player names (3)")
    H.shot("121_barra_names")
    top:setInputText("Rayan\nSara\nOmar")
    top.buttons[1][2].callback() -- Done
end)
H.step(0.4, function()
    H.check("the topic page comes next", has("Choose the topic"), true)
    H.check("the typed names are remembered", G_reader_settings:readSetting("kindleos_party_names")[1], "Rayan")
    page():leave()
    -- a fixed English round: Rayan is outside, topic 1 (Food), word "pizza"
    game = Barra.start{ language = "en", players = 4, names = { "Rayan", "Sara", "Omar", "Lina" }, category_index = 1, rng = function(n) return 1 end }
end)
H.step(0.3, function()
    H.check("the Kindle is passed to Rayan by name", has("RAYAN"), true)
    H.check("the word is not on the pass page", has("pizza"), false)
    H.shot("122_barra_pass")
    click(1)
end)
H.step(0.3, function()
    H.check("the outsider is told he is outside", has("OUTSIDE"), true)
    H.check("and does not see the word", has("pizza"), false)
    H.check("but sees the topic", has("Food"), true)
    H.shot("123_barra_outside")
    click(1)
end)
H.step(0.3, function() H.check("next: Sara", has("SARA"), true); click(1) end)
H.step(0.3, function()
    H.check("Sara sees the word", has("pizza"), true)
    H.check("and is not told she is outside", has("OUTSIDE"), false)
    click(1); click(1)
end)
H.step(0.3, function() H.check("Omar sees the word", has("pizza"), true); click(1); click(1) end)
H.step(0.3, function() H.check("Lina sees the word", has("pizza"), true); click(1) end)
H.step(0.3, function()
    H.check("then the discussion", has("hint"), true)
    click(1)
end)
H.step(0.3, function() H.check("voting: give it to Rayan", has("Give the Kindle to Rayan"), true); click(1) end)
H.step(0.3, function()
    H.check("Rayan cannot vote for himself", button_with("Rayan"), nil)
    H.check("the others are listed by name", button_with("Sara") ~= nil and button_with("Lina") ~= nil, true)
    H.shot("124_barra_vote")
    click(button_with("Sara"))
end)
for p = 2, 4 do
    H.step(0.25, function() click(1) end)                       -- "I am <name> - vote"
    H.step(0.25, function() click(button_with("Rayan")) end)    -- the others vote for Rayan
end
H.step(0.3, function()
    H.check("the results use names and counts", has("Rayan: 3"), true)
    H.check("and name the top suspect", has("Most votes: Rayan"), true)
    click(1)
end)
H.step(0.3, function()
    H.check("he was caught", has("Caught! The outsider is Rayan"), true)
    H.check("and must pick the word", has("must now pick the word"), true)
    H.check("the right word is still hidden", has("pizza"), false)
    H.shot("125_barra_caught")
    click(1)
end)
H.step(0.3, function()
    H.check("he chooses from 8 words", #page().buttons, 8)
    H.check("the real word is one of them", button_with("pizza") ~= nil, true)
    H.shot("126_barra_choose")
    -- pick a wrong one
    for i, b in ipairs(page().buttons) do if b.text ~= "pizza" then click(i) break end end
end)
H.step(0.3, function()
    H.check("caught and wrong: the others win", has("The others win"), true)
    H.check("the word is revealed now", has("The word was: pizza"), true)
    H.check("each other player got a point", game.scores[1] == 0 and game.scores[2] == 1 and game.scores[3] == 1 and game.scores[4] == 1, true)
    H.check("scores are shown by name", has("Sara: 1 point"), true)
    H.shot("127_barra_scores")
    click(1)
end)
H.step(0.3, function()
    H.check("a new round asks for the topic again", has("Choose the topic"), true)
    PartyUI.close()
    -- Arabic with names: not caught, right word
    game = Barra.start{ language = "ar", players = 3, names = { "ريان", "سارة", "الجوهرة" }, category_index = 1, rng = function(n) return 1 end }
end)
H.step(0.3, function()
    H.check("Arabic: give it to Rayan by name", has("اعطي الجوال لريان"), true)
    H.shot("128_barra_ar_pass")
    click(1)
end)
H.step(0.3, function() H.check("the outsider card in Arabic", has("أنت برا السالفة"), true); click(1) end)
H.step(0.3, function() H.check("next: Sara", has("لسارة"), true); click(1) end)
H.step(0.3, function() H.check("Sara sees the word", has("كبسة"), true); click(1) end)
H.step(0.3, function() H.check("names starting with ال: للجوهرة", has("للجوهرة"), true); click(1) end)
H.step(0.3, function() H.check("Al-Jawhara sees the word", has("كبسة"), true); click(1) end)
H.step(0.3, function() click(1) end) -- start voting
H.step(0.3, function() click(1) end) -- I am Rayan - vote
H.step(0.3, function() click(button_with("سارة")) end)       -- Rayan votes Sara
H.step(0.3, function() click(1) end)
H.step(0.3, function() click(button_with("الجوهرة")) end)    -- Sara votes Al-Jawhara
H.step(0.3, function() click(1) end)
H.step(0.3, function() click(button_with("سارة")) end)       -- Al-Jawhara votes Sara
H.step(0.3, function()
    H.check("Arabic results", has("سارة: 2"), true)
    click(1)
end)
H.step(0.3, function()
    H.check("not caught, in Arabic", has("ما انكشف"), true)
    H.check("the outsider still has to choose", has("لازم يختار الكلمة"), true)
    click(1)
end)
H.step(0.3, function()
    H.check("Arabic choices", #page().buttons, 8)
    H.shot("129_barra_ar_choose")
    click(button_with("كبسة"))
end)
H.step(0.3, function()
    H.check("not caught but right: the outsider wins", has("فاز برا السالفة"), true)
    H.check("the outsider got 2 points", game.scores[1] == 2 and game.scores[2] == 0 and game.scores[3] == 0, true)
    H.shot("130_barra_ar_scores")
    PartyUI.close()
end)
-- the website allows many topics: they come in pages of 8, nothing runs off the screen
H.step(0.3, function()
    local many = {}
    for i = 1, 20 do many[i] = { category = "Topic " .. i, words = { "w" .. i .. "a", "w" .. i .. "b" } } end
    package.loaded["kindleos.wordpacks"] = { lists = function(game, lang) if game == "barra" and lang == "en" then return many end end }
    local g = Barra.start{ language = "en", players = 4, names = { "A", "B", "C", "D" } }
    g:askCategory()
end)
H.step(0.3, function()
    H.check("page 1 has Random, 8 topics and More", #page().buttons, 10)
    H.check("page 1 starts with Random", page().buttons[1].text, "Random")
    H.check("page 1 has no Previous", button_with("Previous"), nil)
    click(#page().buttons) -- More topics
end)
H.step(0.3, function()
    H.check("page 2 shows topic 9 first", page().buttons[1].text, "Topic 9")
    H.check("page 2 has 8 topics, Previous and More", #page().buttons, 10)
    click(#page().buttons)
end)
H.step(0.3, function()
    H.check("page 3 shows the last 4 topics", page().buttons[1].text .. ".." .. page().buttons[4].text, "Topic 17..Topic 20")
    H.check("page 3 has no More", button_with("More"), nil)
    H.check("page 3 has Previous", button_with("Previous") ~= nil, true)
    click(1) -- Topic 17
end)
H.step(0.3, function()
    package.loaded["kindleos.wordpacks"] = nil
    H.check("choosing a topic on a later page deals that topic", has("Give the Kindle to"), true)
    PartyUI.close()
end)
H.run()
