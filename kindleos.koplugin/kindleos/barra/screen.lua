-- برا السالفة on one Kindle (Arabic or English): pass it around to see the word, talk, vote, and then the outsider picks the word.
-- Every page is a PartyUI page. Players can have names ("Give the Kindle to Rayan").
local Logic = require("kindleos.barra.logic")
local Names = require("kindleos.partynames")
local PartyUI = require("kindleos.partyui")

local Barra = {}
Barra.__index = Barra

local RLM = "\u{200F}"

-- "ل" + name: "لريان"; names that start with "ال" become "لل..." (for الجوهرة: للجوهرة); a Latin name gets a space
local function lam(name)
    if name:byte(1) < 128 then return "ل " .. name end
    if name:sub(1, 4) == "ال" then return "لل" .. name:sub(5) end
    return "ل" .. name
end

local T = {
    ar = {
        title = "برا السالفة",
        leave = "تبي تطلع من اللعبة؟",
        players = "كم لاعب؟",
        pick_category = "اختر الموضوع",
        random = "عشوائي",
        more = "التالي ◂",
        previous = "▸ السابق",
        give = function(n) return "اعطي الجوال " .. lam(n) .. "\nلا أحد غيره يشوف الشاشة" end,
        i_am = function(n) return "أنا " .. n .. " — أظهر" end,
        outside = function(cat) return "أنت برا السالفة!\nالموضوع: " .. cat .. "\nحاول تعرف الكلمة من كلامهم ولا تنكشف" end,
        inside = function(cat, word) return "الموضوع: " .. cat .. "\nالكلمة: " .. word .. "\n\nلا تقولها، لمّح بس" end,
        hide_next = "إخفاء وتمرير للي بعدك",
        hide_start = "إخفاء — ابدأوا النقاش",
        discuss = function(cat) return "الموضوع: " .. cat .. "\n\nكل واحد يلمّح للكلمة بجملة وحدة بدون ما يقولها\nوبعدين نصوّت على مين برا السالفة" end,
        start_vote = "ابدأ التصويت",
        vote_give = function(n) return "التصويت السري\nاعطي الجوال " .. lam(n) end,
        i_vote = function(n) return "أنا " .. n .. " — أصوّت" end,
        who = function(n) return n .. ": مين برا السالفة؟" end,
        top = function(n) return "أكثر واحد أخذ أصوات: " .. n end,
        tie = "تعادل في الأصوات!",
        reveal = "اكشف مين برا السالفة",
        caught = function(n) return "انكشف! برا السالفة هو " .. n end,
        free = function(n) return "ما انكشف! برا السالفة هو " .. n end,
        must_pick = function(n) return n .. " لازم يختار الكلمة اللي كانت في السالفة" end,
        pick_btn = function(n) return n .. " — اختر الكلمة" end,
        choose = function(n) return n .. ": اختر الكلمة اللي كانت في السالفة" end,
        outsider_won = function(n) return "فاز برا السالفة (" .. n .. ")!\nعرف الكلمة" end,
        others_won = function(n) return "فاز الباقين!\nبرا السالفة كان " .. n .. " وما عرف الكلمة" end,
        escaped = function(n) return "ما انكشف " .. n .. " بس ما عرف الكلمة\nنقطة له" end,
        word_was = function(w) return "الكلمة كانت: " .. w end,
        score = function(n, p) return n .. ": " .. p .. " نقطة" end,
        new_round = "جولة جديدة",
        exit = "خروج",
    },
    en = {
        title = "Outside the Story (برا السالفة)",
        leave = "Leave the game?",
        players = "How many players?",
        pick_category = "Choose the topic",
        random = "Random",
        more = "More topics >",
        previous = "< Previous",
        give = function(n) return "Give the Kindle to\n" .. n:upper() .. "\n\nNobody else may look." end,
        i_am = function(n) return "I am " .. n .. " — show" end,
        outside = function(cat) return "You are OUTSIDE the story!\nTopic: " .. cat .. "\nWork out the word from what they say, and do not get caught." end,
        inside = function(cat, word) return "Topic: " .. cat .. "\nThe word: " .. word .. "\n\nDo not say it. Just hint." end,
        hide_next = "Hide — pass it on",
        hide_start = "Hide — start the talking",
        discuss = function(cat) return "Topic: " .. cat .. "\n\nEveryone gives a one-sentence hint about the word, without saying it.\nThen we vote on who is outside." end,
        start_vote = "Start voting",
        vote_give = function(n) return "Secret vote\nGive the Kindle to " .. n end,
        i_vote = function(n) return "I am " .. n .. " — vote" end,
        who = function(n) return n .. ": who is outside?" end,
        top = function(n) return "Most votes: " .. n end,
        tie = "The votes are tied!",
        reveal = "Reveal who is outside",
        caught = function(n) return "Caught! The outsider is " .. n end,
        free = function(n) return "Not caught! The outsider is " .. n end,
        must_pick = function(n) return n .. " must now pick the word the group was talking about" end,
        pick_btn = function(n) return n .. " — pick the word" end,
        choose = function(n) return n .. ": pick the word the group was talking about" end,
        outsider_won = function(n) return "The outsider (" .. n .. ") wins!\nThey knew the word" end,
        others_won = function(n) return "The others win!\nThe outsider was " .. n .. " and did not know the word" end,
        escaped = function(n) return n .. " was not caught but did not know the word\nOne point for them" end,
        word_was = function(w) return "The word was: " .. w end,
        score = function(n, p) return n .. ": " .. p .. (p == 1 and " point" or " points") end,
        new_round = "New round",
        exit = "Exit",
    },
}

