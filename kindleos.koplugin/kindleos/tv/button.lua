-- Rounded remote buttons. A tap sends once; holding a button that repeats (arrows, volume, delete...) keeps sending
-- about four times a second until the finger lifts (and stops by itself after 10 seconds, so a lost "lift" cannot run away).
local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InputContainer = require("ui/widget/container/inputcontainer")
local Size = require("ui/size")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")

local Screen = Device.screen

local RB = InputContainer:extend{
    label = "", ghost = false, sub = nil, size = 30, width = 0, height = 0, on_press = nil, repeatable = false, dark = false,
}
RB.REPEAT_EVERY, RB.REPEAT_MAX = 0.25, 40

function RB:init()
    self.dimen = Geom:new{ w = self.width, h = self.height }
    local fg = self.dark and Blitbuffer.COLOR_WHITE or Blitbuffer.COLOR_BLACK
    local text = TextWidget:new{ text = self.label, face = Font:getFace("cfont", self.size), bold = true, fgcolor = fg, max_width = self.width - 12 }
    local content = text
    if self.sub then -- a smaller second line under the label
        local sub = TextWidget:new{ text = self.sub, face = Font:getFace("cfont", math.max(16, self.size - 8)), fgcolor = fg, max_width = self.width - 12 }
        content = require("ui/widget/verticalgroup"):new{ align = "center", text, sub }
    end
    self.frame = FrameContainer:new{
        bordersize = self.ghost and 0 or Size.border.thick, radius = Screen:scaleBySize(16), padding = 0, margin = 0,
        background = self.dark and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE,
        CenterContainer:new{ dimen = Geom:new{ w = self.width - 2 * Size.border.thick, h = self.height - 2 * Size.border.thick }, content },
    }
    self[1] = self.frame
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = self.dimen } },
        Hold = { GestureRange:new{ ges = "hold", range = self.dimen } },
        HoldRelease = { GestureRange:new{ ges = "hold_release", range = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() } } },
    }
end

function RB:onTap()
    self.frame.invert = true
    UIManager:setDirty(self, "fast", self.dimen)
    UIManager:scheduleIn(0.12, function()
        self.frame.invert = false
        UIManager:setDirty(self, "ui", self.dimen)
    end)
    if self.on_press then self.on_press() end
    return true
end

function RB:onHold()
    if not self.repeatable or not self.on_press then return true end
    self.repeats = 0
    self.tick = function()
        if not self.repeats then return end
        self.repeats = self.repeats + 1
        if self.repeats > RB.REPEAT_MAX then self.repeats = nil; return end
        self.on_press(true)
        UIManager:scheduleIn(RB.REPEAT_EVERY, self.tick)
    end
    self.tick()
    return true
end

function RB:onHoldRelease()
    self:stop()
    return true
end

function RB:stop()
    self.repeats = nil
    if self.tick then UIManager:unschedule(self.tick) end
end

function RB:onCloseWidget() self:stop() end

--- A row of buttons side by side. specs = { {label=, size=, on_press=, repeatable=, dark=, weight=1}, ... }
function RB.row(specs, total_w, height, gap)
    local weight_sum = 0
    for __, s in ipairs(specs) do weight_sum = weight_sum + (s.weight or 1) end
    local usable = total_w - gap * (#specs - 1)
    local group, buttons = HorizontalGroup:new{}, {}
    for i, s in ipairs(specs) do
        local w = math.floor(usable * (s.weight or 1) / weight_sum)
        local b = RB:new{ ghost = s.ghost, label = s.label, sub = s.sub, size = s.size or 30, width = w, height = height, on_press = s.on_press, repeatable = s.repeatable, dark = s.dark }
        group[#group + 1] = b
        buttons[#buttons + 1] = b
        if i < #specs then group[#group + 1] = HorizontalSpan:new{ width = gap } end
    end
    return group, buttons
end

return RB
