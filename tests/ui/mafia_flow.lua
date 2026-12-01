local H = dofile(os.getenv("ALAAOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local PartyUI = require("alaaos.partyui")
local Mafia = require("alaaos.mafia.screen")
local Logic = require("alaaos.mafia.logic")
local Games = require("alaaos.games")
local game

local function page() return PartyUI.current() end
local function click(i) page().buttons[i].callback() end
local function body() return page().body end
local function has(s) return body():find(s, 1, true) ~= nil end
local function button_with(text)
    for i, b in ipairs(page().buttons) do if b.text:find(text, 1, true) then return i end end
end

H.step(0.5, function()
    H.dismiss_popups()
    local old = H.find("alaaos_home"); if old then UIManager:close(old) end
    local ids = {}
    for _, g in ipairs(Games) do ids[#ids + 1] = g.id end
    H.check("the game is in the list", table.concat(ids, ","):find("mafia", 1, true) ~= nil, true)
    for _, g in ipairs(Games) do if g.id == "mafia" then g.open() end end
end)
H.step(0.5, function()
    H.check("it asks how many players", has("How many players"), true)
    H.check("8 choices, 5 to 12", #page().buttons, 8)
    H.shot("130_mafia_players")
    page():leave()
    -- a fixed game of 6: mafia 1, doctor 2, detective 3, citizens 4, 5, 6
    game = Mafia.start{ players = 6, rng = function(n) return 1 end }
    game.g.roles = { Logic.MAFIA, Logic.DOCTOR, Logic.DETECTIVE, Logic.CITIZEN, Logic.CITIZEN, Logic.CITIZEN }
end)
-- the deal: every player sees only their own role
for p = 1, 6 do
    H.step(0.25, function()
        H.check("pass page for player " .. p, has("PLAYER " .. p), true)
        H.check("the pass page does not show any role", has("MAFIA") or has("DOCTOR") or has("CITIZEN"), false)
        click(1)
    end)
    H.step(0.25, function()
        local roles = { "MAFIA", "DOCTOR", "DETECTIVE", "CITIZEN", "CITIZEN", "CITIZEN" }
        H.check("player " .. p .. " sees " .. roles[p], has(roles[p]), true)
        if p == 1 then H.shot("131_mafia_role") end
        if p == 1 then H.check("a lone mafia has no partner line", has("partner"), false) end
        click(1)
    end)
end
H.step(0.3, function()
    H.check("the first night starts", has("NIGHT 1"), true)
    H.shot("132_mafia_night")
    click(1)
end)
-- night 1: every living player takes a turn. mafia picks 4; doctor saves 4; detective checks 1; citizens decoy
for i = 1, 6 do
    H.step(0.25, function() H.check("night turn: pass to player " .. i, has("PLAYER " .. i), true); click(1) end)
    H.step(0.25, function()
        local n = #page().buttons
        local want = ({ 5, 6, 5, 5, 5, 5 })[i] -- targets: mafia 5 (not itself), doctor 6, detective 5, citizens 5
        H.check("player " .. i .. " has " .. want .. " choices", n, want)
        if i == 1 then H.shot("133_mafia_mafia_choice") end
        -- mafia (1) picks player 4 -> button text "Player 4"; doctor (2) saves 4; detective (3) checks 1; citizens pick player 1
        local who = ({ 4, 4, 1, 1, 1, 1 })[i]
        local idx = button_with("Player " .. who)
        H.check("player " .. i .. " can pick player " .. who, idx ~= nil, true)
        click(idx)
    end)
    H.step(0.25, function()
        if i == 3 then H.check("the detective learns player 1 is mafia", has("Player 1 is MAFIA"), true); H.shot("134_mafia_detective") end
        if i == 4 then H.check("a citizen gets a decoy answer", has("noted"), true) end
        click(1)
    end)
end
H.step(0.3, function()
    H.check("the doctor saved the victim: nobody died", has("Nobody died"), true)
    H.shot("135_mafia_morning")
    click(1)
end)
H.step(0.3, function()
    H.check("the day starts with everyone alive", has("1, 2, 3, 4, 5, 6"), true)
    click(1) -- vote someone out
end)
H.step(0.3, function()
    H.check("six players can be voted out", #page().buttons, 6)
    click(button_with("Player 1"))
end)
H.step(0.3, function()
    H.check("the vote needs a confirmation", has("Vote out player 1?"), true)
    click(2) -- no, go back
end)
H.step(0.3, function()
    H.check("going back shows the list again", has("votes out"), true)
    click(button_with("Player 1"))
end)
H.step(0.3, function() click(1) end) -- yes
H.step(0.3, function()
    H.check("the voted-out role is revealed", has("MAFIA"), true)
    H.shot("136_mafia_voted_out")
    click(1)
end)
H.step(0.3, function()
    H.check("the citizens win when the last mafia is out", has("THE CITIZENS WIN"), true)
    H.check("every role is listed", has("Player 1: Mafia (out)") and has("Player 2: Doctor"), true)
    H.shot("137_mafia_end")
    H.check("it can start a new game", button_with("New game") ~= nil, true)
    PartyUI.close()
    -- a night where the mafia wins quickly: 5 players, mafia 1, doctor 2, detective 3, citizens 4, 5
    game = Mafia.start{ players = 5, rng = function(n) return 1 end }
    game.g.roles = { Logic.MAFIA, Logic.DOCTOR, Logic.DETECTIVE, Logic.CITIZEN, Logic.CITIZEN }
    game.g.alive[3], game.g.alive[2] = false, false -- already out: 1 mafia vs citizens 4, 5
    game.night = { picks = { 4 }, saved = nil, order = { 1 } }
    game:morning()
end)
H.step(0.3, function()
    H.check("a death is announced with the role", has("Player 4 was killed"), true)
    H.check("the mafia equals the rest: it wins", Logic.winner(game.g), "mafia")
    click(1)
end)
H.step(0.3, function()
    H.check("the mafia victory page", has("THE MAFIA WINS"), true)
    PartyUI.close()
end)
H.run()
