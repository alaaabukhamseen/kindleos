-- Mafia on one Kindle: the Kindle deals secret roles and runs every night and day. Every page is a PartyUI page.
-- Every living player takes the Kindle each night and gets a screen of the same shape (citizens too), so nobody can tell
-- who has a role from how long a turn takes.
local Logic = require("alaaos.mafia.logic")
local PartyUI = require("alaaos.partyui")

local Mafia = {}
Mafia.__index = Mafia

local RLM = "\u{200F}"
-- role names: English, and Arabic underneath
local ROLE = {
    mafia = { "MAFIA", "مافيا" },
    doctor = { "DOCTOR", "الطبيب" },
    detective = { "DETECTIVE", "المحقق" },
    citizen = { "CITIZEN", "مواطن" },
}
local function role_text(role) return ROLE[role][1] .. "\n" .. RLM .. ROLE[role][2] end

--- Start the game (asks for the number of players). opts (for tests): players, rng - then it goes straight to the deal.
function Mafia.start(opts)
    opts = opts or {}
    local self = setmetatable({ rng = opts.rng }, Mafia)
    if opts.players then
        self:newGame(opts.players)
    else
        self:askPlayers()
    end
    return self
end

function Mafia:page(p)
    p.title = "Mafia — مافيا"
    p.leave_text = "Leave the game?"
    return PartyUI.show(p)
end