--- Start the game: language, how many players, their names, the topic. opts (for tests): language, players, names, category_index, rng.
function Barra.start(opts)
    opts = opts or {}
    local self = setmetatable({ scores = {}, rng = opts.rng, lang = opts.language }, Barra)
    if opts.players then
        self.lang = self.lang or "ar"
        self.n = opts.players
        self.names = Names.parse(table.concat(opts.names or {}, "\n"), self.n, self.lang)
        self.category_index = opts.category_index
        self:deal()
    elseif self.lang then
        self:askPlayers()
    else
        self:askLanguage()
    end
    return self
end

function Barra:t(key, ...)
    local v = T[self.lang][key]
    local text = type(v) == "function" and v(...) or v
    if self.lang == "ar" then text = RLM .. text:gsub("\n", "\n" .. RLM) end -- every line runs right to left
    return text
end

function Barra:page(p)
    p.title = self:t("title")
    p.leave_text = self:t("leave")
    return PartyUI.show(p)
end

function Barra:askLanguage()
    PartyUI.show{
        title = "برا السالفة", body = "اللغة / Language",
        buttons = {
            { text = "العربية", callback = function() self.lang = "ar"; Names.set_language("ar"); self:askPlayers() end },
            { text = "English", callback = function() self.lang = "en"; Names.set_language("en"); self:askPlayers() end },
        },
    }
end

function Barra:askPlayers()
    local buttons = {}
    for n = Logic.MIN_PLAYERS, Logic.MAX_PLAYERS do
        buttons[#buttons + 1] = { text = tostring(n), callback = function()
            self.n = n
            Names.ask(n, self.lang, function(names) self.names = names; self:askCategory() end)
        end }
    end
    self:page{ body = self:t("players"), buttons = buttons, columns = 4, button_size = 36 }
end

local TOPICS_PER_PAGE = 8 -- the website allows up to 40 topics: more than this would run off the screen

