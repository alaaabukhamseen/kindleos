-- KindleOS > Tools > Calculator: big touch keys, the expression on top and the answer under it.
local Blitbuffer = require("ffi/blitbuffer")
local ButtonTable = require("ui/widget/buttontable")
local Calc = require("kindleos.tools.calc")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local InputContainer = require("ui/widget/container/inputcontainer")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local TitleBar = require("kindleos.uikit").TitleBar -- (with a Back arrow)
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("gettext")

local Screen = Device.screen

local Calculator = InputContainer:extend{
    name = "kindleos_calculator",
    covers_fullscreen = true,
    is_always_active = true,
    expr = "", fresh = false, ans = nil, shown = nil, error = nil,
}

local OPERATORS = { ["+"] = true, ["−"] = true, ["×"] = true, ["÷"] = true, ["^"] = true, ["%"] = true, ["!"] = true }
local FUNCTION_ENDINGS = { "sin(", "cos(", "tan(", "ln(", "log(", "√(", "asin(", "acos(", "atan(" }

function Calculator.open()
    local c = Calculator:new{}
    UIManager:show(c)
    require("kindleos.refresh").opened("calculator")
    return c
end

function Calculator:init()
    self.sw, self.sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.sw, h = self.sh }
    self.degrees = G_reader_settings:nilOrTrue("kindleos_calc_degrees")
    self.titlebar = TitleBar:new{
        width = self.sw, fullscreen = true, title = _("Calculator"), with_bottom_line = true,
        close_callback = function() self:onClose() end, show_parent = self,
    }
    self.display_h = Screen:scaleBySize(190)
    self.display = FrameContainer:new{ bordersize = 0, padding = 0, margin = 0, width = self.sw, height = self.display_h, VerticalSpan:new{ width = 1 } }
    self:buildKeys()
    self:updateDisplay()
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = self.sw, height = self.sh,
        VerticalGroup:new{ align = "left", self.titlebar, self.display, self.keys },
    }
    self.key_events = Device:hasKeys() and { Close = { { "Back" } } } or {}
end

--- What a key does. `key` is the text of the button.
function Calculator:press(key)
    local e = self.expr
    self.error = nil
    if key == "C" then
        self.expr, self.fresh, self.history = "", false, nil
    elseif key == "⌫" then
        if self.fresh then self.expr, self.fresh = "", false
        else
            for __, f in ipairs(FUNCTION_ENDINGS) do
                if e:sub(-#f) == f then self.expr = e:sub(1, -#f - 1); return self:updateDisplay() end
            end
            -- remove one whole letter (some keys are 2 or 3 bytes long)
            local cut = e:match("^(.*)[%z\1-\127\194-\244][\128-\191]*$") or ""
            self.expr = cut
        end
    elseif key == "=" then
        local v, err = Calc.eval(e, { degrees = self.degrees, ans = self.ans })
        if v then
            self.history = e .. " ="
            self.ans = v
            self.expr = Calc.format(v)
            self.fresh = true
        else
            self.error = (err and err ~= "") and err or nil
        end
    elseif key == "DEG" or key == "RAD" then
        self.degrees = not self.degrees
        G_reader_settings:saveSetting("kindleos_calc_degrees", self.degrees)
        self:buildKeys()
        self[1][1][3] = self.keys
        UIManager:setDirty(self, "ui")
    else
        local insert = key
        if key == "x²" then insert = "^2"
        elseif key == "1/x" then
            -- 1 over what is on screen
            if e == "" then return end
            self.expr = "1÷(" .. e .. ")"; self.fresh = false; return self:updateDisplay()
        elseif key == "sin" or key == "cos" or key == "tan" or key == "ln" or key == "log" or key == "√" then insert = key .. "("
        elseif key == "Ans" then insert = "ans"
        end
        if self.fresh then
            -- after "=": an operator goes on with the answer, anything else starts a new calculation
            if not OPERATORS[insert] then self.expr = "" end
            self.fresh = false
        end
        self.expr = self.expr .. insert
    end
    self:updateDisplay()
end

--- The answer if what is typed so far already makes sense (shown in grey under the expression).
function Calculator:preview()
    if self.expr == "" or self.fresh then return nil end
    if self.expr:match("^[%d%.]+$") then return nil end -- just a number: nothing to work out
    local v = Calc.eval(self.expr, { degrees = self.degrees, ans = self.ans })
    return v and Calc.format(v) or nil
end

function Calculator:updateDisplay()
    local w = self.sw - 2 * Screen:scaleBySize(20)
    local lines = VerticalGroup:new{ align = "right" }
    local pad = Screen:scaleBySize(8)
    local small = Font:getFace("cfont", 26)
    lines[#lines + 1] = VerticalSpan:new{ width = pad }
    lines[#lines + 1] = TextBoxWidget:new{
        text = self.history or " ", face = small, width = w, alignment = "right", fgcolor = Blitbuffer.COLOR_DARK_GRAY,
    }
    local text = self.expr ~= "" and self.expr or "0"
    -- a long expression gets a smaller font so it still fits on one or two lines
    local size = #text > 24 and 30 or (#text > 14 and 40 or 52)
    lines[#lines + 1] = TextBoxWidget:new{ text = text, face = Font:getFace("cfont", size), width = w, alignment = "right", bold = true }
    local sub = self.error or self:preview()
    lines[#lines + 1] = TextBoxWidget:new{
        text = sub and ((self.error and "" or "= ") .. sub) or " ", face = Font:getFace("cfont", 30), width = w, alignment = "right",
        fgcolor = self.error and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_DARK_GRAY,
    }
    self.display[1] = lines
    self.shown = text
    UIManager:setDirty(self, "ui", Geom:new{ x = 0, y = self.titlebar:getSize().h, w = self.sw, h = self.display_h })
    require("kindleos.refresh").tick("calculator")
end

function Calculator:buildKeys()
    local rows_def = {
        { "sin", "cos", "tan", "ln", "log" },
        { "√", "x²", "^", "π", self.degrees and "DEG" or "RAD" },
        { "(", ")", "%", "Ans", "⌫" },
        { "7", "8", "9", "÷", "C" },
        { "4", "5", "6", "×", "−" },
        { "1", "2", "3", "+", "=" },
        { "0", ".", "e", "!", "1/x" },
    }
    local key_h = math.floor((self.sh - self.titlebar:getSize().h - self.display_h) / #rows_def) - require("kindleos.tools.ui").row_overhead()
    local buttons = {}
    for __, row in ipairs(rows_def) do
        local r = {}
        for __, k in ipairs(row) do
            local numeric = k:match("^%d$") or k == "."
            r[#r + 1] = {
                text = k, height = key_h, font_size = (k == "=") and 40 or 30, font_bold = (numeric == nil),
                callback = function() self:press(k) end,
            }
        end
        buttons[#buttons + 1] = r
    end
    self.keys = ButtonTable:new{ width = self.sw, buttons = buttons, show_parent = self, zero_sep = false }
end

function Calculator:onClose()
    UIManager:close(self)
    UIManager:setDirty("all", "full")
    return true
end

return Calculator
