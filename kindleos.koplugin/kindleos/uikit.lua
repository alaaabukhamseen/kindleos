-- Small shared look for KindleOS screens: big icon tiles, section headers. Icons are glyphs from the symbol font that
-- ships with KOReader (it is a fallback font, so they work in any TextWidget).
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
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")

local Screen = Device.screen

local UIKit = {}

--- KindleOS's title bar: KOReader's, plus a "back" arrow in the top-left corner that does what the X does
--- (so every KindleOS screen has Back in the same place). A screen that uses that corner for itself keeps it.
UIKit.TitleBar = require("ui/widget/titlebar"):extend{}
function UIKit.TitleBar:init()
    if self.close_callback and not self.left_icon and self.kindleos_back ~= false then
        self.left_icon = "chevron.left"
        self.left_icon_tap_callback = self.close_callback
    end
    require("ui/widget/titlebar").init(self)
end

UIKit.icons = {
    book = "\u{f02d}", image = "\u{f03e}", sync = "\u{f021}", gamepad = "\u{f11b}", cog = "\u{f013}",
    download = "\u{f019}", cloud = "\u{f0c2}", home = "\u{f015}", list = "\u{f03a}", folder = "\u{f07b}",
    check = "\u{f00c}", clock = "\u{f017}", file = "\u{f15b}", moon = "\u{f186}", wifi = "\u{f1eb}", puzzle = "\u{f12e}", star = "\u{f005}", terminal = "\u{f120}", wrench = "\u{f0ad}", tv = "\u{f26c}",
    sliders = "\u{f1de}", briefcase = "\u{f0b1}", folder_open = "\u{f07c}", lock = "\u{f023}", info = "\u{f05a}",
}

--- A big tappable tile: an icon above a label, with a rounded border. opts: icon, label, width, height, callback.
local Tile = InputContainer:extend{ icon = "", label = "", width = 0, height = 0, callback = nil }

function Tile:init()
    self.dimen = Geom:new{ w = self.width, h = self.height }
    local icon = TextWidget:new{ text = self.icon, face = Font:getFace("cfont", 32) }
    local label = TextWidget:new{ text = self.label, face = Font:getFace("cfont", 24), bold = true, max_width = self.width - 20 }
    local inner = CenterContainer:new{
        dimen = Geom:new{ w = self.width - 2 * Size.border.thick, h = self.height - 2 * Size.border.thick },
        VerticalGroup:new{ align = "center", icon, VerticalSpan:new{ width = Screen:scaleBySize(2) }, label },
    }
    self.frame = FrameContainer:new{
        bordersize = Size.border.thick, radius = Screen:scaleBySize(14), padding = 0, margin = 0,
        background = Blitbuffer.COLOR_WHITE, inner,
    }
    self[1] = self.frame
    self.ges_events = { Tap = { GestureRange:new{ ges = "tap", range = self.dimen } } }
end

function Tile:onTap()
    -- a second tap while the first is still flashing would open everything twice (two dialogs stacked)
    if self.busy then return true end
    self.busy = true
    -- a quick inverted flash so the tap is visible on e-ink
    self.frame.invert = true
    UIManager:setDirty(self, "fast", self.dimen)
    UIManager:scheduleIn(0.15, function()
        self.frame.invert = false
        self.busy = false
        UIManager:setDirty(self, "ui", self.dimen)
        if self.callback then self.callback() end
    end)
    return true
end

UIKit.Tile = Tile

--- A wide tappable row: an icon on the left, a title and a smaller line, and something short on the right
--- (a percentage, "Finished", ...). Same quick inverted flash as a tile. opts: icon, title, subtitle, right, width, height, callback.
local Row = InputContainer:extend{ icon = "", title = "", subtitle = "", right = "", width = 0, height = 0, callback = nil }

function Row:init()
    self.dimen = Geom:new{ w = self.width, h = self.height }
    local inner_h = self.height - 2 * Size.border.thick
    local gap = Screen:scaleBySize(10)
    local icon_w = Screen:scaleBySize(56)
    local right_w = Screen:scaleBySize(88)
    local text_w = math.max(40, self.width - 2 * Size.border.thick - icon_w - right_w - 2 * gap)
    local icon = TextWidget:new{ text = self.icon, face = Font:getFace("cfont", 40) }
    self.title_w = TextWidget:new{ text = self.title, face = Font:getFace("cfont", 28), bold = true, max_width = text_w }
    self.subtitle_w = TextWidget:new{ text = self.subtitle, face = Font:getFace("cfont", 22), max_width = text_w }
    self.right_w = TextWidget:new{ text = self.right, face = Font:getFace("cfont", 26), bold = true }
    local inner = HorizontalGroup:new{
        align = "center",
        CenterContainer:new{ dimen = Geom:new{ w = icon_w, h = inner_h }, icon },
        HorizontalSpan:new{ width = gap },
        CenterContainer:new{ dimen = Geom:new{ w = text_w, h = inner_h },
            VerticalGroup:new{ align = "left", self.title_w, VerticalSpan:new{ width = Screen:scaleBySize(4) }, self.subtitle_w } },
        HorizontalSpan:new{ width = gap },
        CenterContainer:new{ dimen = Geom:new{ w = right_w, h = inner_h }, self.right_w },
    }
    self.frame = FrameContainer:new{
        bordersize = Size.border.thick, radius = Screen:scaleBySize(14), padding = 0, margin = 0,
        background = Blitbuffer.COLOR_WHITE, inner,
    }
    self[1] = self.frame
    self.ges_events = { Tap = { GestureRange:new{ ges = "tap", range = self.dimen } } }
end

function Row:onTap()
    if self.busy then return true end
    self.busy = true
    self.frame.invert = true
    UIManager:setDirty(self, "fast", self.dimen)
    UIManager:scheduleIn(0.15, function()
        self.frame.invert = false
        self.busy = false
        UIManager:setDirty(self, "ui", self.dimen)
        if self.callback then self.callback() end
    end)
    return true
end

UIKit.Row = Row

--- A section label like "SHELVES", in small bold text with a rule under it.
function UIKit.heading(text, width)
    return VerticalGroup:new{
        TextWidget:new{ text = text, face = Font:getFace("cfont", 22), bold = true, max_width = width },
        VerticalSpan:new{ width = Screen:scaleBySize(4) },
        FrameContainer:new{ bordersize = 0, padding = 0, margin = 0, background = Blitbuffer.COLOR_BLACK,
            width = width, height = Size.line.medium, VerticalSpan:new{ width = 0 } },
    }
end

--- Swipe down from the top (or up from the bottom) shows the status panel on this screen; every other swipe goes to the
--- screen's own onSwipe as before. Call once at the end of a screen's init. (The new screens use this.)
function UIKit.with_status_swipe(widget)
    local full = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    widget.ges_events = widget.ges_events or {}
    widget.ges_events.Swipe = { GestureRange:new{ ges = "swipe", range = full } }
    local own = widget.onSwipe
    widget.onSwipe = function(self_, arg, ges)
        if require("kindleos.statuspanel").maybe_show(ges) then return true end
        if own then return own(self_, arg, ges) end
    end
end

return UIKit
