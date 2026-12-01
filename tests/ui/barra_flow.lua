local H = dofile(os.getenv("ALAAOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local PartyUI = require("alaaos.partyui")
local Barra = require("alaaos.barra.screen")
local Logic = require("alaaos.barra.logic")
local Games = require("alaaos.games")
local game

local function page() return PartyUI.current() end
local function click(i) page().buttons[i].callback() end
local function body() return page().body end
local function has(s) return body():find(s, 1, true) ~= nil end

H.step(0.5, function()
    H.dismiss_popups()
    local old = H.find("alaaos_home"); if old then UIManager:close(old) end
    local ids = {}
    for _, g in ipairs(Games) do ids[#ids + 1] = g.id end
    H.check("the game is in the list", table.concat(ids, ","):find("barra", 1, true) ~= nil, true)
    for _, g in ipairs(Games) do if g.id == "barra" then g.open() end end
end)
H.step(0.5, function()
    H.check("it asks how many players", has("كم لاعب"), true)
    H.check("with buttons 3 to 10", #page().buttons, 8)
    H.shot("120_barra_players")
    click(2) -- 4 players
end)
H.step(0.4, function()
    H.check("then the category", has("اختر الموضوع"), true)
    H.check("random plus every category", #page().buttons, 1 + #Logic.CATEGORIES)
    H.shot("121_barra_category")
    page():leave() -- leaving works (and calls nothing)
    H.check("the page is gone after leaving", PartyUI.current(), nil)
    -- a fixed round: first category, player 1 is outside
    game = Barra.start{ players = 4, category_index = 1, rng = function(n) return 1 end }
end)
H.step(0.4, function()
    H.check("the Kindle is passed to player 1 first", has("للاعب 1"), true)
    H.check("the word is NOT on the pass page", has(game.round.word), false)
    H.shot("122_barra_pass")
    click(1)
end)
H.step(0.4, function()
    H.check("the outsider is told he is outside", has("أنت برا السالفة"), true)
    H.check("the outsider does not see the word", has(game.round.word), false)
    H.check("but sees the category", has(game.round.category), true)
    H.shot("123_barra_outside")
    click(1)
end)
H.step(0.4, function()
    H.check("player 2 is next", has("للاعب 2"), true)
    click(1)
end)
H.step(0.4, function()
    H.check("player 2 sees the word", has(game.round.word), true)
    H.check("and is not told he is outside", has("أنت برا السالفة"), false)
    H.shot("124_barra_word")
    click(1); click(1) -- hide, pass to 3, show
end)
H.step(0.4, function() H.check("player 3 sees the word", has(game.round.word), true); click(1); click(1) end)
H.step(0.4, function() H.check("player 4 sees the word", has(game.round.word), true); click(1) end)
H.step(0.4, function()
    H.check("after the last player the discussion starts", has("بدون ما يقولها"), true)
    H.shot("125_barra_discuss")
    click(1) -- start voting
end)
H.step(0.4, function()
    H.check("voting starts with player 1", has("للاعب 1"), true)
    click(1)
end)
H.step(0.4, function()
    H.check("player 1 cannot vote for himself", #page().buttons, 3)
    H.check("no 'player 1' button among them", (function() for _, b in ipairs(page().buttons) do if b.text:find("لاعب 1", 1, true) then return true end end return false end)(), false)
    H.shot("126_barra_vote")
    click(1) -- votes player 2 (wrongly)
    -- players 2, 3, 4 each vote for player 1: their buttons are 1 (player 1), ...
end)
for _ = 2, 4 do
    H.step(0.3, function() click(1) end) -- "I am player p - vote"
    H.step(0.3, function() click(1) end) -- the first button is player 1 for players 2, 3, 4
end
H.step(0.4, function()
    H.check("the results show the counts", has("لاعب 1: 3"), true)
    H.check("and who got the most votes", has("لاعب 1"), true)
    H.shot("127_barra_results")
    click(1) -- reveal
end)
H.step(0.4, function()
    H.check("a caught outsider may guess the word", has("انكشف"), true)
    H.check("the right word is shown to the group", has(game.round.word), true)
    H.shot("128_barra_caught")
    click(2) -- he did not guess it
end)
H.step(0.4, function()
    H.check("the others won", has("فاز الباقين"), true)
    H.check("each insider got a point", game.scores[2] == 1 and game.scores[3] == 1 and game.scores[4] == 1 and game.scores[1] == 0, true)
    H.shot("129_barra_scores")
    click(1) -- new round -> category page
end)
H.step(0.4, function()
    H.check("a new round asks for the category again", has("اختر الموضوع"), true)
    PartyUI.close()
    -- a round where the outsider is not caught: everyone votes for someone else
    game = Barra.start{ players = 3, category_index = 2, rng = function(n) return 1 end }
end)
H.step(0.3, function() click(1) end)  -- p1 show
H.step(0.3, function() click(1) end)  -- hide
H.step(0.3, function() click(1) end)  -- p2 show
H.step(0.3, function() click(1) end)  -- hide
H.step(0.3, function() click(1) end)  -- p3 show
H.step(0.3, function() click(1) end)  -- hide, discuss
H.step(0.3, function() click(1) end)  -- start voting
for p = 1, 3 do
    H.step(0.3, function() click(1) end)                         -- "I am player p"
    H.step(0.3, function() click(p == 3 and 1 or 2) end)         -- p1 -> player 3, p2 -> player 1? see below
end
H.step(0.4, function()
    H.check("votes are in", game.votes[1] ~= nil and game.votes[2] ~= nil and game.votes[3] ~= nil, true)
    click(1) -- reveal
end)
H.step(0.4, function()
    local caught = Logic.caught(game.votes, game.round)
    H.check("the page matches the logic: " .. (caught and "caught" or "not caught"), caught and has("انكشف") or has("فاز برا السالفة"), true)
    PartyUI.close()
end)
H.run()