function Mafia:askPlayers()
    local buttons = {}
    for n = Logic.MIN_PLAYERS, Logic.MAX_PLAYERS do
        buttons[#buttons + 1] = { text = tostring(n), callback = function() self:newGame(n) end }
    end
    PartyUI.show{ title = "Mafia — مافيا", body = "How many players?\n(5 to 12)", buttons = buttons, columns = 4, button_size = 36 }
end

function Mafia:newGame(n)
    self.g = Logic.new(n, self.rng)
    self:dealPass(1)
end

-- ---------------------------------------------------------------------------------------------
-- dealing the roles
-- ---------------------------------------------------------------------------------------------
function Mafia:dealPass(p)
    self:page{
        body = string.format("Pass the Kindle to\nPLAYER %d\n\nNobody else may look.", p),
        buttons = { { text = string.format("I am player %d — show my role", p), callback = function() self:dealShow(p) end } },
    }
end

function Mafia:dealShow(p)
    local g = self.g
    local role = g.roles[p]
    local body = "You are the\n\n" .. role_text(role)
    if role == Logic.MAFIA then
        local partners = {}
        for _, q in ipairs(Logic.players_with(g, Logic.MAFIA)) do if q ~= p then partners[#partners + 1] = tostring(q) end end
        if #partners > 0 then body = body .. "\n\nYour partner(s): player " .. table.concat(partners, ", ") end
    end
    self:page{
        body = body, body_size = 38,
        buttons = { { text = p < g.n and "Hide — pass to the next player" or "Hide — start the first night", callback = function()
            if p < g.n then self:dealPass(p + 1) else self:nightStart() end
        end } },
    }
end

-- ---------------------------------------------------------------------------------------------
-- the night
-- ---------------------------------------------------------------------------------------------
function Mafia:nightStart()
    local g = self.g
    self.night = { picks = {}, saved = nil, order = Logic.alive_players(g) }
    self:page{
        body = string.format("NIGHT %d\n\nEveryone close your eyes.\nThe Kindle goes around: every living player takes a turn, in order.", g.day),
        buttons = { { text = "Begin", callback = function() self:nightPass(1) end } },
    }
end

function Mafia:nightPass(i)
    local p = self.night.order[i]
    self:page{
        body = string.format("Night %d\n\nPass the Kindle to\nPLAYER %d", self.g.day, p),
        buttons = { { text = string.format("I am player %d — continue", p), callback = function() self:nightAct(i) end } },
    }
end

function Mafia:nightNext(i)
    if i < #self.night.order then self:nightPass(i + 1) else self:morning() end
end

function Mafia:nightAct(i)
    local g = self.g
    local p = self.night.order[i]
    local role = g.roles[p]
    local prompt = ({
        mafia = "Mafia: choose who to eliminate tonight",
        doctor = "Doctor: choose who to save tonight",
        detective = "Detective: choose who to investigate",
        citizen = "Choose who you suspect.\n(Nothing happens. Nobody can tell what you are.)",
    })[role]
    local buttons = {}
    for _, q in ipairs(Logic.targets(g, p)) do
        buttons[#buttons + 1] = { text = string.format("Player %d", q), callback = function() self:nightChoice(i, q) end }
    end
    self:page{ body = string.format("Player %d\n\n%s", p, prompt), buttons = buttons, columns = 2 }
end

function Mafia:nightChoice(i, q)
    local g = self.g
    local p = self.night.order[i]
    local role = g.roles[p]
    local info
    if role == Logic.MAFIA then
        self.night.picks[#self.night.picks + 1] = q
        info = "Your choice is saved."
    elseif role == Logic.DOCTOR then
        self.night.saved = q
        info = "Your choice is saved."
    elseif role == Logic.DETECTIVE then
        info = string.format("Player %d is %s.", q, Logic.is_mafia(g, q) and "MAFIA" or "NOT mafia")
    else
        info = "Your suspicion is noted."
    end
    self:page{
        body = info, body_size = 38,
        buttons = { { text = "Hide — pass the Kindle on", callback = function() self:nightNext(i) end } },
    }
end

-- ---------------------------------------------------------------------------------------------
-- the morning and the day
-- ---------------------------------------------------------------------------------------------
function Mafia:morning()
    local g = self.g
    local result = Logic.resolve_night(g, self.night.picks, self.night.saved)
    local body
    if result.victim then
        body = string.format("MORNING\n\nPlayer %d was killed in the night.\nThey were the\n\n%s", result.victim, role_text(g.roles[result.victim]))
    else
        body = "MORNING\n\nNobody died tonight."
    end
    local winner = Logic.winner(g)
    self:page{
        body = body,
        buttons = { { text = winner and "Continue" or "Start the day", callback = function()
            if winner then self:finish(winner) else self:day() end
        end } },
    }
end

function Mafia:day()
    local g = self.g
    local alive = Logic.alive_players(g)
    self:page{
        body = string.format("DAY %d\n\nStill alive: %s\n\nTalk it over. Who is the mafia?", g.day, table.concat(alive, ", ")),
        buttons = {
            { text = "Vote someone out", callback = function() self:voteList() end },
            { text = "Nobody — skip the vote", callback = function() self:nextNight() end },
        },
    }
end

function Mafia:voteList()
    local buttons = {}
    for _, q in ipairs(Logic.alive_players(self.g)) do
        buttons[#buttons + 1] = { text = string.format("Player %d", q), callback = function() self:confirmVote(q) end }
    end
    self:page{ body = "The group votes out…", buttons = buttons, columns = 2 }
end

function Mafia:confirmVote(q)
    self:page{
        body = string.format("Vote out player %d?", q),
        buttons = {
            { text = string.format("Yes, vote out player %d", q), callback = function() self:voted(q) end },
            { text = "No, go back", callback = function() self:voteList() end },
        },
    }
end

function Mafia:voted(q)
    local g = self.g
    local role = Logic.vote_out(g, q)
    local winner = Logic.winner(g)
    self:page{
        body = string.format("Player %d is out.\nThey were the\n\n%s", q, role_text(role)),
        buttons = { { text = winner and "Continue" or "Next night", callback = function()
            if winner then self:finish(winner) else self:nextNight() end
        end } },
    }
end

function Mafia:nextNight()
    self.g.day = self.g.day + 1
    self:nightStart()
end

function Mafia:finish(winner)
    local g = self.g
    local lines = { winner == "citizens" and "THE CITIZENS WIN!" or "THE MAFIA WINS!", "" }
    for p = 1, g.n do
        lines[#lines + 1] = string.format("Player %d: %s%s", p, ROLE[g.roles[p]][1]:sub(1, 1) .. ROLE[g.roles[p]][1]:sub(2):lower(), g.alive[p] and "" or " (out)")
    end
    self.winner = winner
    self:page{
        body = table.concat(lines, "\n"), body_size = 30,
        buttons = {
            { text = "New game", callback = function() self:askPlayers() end },
            { text = "Exit", callback = function() PartyUI.close() end },
        },
    }
end

return Mafia
