-- KindleOS > Tools > Days between dates: type two dates, see the days, weeks, years-months-days and weekdays between.
local Blitbuffer = require("ffi/blitbuffer")
local ButtonTable = require("ui/widget/buttontable")
local Dates = require("kindleos.tools.dates")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TitleBar = require("kindleos.uikit").TitleBar -- (with a Back arrow)
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("gettext")

local Screen = Device.screen

local DatesScreen = InputContainer:extend{
    name = "kindleos_dates",
    covers_fullscreen = true,
    is_always_active = true,
    selected = 2, -- 1 = From, 2 = To
}

function DatesScreen.open()
    local s = DatesScreen:new{}
    UIManager:show(s)
    require("kindleos.refresh").opened("dates")
    return s
end

local function today_digits()
    local t = os.date("*t")
    return string.format("%04d%02d%02d", t.year, t.month, t.day)
end

function DatesScreen:init()
    self.sw, self.sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.sw, h = self.sh }
    self.fields = { today_digits(), today_digits() }
    self.titlebar = TitleBar:new{
        width = self.sw, fullscreen = true, title = _("Days between dates"), with_bottom_line = true,
        close_callback = function() self:onClose() end, show_parent = self,
    }
    self.holder = FrameContainer:new{ bordersize = 0, padding = 0, margin = 0, width = self.sw, VerticalSpan:new{ width = 1 } }
    self.result_h = math.floor(self.sh * 0.30)
    self.result = FrameContainer:new{ bordersize = 0, padding = 0, margin = 0, width = self.sw, height = self.result_h, VerticalSpan:new{ width = 1 } }
    self:build()
    self:update()
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = self.sw, height = self.sh,
        VerticalGroup:new{ align = "left", self.titlebar, self.holder, self.result, self.keypad },
    }
    self.key_events = Device:hasKeys() and { Close = { { "Back" } } } or {}
end

--- The typed digits as "2026-12-0_", and the date if it is complete and real.
function DatesScreen:field(i)
    local digits = self.fields[i]
    local padded = digits .. ("_"):rep(8 - #digits)
    local text = padded:sub(1, 4) .. "-" .. padded:sub(5, 6) .. "-" .. padded:sub(7, 8)
    if #digits == 8 then
        local y, m, d = Dates.parse(digits)
        if y then return text, { y, m, d } end
        return text, nil, true
    end
    return text
end

function DatesScreen:press(key)
    local i = self.selected
    local digits = self.fields[i]
    if key == "⌫" then self.fields[i] = digits:sub(1, -2)
    elseif key == "Clear" then self.fields[i] = ""
    elseif key == "Today" then self.fields[i] = today_digits()
    elseif key == "Swap" then self.fields[1], self.fields[2] = self.fields[2], self.fields[1]
    elseif key == "Next" then self.selected = 3 - i
    else
        if #digits >= 8 then digits = "" end -- typing on a finished date starts it again
        self.fields[i] = digits .. key
        if #self.fields[i] == 8 and select(2, self:field(i)) then self.selected = 3 - i end
    end
    self:build()
    self[1][1][2] = self.holder
    self[1][1][4] = self.keypad
    self:update()
end

function DatesScreen:build()
    local h = math.floor(self.sh * 0.062)
    local overhead = require("kindleos.tools.ui").row_overhead()
    local function field_button(i, label)
        local text, date, bad = self:field(i)
        local wd = date and (" " .. _(Dates.WEEKDAYS[Dates.weekday(date[1], date[2], date[3])]):sub(1, 3)) or (bad and "  ?" or "")
        return { text = (self.selected == i and "▶ " or "   ") .. label .. "   " .. text .. wd, height = h, font_size = 30,
            font_bold = self.selected == i, align = "left", callback = function() self.selected = i; self:redo() end }
    end
    self.holder[1] = ButtonTable:new{
        width = self.sw, show_parent = self, zero_sep = false,
        buttons = { { field_button(1, _("From")) }, { field_button(2, _("To")) } },
    }
    local kh = math.floor(self.sh * 0.07) - overhead
    local function k(text) return { text = text, height = kh, font_size = 30, font_bold = not text:match("^%d$"), callback = function() self:press(text) end } end
    self.keypad = ButtonTable:new{
        width = self.sw, show_parent = self, zero_sep = false,
        buttons = {
            { k("7"), k("8"), k("9"), k("⌫") },
            { k("4"), k("5"), k("6"), k("Today") },
            { k("1"), k("2"), k("3"), k("Swap") },
            { k("0"), k("Clear"), k("Next") },
        },
    }
end

function DatesScreen:redo()
    self:build()
    self[1][1][2] = self.holder
    self[1][1][4] = self.keypad
    self:update()
end

function DatesScreen:update()
    local _t1, a = self:field(1)
    local _t2, b = self:field(2)
    local lines = {}
    if a and b then
        local r = Dates.between(a, b)
        local n = math.abs(r.days)
        lines[#lines + 1] = string.format("%d %s", n, n == 1 and _("day") or _("days"))
        lines[#lines + 1] = string.format(_("%d weeks and %d days"), r.weeks, r.extra_days)
        lines[#lines + 1] = string.format(_("%d years, %d months, %d days"), r.years, r.months, r.rem_days)
        lines[#lines + 1] = string.format(_("%d weekdays (Monday to Friday)"), r.weekdays)
        lines[#lines + 1] = string.format(_("Counting both dates: %d days"), n + 1)
        if r.sign < 0 then lines[#lines + 1] = _("The second date is before the first.") end
    else
        lines[1] = _("Type two dates: year, month, day.")
    end
    local face = Font:getFace("cfont", 30)
    local group = VerticalGroup:new{ align = "left", VerticalSpan:new{ width = Screen:scaleBySize(8) } }
    for i, line in ipairs(lines) do
        group[#group + 1] = TextBoxWidget:new{
            text = line, width = self.sw - 2 * Screen:scaleBySize(20), bold = (i == 1 and a ~= nil and b ~= nil),
            face = i == 1 and a and b and Font:getFace("cfont", 44) or face,
        }
    end
    self.result[1] = group
    self.lines = lines
    UIManager:setDirty(self, "ui")
    require("kindleos.refresh").tick("dates")
end

function DatesScreen:onClose()
    UIManager:close(self)
    UIManager:setDirty("all", "full")
    return true
end

return DatesScreen
