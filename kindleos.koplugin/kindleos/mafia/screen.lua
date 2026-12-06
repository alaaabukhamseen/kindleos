-- Mafia on one Kindle (Arabic or English): the Kindle deals secret roles and runs every night and day. Every page is a PartyUI page.
-- Every living player takes the Kindle each night and gets a screen of the same shape (citizens too), so nobody can tell
-- who has a role from how long a turn takes. Players can have names ("Give the Kindle to Rayan").
local Logic = require("kindleos.mafia.logic")
local Names = require("kindleos.partynames")
local PartyUI = require("kindleos.partyui")

local Mafia = {}
Mafia.__index = Mafia

local RLM = "\u{200F}"

-- "ل" + name: "لريان"; names that start with "ال" become "لل..."; a Latin name gets a space
local function lam(name)
    if name:byte(1) < 128 then return "ل " .. name end
    if name:sub(1, 4) == "ال" then return "لل" .. name:sub(5) end
    return "ل" .. name
end

local ROLE = {
    ar = { mafia = "مافيا", doctor = "الطبيب", detective = "المحقق", citizen = "مواطن" },
    en = { mafia = "MAFIA", doctor = "DOCTOR", detective = "DETECTIVE", citizen = "CITIZEN" },
}

local T = {
    ar = {
        title = "مافيا",
        leave = "تبي تطلع من اللعبة؟",
        players = "كم لاعب؟\n(من 5 إلى 12)",
        give_deal = function(n) return "اعطي الجوال " .. lam(n) .. "\nما أحد غيره يطالع الشاشة" end,
        i_am_role = function(n) return "أنا " .. n .. " — أظهر دوري" end,
        you_are = function(role) return "دورك:\n\n" .. role end,
        partners = function(list) return "شريكك في المافيا: " .. list end,
        hide_next = "إخفاء — مرّر للي بعدك",
        hide_start = "إخفاء — ابدأوا الليلة الأولى",
        night_start = function(d) return "الليلة " .. d .. "\n\nكلكم تغمضون عيونكم.\nالجوال يمر على كل لاعب حي بالترتيب" end,
        begin = "ابدأ",
        night_give = function(d, n) return "الليلة " .. d .. "\n\nاعطي الجوال " .. lam(n) end,
        i_am_cont = function(n) return "أنا " .. n .. " — أكمل" end,
        mafia = "مافيا: اختر من تبي تصفّي الليلة",
        doctor = "الطبيب: اختر من تبي تنقذ الليلة",
        detective = "المحقق: اختر من تبي تتحقق منه",
        citizen = "اختر مين تشك فيه.\n(ما يصير شي. ما أحد يعرف دورك.)",
        saved = "تم حفظ اختيارك.",
        found = function(n, is_mafia) return n .. (is_mafia and " مافيا." or " مو مافيا.") end,
        noted = "تم تسجيل شكّك.",
        hide_pass = "إخفاء — مرّر الجوال",
        morning_dead = function(n, role) return "الصباح\n\nقُتل " .. n .. " في الليل.\nكان:\n\n" .. role end,
        morning_none = "الصباح\n\nما مات أحد الليلة.",
        continue = "متابعة",
        start_day = "ابدأ النهار",
        day = function(d, alive) return "النهار " .. d .. "\n\nالأحياء: " .. alive .. "\n\nتناقشوا. مين المافيا؟" end,
        vote_btn = "صوّتوا لإخراج أحد",
        skip_btn = "ما أحد — تخطي التصويت",
        vote_list = "المجموعة تُخرج…",
        confirm = function(n) return "تخرجون " .. n .. "؟" end,
        yes = function(n) return "نعم، أخرجوا " .. n end,
        no = "لا، رجوع",
        voted = function(n, role) return n .. " طلع.\nكان:\n\n" .. role end,
        next_night = "الليلة التالية",
        win_citizens = "فاز المواطنون!",
        win_mafia = "فازت المافيا!",
        out = " (طلع)",
        new_game = "لعبة جديدة",
        exit = "خروج",
    },
    en = {
        title = "Mafia",
        leave = "Leave the game?",
        players = "How many players?\n(5 to 12)",
        give_deal = function(n) return "Pass the Kindle to\n" .. n:upper() .. "\n\nNobody else may look." end,
        i_am_role = function(n) return "I am " .. n .. " — show my role" end,
        you_are = function(role) return "You are the\n\n" .. role end,
        partners = function(list) return "Your fellow mafia: " .. list end,
        hide_next = "Hide — pass to the next player",
        hide_start = "Hide — start the first night",
        night_start = function(d) return "NIGHT " .. d .. "\n\nEveryone close your eyes.\nThe Kindle goes around: every living player takes a turn, in order." end,
        begin = "Begin",
        night_give = function(d, n) return "Night " .. d .. "\n\nGive the Kindle to\n" .. n:upper() end,
        i_am_cont = function(n) return "I am " .. n .. " — continue" end,
        mafia = "Mafia: choose who to eliminate tonight",
        doctor = "Doctor: choose who to save tonight",
        detective = "Detective: choose who to investigate",
        citizen = "Choose who you suspect.\n(Nothing happens. Nobody can tell what you are.)",
        saved = "Your choice is saved.",
        found = function(n, is_mafia) return n .. " is " .. (is_mafia and "MAFIA." or "NOT mafia.") end,
        noted = "Your suspicion is noted.",
        hide_pass = "Hide — pass the Kindle on",
        morning_dead = function(n, role) return "MORNING\n\n" .. n .. " was killed in the night.\nThey were the\n\n" .. role end,
        morning_none = "MORNING\n\nNobody died tonight.",
        continue = "Continue",
        start_day = "Start the day",
        day = function(d, alive) return "DAY " .. d .. "\n\nStill alive: " .. alive .. "\n\nTalk it over. Who is the mafia?" end,
        vote_btn = "Vote someone out",
        skip_btn = "Nobody — skip the vote",
        vote_list = "The group votes out…",
        confirm = function(n) return "Vote out " .. n .. "?" end,
        yes = function(n) return "Yes, vote out " .. n end,
        no = "No, go back",
        voted = function(n, role) return n .. " is out.\nThey were the\n\n" .. role end,
        next_night = "Next night",
        win_citizens = "THE CITIZENS WIN!",
        win_mafia = "THE MAFIA WINS!",
        out = " (out)",
        new_game = "New game",
        exit = "Exit",
    },
}

