-- The Hangman screen: the gallows, the word, the wrong letters and a letter keyboard (English or Arabic).
local Blitbuffer = require("ffi/blitbuffer")
local Button = require("ui/widget/button")
local ButtonDialog = require("ui/widget/buttondialog")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InputContainer = require("ui/widget/container/inputcontainer")
local Logic = require("kindleos.hangman.logic")
local Size = require("ui/size")
local TextWidget = require("ui/widget/textwidget")
local TitleBar = require("kindleos.uikit").TitleBar -- (with a Back arrow)
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Words = require("kindleos.hangman.words")
local _ = require("gettext")

local Screen = Device.screen
local floor = math.floor

local RLM = "\u{200F}" -- makes a line of Arabic letters run right to left

-- ---------------------------------------------------------------------------------------------
-- the drawing: gallows always, then one part of the man for each wrong letter
-- ---------------------------------------------------------------------------------------------
local Gallows = InputContainer:extend{ size = 400, wrong = 0 }

function Gallows:init() self.dimen = Geom:new{ w = self.size, h = self.size } end
function Gallows:getSize() return self.dimen end

local function stroke(bb, x1, y1, x2, y2, t)
    local steps = math.max(math.abs(x2 - x1), math.abs(y2 - y1))
    if steps == 0 then bb:paintRect(x1, y1, t, t, Blitbuffer.COLOR_BLACK) return end
    for i = 0, steps do
        local x = x1 + (x2 - x1) * i / steps
        local y = y1 + (y2 - y1) * i / steps
        bb:paintRect(floor(x - t / 2), floor(y - t / 2), t, t, Blitbuffer.COLOR_BLACK)
    end
end

function Gallows:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local s = self.size
    local t = math.max(6, floor(s * 0.025))
    local function px(u) return x + floor(u * s) end
    local function py(u) return y + floor(u * s) end
    -- gallows
    stroke(bb, px(0.08), py(0.94), px(0.62), py(0.94), t)  -- ground
    stroke(bb, px(0.25), py(0.94), px(0.25), py(0.06), t)  -- pole
    stroke(bb, px(0.25), py(0.06), px(0.62), py(0.06), t)  -- beam
    stroke(bb, px(0.25), py(0.22), px(0.38), py(0.06), t)  -- brace
    stroke(bb, px(0.62), py(0.06), px(0.62), py(0.20), t)  -- rope
    local w = self.wrong
    local hx, hy, hr = px(0.62), py(0.28), floor(s * 0.085)
    if w >= 1 then -- head
        bb:paintCircle(hx, hy, hr, Blitbuffer.COLOR_BLACK)
        bb:paintCircle(hx, hy, hr - t, Blitbuffer.COLOR_WHITE)
    end
    local neck, hip = hy + hr, py(0.62)
    if w >= 2 then stroke(bb, hx, neck, hx, hip, t) end                               -- body
    if w >= 3 then stroke(bb, hx, py(0.46), px(0.50), py(0.56), t) end                -- left arm
    if w >= 4 then stroke(bb, hx, py(0.46), px(0.74), py(0.56), t) end                -- right arm
    if w >= 5 then stroke(bb, hx, hip, px(0.50), py(0.82), t) end                     -- left leg
    if w >= 6 then stroke(bb, hx, hip, px(0.74), py(0.82), t) end                     -- right leg
    if w >= 7 then -- eyes: it is over
        local e = floor(hr * 0.35)
        stroke(bb, hx - e - 4, hy - e, hx - 4, hy, 3); stroke(bb, hx - 4, hy - e, hx - e - 4, hy, 3)
        stroke(bb, hx + 4, hy - e, hx + e + 4, hy, 3); stroke(bb, hx + e + 4, hy - e, hx + 4, hy, 3)
    end
end

-- ---------------------------------------------------------------------------------------------
-- the screen
-- ---------------------------------------------------------------------------------------------
local Hangman = InputContainer:extend{
    name = "kindleos_hangman",
    covers_fullscreen = true,
    language = nil,       -- "english" | "arabic" (nil: ask when the screen opens)
    category_index = nil, -- nil = any category
    word = nil,           -- tests can give the word
    category = nil,
}

function Hangman:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.closed = false
    if self.language then self:newWord() else self.game = Logic.new("", "english") end
    self:build()
    require("kindleos.uikit").with_status_swipe(self)
    if not self.language then UIManager:nextTick(function() if not self.closed then self:askLanguage() end end) end
end

function Hangman:newWord()
    local pick = self.word and { word = self.word, category = self.category or "" } or Logic.pick(self.language, self.category_index)
    self.game = Logic.new(pick.word, self.language)
    self.category = pick.category
    self.word = nil -- (a given word is used once)
end

function Hangman:shownWord()
    local g = self.game
    local text = table.concat(Logic.masked(g, Logic.lost(g)), " ")
    return g.language == "arabic" and (RLM .. text) or text
end

