-- برا السالفة on one Kindle: pass it around to see the word, talk, then vote on it. Every page is a PartyUI page.
local Logic = require("alaaos.barra.logic")
local PartyUI = require("alaaos.partyui")
local UIManager = require("ui/uimanager")

local Barra = {}
Barra.__index = Barra

local RLM = "\u{200F}"
local function ar(s) return RLM .. (s:gsub("\n", "\n" .. RLM)) end -- every line runs right to left (punctuation stays at the end)

local TITLE = ar("برا السالفة")

--- Start the game (asks for the number of players, then the category). opts (for tests): players, category_index, rng, then it goes straight to the deal.
function Barra.start(opts)
    opts = opts or {}
    local self = setmetatable({ scores = {}, rng = opts.rng }, Barra)
    if opts.players then
        self.n = opts.players
        self.category_index = opts.category_index
        self:deal()
    else
        self:askPlayers()
    end
    return self
end

function Barra:page(p)
    p.title = TITLE
    p.leave_text = ar("تبي تطلع من اللعبة؟")
    return PartyUI.show(p)
end

function Barra:askPlayers()
    local buttons = {}
    for n = Logic.MIN_PLAYERS, Logic.MAX_PLAYERS do
        buttons[#buttons + 1] = { text = tostring(n), callback = function() self.n = n; self:askCategory() end }
    end
    PartyUI.show{ title = TITLE, body = ar("كم لاعب؟"), buttons = buttons, columns = 4, button_size = 36 }
end

function Barra:askCategory()
    local buttons = { { text = ar("عشوائي"), callback = function() self.category_index = nil; self:deal() end } }
    for i, c in ipairs(Logic.CATEGORIES) do
        buttons[#buttons + 1] = { text = ar(c.name), callback = function() self.category_index = i; self:deal() end }
    end
    PartyUI.show{ title = TITLE, body = ar("اختر الموضوع"), buttons = buttons, columns = 2 }
end

function Barra:deal()
    for p = 1, self.n do self.scores[p] = self.scores[p] or 0 end
    self.round = Logic.deal(self.n, self.category_index, self.rng)
    self.votes = {}
    self:passTo(1)
end

-- "pass the Kindle to player p", then show their card
function Barra:passTo(p)
    self:page{
        body = ar(string.format("أعطِ الجوال للاعب %d\nلا أحد غيره يشوف الشاشة", p)),
        buttons = { { text = ar("أنا لاعب " .. p .. " — أظهر"), callback = function() self:showCard(p) end } },
    }
end

function Barra:showCard(p)
    local card = Logic.card(self.round, p)
    local body
    if card.outside then
        body = ar("أنت برا السالفة!\nالموضوع: " .. card.category .. "\nحاول تعرف الكلمة من كلامهم ولا تنكشف")
    else
        body = ar("الموضوع: " .. card.category .. "\nالكلمة: " .. card.word .. "\n\nلا تقولها، لمّح بس")
    end
    self:page{
        body = body, body_size = 38,
        buttons = { { text = ar(p < self.n and "إخفاء وتمرير للي بعدك" or "إخفاء — ابدأوا النقاش"), callback = function()
            if p < self.n then self:passTo(p + 1) else self:discuss() end
        end } },
    }
end

function Barra:discuss()
    self:page{
        body = ar("الموضوع: " .. self.round.category .. "\n\nكل واحد يلمّح للكلمة بجملة وحدة بدون ما يقولها\nوبعدين نصوّت على مين برا السالفة"),
        buttons = { { text = ar("ابدأ التصويت"), callback = function() self:voterPass(1) end } },
    }
end

function Barra:voterPass(p)
    self:page{
        body = ar(string.format("التصويت السري\nأعطِ الجوال للاعب %d", p)),
        buttons = { { text = ar("أنا لاعب " .. p .. " — أصوّت"), callback = function() self:voteScreen(p) end } },
    }
end

function Barra:voteScreen(p)
    local buttons = {}
    for q = 1, self.n do
        if q ~= p then
            buttons[#buttons + 1] = { text = ar("لاعب " .. q), callback = function()
                self.votes[p] = q
                if p < self.n then self:voterPass(p + 1) else self:results() end
            end }
        end
    end
    self:page{ body = ar(string.format("لاعب %d: مين برا السالفة؟", p)), buttons = buttons, columns = 2 }
end

function Barra:results()
    local counts, top = Logic.tally(self.votes, self.n)
    local lines = {}
    for p = 1, self.n do lines[#lines + 1] = string.format("لاعب %d: %d", p, counts[p]) end
    local verdict
    if #top == 1 then verdict = string.format("أكثر واحد أخذ أصوات: لاعب %d", top[1]) else verdict = "تعادل في الأصوات!" end
    self:page{
        body = ar(table.concat(lines, "\n") .. "\n\n" .. verdict),
        buttons = { { text = ar("اكشف مين برا السالفة"), callback = function() self:reveal() end } },
    }
end

function Barra:reveal()
    local r = self.round
    local caught = Logic.caught(self.votes, r)
    if caught then
        self:page{
            body = ar(string.format("انكشف! برا السالفة هو لاعب %d\nلاعب %d: خمّن الكلمة بصوت عالي\n\nالكلمة الصحيحة: %s", r.outsider, r.outsider, r.word)),
            buttons = {
                { text = ar("خمّنها صح"), callback = function() self:finish(true) end },
                { text = ar("ما عرفها"), callback = function() self:finish(false) end },
            },
        }
    else
        self:finish(false)
    end
end

function Barra:finish(guessed)
    local r = self.round
    local outcome = Logic.resolve(self.votes, r, guessed)
    local pts = Logic.points(r, outcome)
    for p = 1, self.n do self.scores[p] = (self.scores[p] or 0) + pts[p] end
    local lines = {}
    if outcome.outsider_wins then
        lines[#lines + 1] = string.format("فاز برا السالفة (لاعب %d)!", r.outsider)
    else
        lines[#lines + 1] = string.format("فاز الباقين! برا السالفة كان لاعب %d", r.outsider)
    end
    lines[#lines + 1] = "الكلمة كانت: " .. r.word
    lines[#lines + 1] = ""
    for p = 1, self.n do lines[#lines + 1] = string.format("لاعب %d: %d نقطة", p, self.scores[p]) end
    self.last_outcome = outcome
    self:page{
        body = ar(table.concat(lines, "\n")),
        buttons = {
            { text = ar("جولة جديدة"), callback = function() self:askCategory() end },
            { text = ar("خروج"), callback = function() PartyUI.close() end },
        },
    }
end

return Barra