--- Start the game: language, how many players, their names. opts (for tests): language, players, names, rng - then it goes straight to the deal.
function Mafia.start(opts)
    opts = opts or {}
    local self = setmetatable({ rng = opts.rng, lang = opts.language }, Mafia)
    if opts.players then
        self.lang = self.lang or "en"
        self.names = Names.parse(table.concat(opts.names or {}, "\n"), opts.players, self.lang)
        self:newGame(opts.players)
    elseif self.lang then
        self:askPlayers()
    else
        self:askLanguage()
    end
    return self
end

function Mafia:t(key, ...)
    local v = T[self.lang][key]
    local text = type(v) == "function" and v(...) or v
    if self.lang == "ar" then text = RLM .. text:gsub("\n", "\n" .. RLM) end
    return text
end

function Mafia:role(role) return ROLE[self.lang][role] end
function Mafia:name(p) return self.names[p] end

function Mafia:page(p)
    p.title = self:t("title")
    p.leave_text = self:t("leave")
    return PartyUI.show(p)
end

function Mafia:askLanguage()
    PartyUI.show{
        title = "مافيا — Mafia", body = "اللغة / Language",
        buttons = {
            { text = "العربية", callback = function() self.lang = "ar"; Names.set_language("ar"); self:askPlayers() end },
            { text = "English", callback = function() self.lang = "en"; Names.set_language("en"); self:askPlayers() end },
        },
    }
end

function Mafia:askPlayers()
    local buttons = {}
    for n = Logic.MIN_PLAYERS, Logic.MAX_PLAYERS do
        buttons[#buttons + 1] = { text = tostring(n), callback = function()
            Names.ask(n, self.lang, function(names) self.names = names; self:newGame(n) end)
        end }
    end
    self:page{ body = self:t("players"), buttons = buttons, columns = 4, button_size = 36 }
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
        body = self:t("give_deal", self:name(p)),
        buttons = { { text = self:t("i_am_role", self:name(p)), callback = function() self:dealShow(p) end } },
    }
end