--- The topic page. offset: how many topics were already shown on earlier pages.
function Barra:askCategory(offset)
    offset = offset or 0
    local list = Logic.categories(self.lang)
    local buttons = {}
    if offset == 0 then
        buttons[#buttons + 1] = { text = self:t("random"), callback = function() self.category_index = nil; self:deal() end }
    end
    for i = offset + 1, math.min(offset + TOPICS_PER_PAGE, #list) do
        local c = list[i]
        buttons[#buttons + 1] = { text = self.lang == "ar" and (RLM .. c.name) or c.name, callback = function() self.category_index = i; self:deal() end }
    end
    if offset > 0 then
        buttons[#buttons + 1] = { text = self:t("previous"), callback = function() self:askCategory(math.max(0, offset - TOPICS_PER_PAGE)) end }
    end
    if offset + TOPICS_PER_PAGE < #list then
        buttons[#buttons + 1] = { text = self:t("more"), callback = function() self:askCategory(offset + TOPICS_PER_PAGE) end }
    end
    self:page{ body = self:t("pick_category"), buttons = buttons, columns = 2 }
end

function Barra:deal()
    for p = 1, self.n do self.scores[p] = self.scores[p] or 0 end
    self.round = Logic.deal(self.n, self.category_index, self.rng, self.lang)
    self.votes = {}
    self:passTo(1)
end

function Barra:name(p) return self.names[p] end

-- "give the Kindle to <name>", then show their card
function Barra:passTo(p)
    self:page{
        body = self:t("give", self:name(p)),
        buttons = { { text = self:t("i_am", self:name(p)), callback = function() self:showCard(p) end } },
    }
end

function Barra:showCard(p)
    local card = Logic.card(self.round, p)
    local body = card.outside and self:t("outside", card.category) or self:t("inside", card.category, card.word)
    self:page{
        body = body, body_size = 38,
        buttons = { { text = self:t(p < self.n and "hide_next" or "hide_start"), callback = function()
            if p < self.n then self:passTo(p + 1) else self:discuss() end
        end } },
    }
end

function Barra:discuss()
    self:page{
        body = self:t("discuss", self.round.category),
        buttons = { { text = self:t("start_vote"), callback = function() self:voterPass(1) end } },
    }
end

function Barra:voterPass(p)
    self:page{
        body = self:t("vote_give", self:name(p)),
        buttons = { { text = self:t("i_vote", self:name(p)), callback = function() self:voteScreen(p) end } },
    }
end

function Barra:voteScreen(p)
    local buttons = {}
    for q = 1, self.n do
        if q ~= p then
            buttons[#buttons + 1] = { text = self:name(q), callback = function()
                self.votes[p] = q
                if p < self.n then self:voterPass(p + 1) else self:results() end
            end }
        end
    end
    self:page{ body = self:t("who", self:name(p)), buttons = buttons, columns = 2 }
end

function Barra:results()
    local counts, top = Logic.tally(self.votes, self.n)
    local lines = {}
    for p = 1, self.n do lines[#lines + 1] = self:name(p) .. ": " .. counts[p] end
    lines[#lines + 1] = ""
    lines[#lines + 1] = #top == 1 and self:t("top", self:name(top[1])) or self:t("tie")
    self:page{
        body = table.concat(lines, "\n"),
        buttons = { { text = self:t("reveal"), callback = function() self:reveal() end } },
    }
end

-- who the outsider was; then the outsider has to pick the word (the right word is not shown yet)
function Barra:reveal()
    local r = self.round
    local who = self:name(r.outsider)
    local caught = Logic.caught(self.votes, r)
    self.caught = caught
    self:page{
        body = self:t(caught and "caught" or "free", who) .. "\n\n" .. self:t("must_pick", who),
        buttons = { { text = self:t("pick_btn", who), callback = function() self:chooseWord() end } },
    }
end

function Barra:chooseWord()
    local r = self.round
    self.options = Logic.options(r, 8, self.rng)
    local buttons = {}
    for _, w in ipairs(self.options) do
        buttons[#buttons + 1] = { text = self.lang == "ar" and (RLM .. w) or w, callback = function() self:finish(w == r.word, w) end }
    end
    self:page{ body = self:t("choose", self:name(r.outsider)), buttons = buttons, columns = 2 }
end

function Barra:finish(picked_correct, picked)
    local r = self.round
    local outcome = Logic.resolve(self.votes, r, picked_correct)
    local pts = Logic.points(r, outcome)
    for p = 1, self.n do self.scores[p] = (self.scores[p] or 0) + pts[p] end
    local who = self:name(r.outsider)
    local lines = {}
    if outcome.outsider_wins then lines[#lines + 1] = self:t("outsider_won", who)
    elseif outcome.caught then lines[#lines + 1] = self:t("others_won", who)
    else lines[#lines + 1] = self:t("escaped", who) end
    lines[#lines + 1] = self:t("word_was", r.word)
    lines[#lines + 1] = ""
    for p = 1, self.n do lines[#lines + 1] = self:t("score", self:name(p), self.scores[p]) end
    self.last_outcome = outcome
    self:page{
        body = table.concat(lines, "\n"),
        buttons = {
            { text = self:t("new_round"), callback = function() self:askCategory() end },
            { text = self:t("exit"), callback = function() PartyUI.close() end },
        },
    }
end

return Barra
