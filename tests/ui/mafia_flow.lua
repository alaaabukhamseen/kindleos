local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local PartyUI = require("kindleos.partyui")
local Mafia = require("kindleos.mafia.screen")
local Logic = require("kindleos.mafia.logic")
local Games = require("kindleos.games")
local game

local function page() return PartyUI.current() end
local function click(i) page().buttons[i].callback() end
local function body() return page().body end
local function has(s) return body():find(s, 1, true) ~= nil end
local function button_with(text)
    for i, b in ipairs(page().buttons) do if b.text:find(text, 1, true) then return i end end
end

local NAMES = { "Rayan", "Sara", "Omar", "Lina", "Majed", "Noura" }

H.step(0.5, function()
    H.dismiss_popups()
    G_reader_settings:delSetting("kindleos_party_names")
    local old = H.find("kindleos_home"); if old then UIManager:close(old) end
    for _, g in ipairs(Games) do if g.id == "mafia" then g.open() end end
end)
H.step(0.4, function()
    H.check("it asks for the language first", has("Language"), true)
    H.shot("140_mafia_language")
    click(2) -- English
end)
H.step(0.4, function()
    H.check("then how many players", has("How many players"), true)
    H.check("8 choices, 5 to 12", #page().buttons, 8)
    click(1) -- 5 players
end)
H.step(0.6, function()
    local top = UIManager:getTopmostVisibleWidget()
    H.check("it asks for the names", tostring(top.title), "Player names (5)")
    top.buttons[1][1].callback() -- Use numbers
end)
H.step(0.4, function()
    H.check("without names the Kindle says Player 1", has("PLAYER 1"), true)
    H.shot("141_mafia_numbers")
    page():leave()
    -- a fixed game of 6 with names: mafia Rayan, doctor Sara, detective Omar, citizens Lina, Majed, Noura
    game = Mafia.start{ language = "en", players = 6, names = NAMES, rng = function(n) return 1 end }
    game.g.roles = { Logic.MAFIA, Logic.DOCTOR, Logic.DETECTIVE, Logic.CITIZEN, Logic.CITIZEN, Logic.CITIZEN }
end)
local ROLES = { "MAFIA", "DOCTOR", "DETECTIVE", "CITIZEN", "CITIZEN", "CITIZEN" }
for p = 1, 6 do
    H.step(0.25, function()
        H.check("pass page names " .. NAMES[p], has(NAMES[p]:upper()), true)
        H.check("the pass page shows no role", has("MAFIA") or has("DOCTOR") or has("CITIZEN") or has("DETECTIVE"), false)
        click(1)
    end)
    H.step(0.25, function()
        H.check(NAMES[p] .. " sees " .. ROLES[p], has(ROLES[p]), true)
        if p == 1 then H.shot("142_mafia_role"); H.check("a lone mafia has no partner line", has("fellow"), false) end
        click(1)
    end)
end
H.step(0.3, function()
    H.check("the first night starts", has("NIGHT 1"), true)
    H.shot("143_mafia_night")
    click(1)
end)
-- night 1: mafia (Rayan) picks Lina; doctor (Sara) saves Lina; detective (Omar) checks Rayan; citizens pick Rayan
for i = 1, 6 do
    H.step(0.25, function() H.check("night turn: give it to " .. NAMES[i], has("Give the Kindle to\n" .. NAMES[i]:upper()), true); click(1) end)
    H.step(0.25, function()
        local want = ({ 5, 6, 5, 5, 5, 5 })[i]
        H.check(NAMES[i] .. " has " .. want .. " choices", #page().buttons, want)
        if i == 1 then H.shot("144_mafia_mafia_choice") end
        local who = ({ "Lina", "Lina", "Rayan", "Rayan", "Rayan", "Rayan" })[i]
        local idx = button_with(who)
        H.check(NAMES[i] .. " can pick " .. who, idx ~= nil, true)
        click(idx)
    end)
    H.step(0.25, function()
        if i == 3 then H.check("the detective learns Rayan is mafia", has("Rayan is MAFIA."), true); H.shot("145_mafia_detective") end
        if i == 4 then H.check("a citizen gets a decoy answer", has("noted"), true) end
        click(1)
    end)
end
H.step(0.3, function()
    H.check("the doctor saved the victim: nobody died", has("Nobody died"), true)
    H.shot("146_mafia_morning")
    click(1)
end)
H.step(0.3, function()
    H.check("the day lists the living by name", has("Rayan, Sara, Omar, Lina, Majed, Noura"), true)
    click(1)
end)
H.step(0.3, function()
    H.check("six can be voted out", #page().buttons, 6)
    click(button_with("Rayan"))
end)
H.step(0.3, function()
    H.check("the vote needs a confirmation", has("Vote out Rayan?"), true)
    click(2) -- no
end)
H.step(0.3, function()
    H.check("going back shows the list again", has("votes out"), true)
    click(button_with("Rayan"))
end)
H.step(0.3, function() click(1) end) -- yes
H.step(0.3, function()
    H.check("the role of the voted-out player is revealed", has("Rayan is out") and has("MAFIA"), true)
    H.shot("147_mafia_voted_out")
    click(1)
end)
H.step(0.3, function()
    H.check("the citizens win when the last mafia is out", has("THE CITIZENS WIN"), true)
    H.check("every role is listed by name", has("Rayan: MAFIA (out)") and has("Sara: DOCTOR"), true)
    H.shot("148_mafia_end")
    PartyUI.close()
    -- the mafia wins: 5 players, mafia Rayan, doctor and detective already out, citizens Lina and Majed
    game = Mafia.start{ language = "en", players = 5, names = NAMES, rng = function(n) return 1 end }
    game.g.roles = { Logic.MAFIA, Logic.DOCTOR, Logic.DETECTIVE, Logic.CITIZEN, Logic.CITIZEN }
    game.g.alive[3], game.g.alive[2] = false, false
    game.night = { picks = { 4 }, saved = nil, order = { 1 } }
    game:morning()
end)
H.step(0.3, function()
    H.check("a death is announced with name and role", has("Lina was killed") and has("CITIZEN"), true)
    click(1)
end)
H.step(0.3, function()
    H.check("the mafia victory page", has("THE MAFIA WINS"), true)
    PartyUI.close()
    -- the same in Arabic: 7 players, 2 mafia
    game = Mafia.start{ language = "ar", players = 7, names = { "ريان", "سارة", "عمر", "لينا", "ماجد", "نورة", "الجوهرة" }, rng = function(n) return 1 end }
    game.g.roles = { Logic.MAFIA, Logic.MAFIA, Logic.DOCTOR, Logic.DETECTIVE, Logic.CITIZEN, Logic.CITIZEN, Logic.CITIZEN }
end)
H.step(0.3, function()
    H.check("Arabic: give it to Rayan by name", has("اعطي الجوال لريان"), true)
    H.shot("149_mafia_ar_pass")
end)
local AR_ROLES = { "مافيا", "مافيا", "الطبيب", "المحقق", "مواطن", "مواطن", "مواطن" }
for p = 1, 7 do
    H.step(0.25, function() click(1) end)
    H.step(0.25, function()
        H.check("Arabic: player " .. p .. " sees " .. AR_ROLES[p], has("دورك") and has(AR_ROLES[p]), true)
        if p == 1 then
            H.check("a mafia sees the partner by name", has("شريكك في المافيا: سارة"), true)
            H.shot("150_mafia_ar_role")
        end
        if p == 3 then H.check("the doctor has no partner line", has("شريكك"), false) end
        click(1)
    end)
end
H.step(0.3, function()
    H.check("Arabic: the first night starts", has("الليلة 1"), true)
    click(1)
end)
H.step(0.3, function()
    H.check("Arabic: give it to Rayan", has("اعطي الجوال لريان"), true)
    click(1)
end)
H.step(0.3, function()
    H.check("Arabic: the mafia prompt", has("اختر من تبي تصفّي"), true)
    H.check("the choices are names (not the other mafia)", button_with("الجوهرة") ~= nil and button_with("سارة") == nil, true)
    H.shot("151_mafia_ar_choice")
    PartyUI.close()
end)
H.run()