function Mafia:dealShow(p)
    local g = self.g
    local role = g.roles[p]
    local body = self:t("you_are", self:role(role))
    if role == Logic.MAFIA then
        local partners = {}
        for _, q in ipairs(Logic.players_with(g, Logic.MAFIA)) do if q ~= p then partners[#partners + 1] = self:name(q) end end
        if #partners > 0 then body = body .. "\n\n" .. self:t("partners", table.concat(partners, self.lang == "ar" and "، " or ", ")) end
    end
    self:page{
        body = body, body_size = 38,
        buttons = { { text = self:t(p < g.n and "hide_next" or "hide_start"), callback = function()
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
        body = self:t("night_start", g.day),
        buttons = { { text = self:t("begin"), callback = function() self:nightPass(1) end } },
    }
end

function Mafia:nightPass(i)
    local p = self.night.order[i]
    self:page{
        body = self:t("night_give", self.g.day, self:name(p)),
        buttons = { { text = self:t("i_am_cont", self:name(p)), callback = function() self:nightAct(i) end } },
    }
end

function Mafia:nightNext(i)
    if i < #self.night.order then self:nightPass(i + 1) else self:morning() end
end

function Mafia:nightAct(i)
    local g = self.g
    local p = self.night.order[i]
    local buttons = {}
    for _, q in ipairs(Logic.targets(g, p)) do
        buttons[#buttons + 1] = { text = self:name(q), callback = function() self:nightChoice(i, q) end }
    end
    self:page{ body = self:name(p) .. "\n\n" .. self:t(g.roles[p]), buttons = buttons, columns = 2 }
end

function Mafia:nightChoice(i, q)
    local g = self.g
    local p = self.night.order[i]
    local role = g.roles[p]
    local info
    if role == Logic.MAFIA then
        self.night.picks[#self.night.picks + 1] = q
        info = self:t("saved")
    elseif role == Logic.DOCTOR then
        self.night.saved = q
        info = self:t("saved")
    elseif role == Logic.DETECTIVE then
        info = self:t("found", self:name(q), Logic.is_mafia(g, q))
    else
        info = self:t("noted")
    end
    self:page{
        body = info, body_size = 38,
        buttons = { { text = self:t("hide_pass"), callback = function() self:nightNext(i) end } },
    }
end

-- ---------------------------------------------------------------------------------------------
-- the morning and the day
-- ---------------------------------------------------------------------------------------------
function Mafia:morning()
    local g = self.g
    local result = Logic.resolve_night(g, self.night.picks, self.night.saved)
    local body = result.victim and self:t("morning_dead", self:name(result.victim), self:role(g.roles[result.victim])) or self:t("morning_none")
    local winner = Logic.winner(g)
    self:page{
        body = body,
        buttons = { { text = self:t(winner and "continue" or "start_day"), callback = function()
            if winner then self:finish(winner) else self:day() end
        end } },
    }
end

function Mafia:day()
    local g = self.g
    local alive = {}
    for _, p in ipairs(Logic.alive_players(g)) do alive[#alive + 1] = self:name(p) end
    self:page{
        body = self:t("day", g.day, table.concat(alive, self.lang == "ar" and "، " or ", ")),
        buttons = {
            { text = self:t("vote_btn"), callback = function() self:voteList() end },
            { text = self:t("skip_btn"), callback = function() self:nextNight() end },
        },
    }
end

function Mafia:voteList()
    local buttons = {}
    for _, q in ipairs(Logic.alive_players(self.g)) do
        buttons[#buttons + 1] = { text = self:name(q), callback = function() self:confirmVote(q) end }
    end
    self:page{ body = self:t("vote_list"), buttons = buttons, columns = 2 }
end

function Mafia:confirmVote(q)
    self:page{
        body = self:t("confirm", self:name(q)),
        buttons = {
            { text = self:t("yes", self:name(q)), callback = function() self:voted(q) end },
            { text = self:t("no"), callback = function() self:voteList() end },
        },
    }
end

function Mafia:voted(q)
    local g = self.g
    local role = Logic.vote_out(g, q)
    local winner = Logic.winner(g)
    self:page{
        body = self:t("voted", self:name(q), self:role(role)),
        buttons = { { text = self:t(winner and "continue" or "next_night"), callback = function()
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
    local lines = { self:t(winner == "citizens" and "win_citizens" or "win_mafia"), "" }
    for p = 1, g.n do
        lines[#lines + 1] = self:name(p) .. ": " .. self:role(g.roles[p]) .. (g.alive[p] and "" or T[self.lang].out)
    end
    self.winner = winner
    self:page{
        body = table.concat(lines, "\n"), body_size = 30,
        buttons = {
            { text = self:t("new_game"), callback = function() self:askPlayers() end },
            { text = self:t("exit"), callback = function() PartyUI.close() end },
        },
    }
end

return Mafia