function Hangman:statusText()
    local g = self.game
    if #g.letters == 0 then return " " end
    if Logic.won(g) then return _("You got it!") end
    if Logic.lost(g) then return _("Out of tries. The word was shown above.") end
    return string.format(_("Wrong guesses: %d of %d"), g.wrong, Logic.MAX_WRONG)
end

function Hangman:build()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local pad = Screen:scaleBySize(10)
    local g = self.game
    local title = TitleBar:new{
        width = sw, fullscreen = true, title = _("Hangman"), with_bottom_line = true,
        close_callback = function() self:onClose() end, show_parent = self,
    }
    local arabic = g.language == "arabic"
    local category = TextWidget:new{ text = (arabic and RLM or "") .. (self.category or " "), face = Font:getFace("cfont", 26), max_width = sw - 2 * pad }
    local word = TextWidget:new{ text = self:shownWord(), face = Font:getFace("cfont", 48), bold = true, max_width = sw - 2 * pad }
    local status = TextWidget:new{ text = self:statusText(), face = Font:getFace("cfont", 24), max_width = sw - 2 * pad }
    local wrongs = TextWidget:new{ text = (arabic and RLM or "") .. table.concat(g.wrong_letters, "  "), face = Font:getFace("cfont", 28), max_width = sw - 2 * pad }

    -- keyboard
    local letters = Logic.ALPHABET[g.language] or Logic.ALPHABET.english
    local cols = arabic and 8 or 7
    local gap = Screen:scaleBySize(6)
    local bw = floor((sw - 2 * pad - (cols - 1) * gap) / cols)
    local over = Logic.over(g) or #g.letters == 0
    local keys = VerticalGroup:new{ align = "center" }
    self.key_buttons = {}
    for i = 1, #letters, cols do
        local row = HorizontalGroup:new{ align = "center" }
        local last = math.min(i + cols - 1, #letters)
        -- Arabic is read from the right: the first letter of each row goes on the right
        for j = (arabic and last or i), (arabic and i or last), (arabic and -1 or 1) do
            local letter = letters[j]
            local b = Button:new{
                text = letter, width = bw, bordersize = Size.border.button, radius = Screen:scaleBySize(8),
                padding_v = Screen:scaleBySize(8), text_font_size = 28,
                enabled = not over and not g.guessed[letter],
                callback = function() self:guess(letter) end, show_parent = self,
            }
            self.key_buttons[letter] = b
            row[#row + 1] = b
            if j ~= (arabic and i or last) then row[#row + 1] = HorizontalSpan:new{ width = gap } end
        end
        keys[#keys + 1] = row
        keys[#keys + 1] = VerticalSpan:new{ width = gap }
    end
    local bottom = HorizontalGroup:new{ align = "center",
        Button:new{ text = _("New word"), width = floor((sw - 3 * pad) / 2), bordersize = Size.border.thick, radius = Screen:scaleBySize(10),
            text_font_size = 28, callback = function() self:onNewWord() end, show_parent = self },
        HorizontalSpan:new{ width = pad },
        Button:new{ text = _("Language"), width = floor((sw - 3 * pad) / 2), bordersize = Size.border.thick, radius = Screen:scaleBySize(10),
            text_font_size = 28, callback = function() self:askLanguage() end, show_parent = self },
    }
    local used = title:getSize().h + category:getSize().h + word:getSize().h + status:getSize().h + wrongs:getSize().h
        + keys:getSize().h + bottom:getSize().h + 8 * pad
    local gallows_size = math.max(Screen:scaleBySize(120), math.min(sw - 2 * pad, sh - used))
    local gallows = Gallows:new{ size = gallows_size, wrong = g.wrong }
    local function centred(w) return CenterContainer:new{ dimen = Geom:new{ w = sw, h = w:getSize().h + pad }, w } end
    self.word_widget = word
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = sw, height = sh,
        VerticalGroup:new{ align = "center", title, centred(category), centred(gallows), centred(word), centred(status), centred(wrongs),
            keys, VerticalSpan:new{ width = pad }, bottom },
    }
end

function Hangman:refresh()
    self:build()
    UIManager:setDirty(self, "ui")
end

function Hangman:guess(letter)
    local result = Logic.guess(self.game, letter)
    if result ~= "invalid" and result ~= "repeat" then self:refresh() end
    return result
end

function Hangman:onNewWord()
    if not self.language then return self:askLanguage() end
    self:newWord()
    self:refresh()
end

function Hangman:askLanguage()
    local dialog
    local function pick(language) return { text = language == "arabic" and "العربية" or "English", callback = function()
        UIManager:close(dialog)
        self.language, self.category_index = language, nil
        self:newWord()
        self:refresh()
    end } end
    dialog = ButtonDialog:new{ title = _("Choose the language"), buttons = { { pick("arabic"), pick("english") } } }
    UIManager:show(dialog)
end

function Hangman:onClose()
    self.closed = true
    UIManager:close(self)
    UIManager:setDirty("all", "ui")
    return true
end

Hangman.Gallows = Gallows
return Hangman
