-- KindleOS > Tools > Reading stats. Big numbers: today, this week, this month, streak, books finished, and a 7-day bar chart.
local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local InputContainer = require("ui/widget/container/inputcontainer")
local LineWidget = require("ui/widget/linewidget")
local RB = require("kindleos.tv.button")
local Stats = require("kindleos.stats")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local TitleBar = require("kindleos.uikit").TitleBar -- (with a Back arrow)
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local _ = require("gettext")

local Screen = Device.screen

local StatsScreen = InputContainer:extend{ name = "kindleos_stats", covers_fullscreen = true }

function StatsScreen.open(path)
    local s = StatsScreen:new{ path = path }
    UIManager:show(s)
    require("kindleos.refresh").opened("other") -- (the whole screen, not only the corner that was tapped)
    return s
end

function StatsScreen:init()
    self.sw, self.sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.sw, h = self.sh }
    self.titlebar = TitleBar:new{
        width = self.sw, fullscreen = true, title = _("Reading stats"), with_bottom_line = true,
        close_callback = function() self:onClose() end, show_parent = self,
    }
    self.data, self.error = Stats.summary(self.path)
    self.buttons = {}
    self:build()
    self.key_events = Device:hasKeys() and { Close = { { "Back" } } } or {}
end

local function big(label, value, w, h)
    local num = TextWidget:new{ text = value, face = Font:getFace("cfont", 44), bold = true, max_width = w - 16 }
    local lab = TextWidget:new{ text = label, face = Font:getFace("cfont", 22), max_width = w - 16 }
    return FrameContainer:new{ bordersize = 2, radius = Screen:scaleBySize(14), padding = 0, margin = 0, width = w, height = h,
        CenterContainer:new{ dimen = Geom:new{ w = w - 4, h = h - 4 }, VerticalGroup:new{ align = "center", num, lab } } }
end

function StatsScreen:build()
    local pad, gap = Screen:scaleBySize(16), Screen:scaleBySize(12)
    local inner = self.sw - 2 * pad
    local group = VerticalGroup:new{ align = "left", self.titlebar, VerticalSpan:new{ width = gap } }
    local d = self.data
    if not d then
        group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = math.floor(self.sh * 0.5) },
            TextBoxWidget:new{ width = inner, alignment = "center", face = Font:getFace("cfont", 26), text = self.error or _("No data.") } }
    else
        local cw, ch = math.floor((inner - gap) / 2), math.floor(self.sh * 0.125)
        local function pair(a, b)
            group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = ch },
                HorizontalGroup:new{ big(a[1], a[2], cw, ch), HorizontalSpan:new{ width = gap }, big(b[1], b[2], cw, ch) } }
            group[#group + 1] = VerticalSpan:new{ width = gap }
        end
        pair({ _("Today"), Stats.minutes_text(d.today) }, { _("Last 7 days"), Stats.minutes_text(d.week) })
        pair({ _("Last 30 days"), Stats.minutes_text(d.month) }, { _("Reading streak"), d.streak .. (d.streak == 1 and _(" day") or _(" days")) })
        pair({ _("Books finished"), tostring(d.finished) }, { _("Books tracked"), tostring(d.books) })
        -- 7-day bars, oldest on the left
        local max = 1
        for _, s in ipairs(d.per_day) do if s > max then max = s end end
        local bar_area_h, bw = math.floor(self.sh * 0.13), math.floor((inner - 6 * 8) / 7)
        local bars = HorizontalGroup:new{ align = "bottom" }
        for i, s in ipairs(d.per_day) do
            local h = math.max(4, math.floor(bar_area_h * s / max))
            bars[#bars + 1] = VerticalGroup:new{ align = "center",
                LineWidget:new{ background = Blitbuffer.COLOR_BLACK, dimen = Geom:new{ w = bw, h = h } },
                TextWidget:new{ text = os.date("%a", os.time() - (7 - i) * 86400):sub(1, 2), face = Font:getFace("cfont", 18) } }
            if i < 7 then bars[#bars + 1] = HorizontalSpan:new{ width = 8 } end
        end
        group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = bar_area_h + Screen:scaleBySize(30) }, bars }
        if #d.top > 0 then
            local lines = {}
            for i, t in ipairs(d.top) do lines[#lines + 1] = string.format("%d. %s  (%s)", i, t.title or "?", Stats.minutes_text(t.seconds)) end
            group[#group + 1] = VerticalSpan:new{ width = gap }
            group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = math.floor(self.sh * 0.14) },
                TextBoxWidget:new{ width = inner, face = Font:getFace("cfont", 22), text = _("Most read this month") .. "\n" .. table.concat(lines, "\n") } }
        end
    end
    local bar_h = math.floor(self.sh * 0.07)
    local row, btns = RB.row({ { label = _("Close"), size = 28, on_press = function() self:onClose() end } }, inner, bar_h, gap)
    self.buttons = btns
    group[#group + 1] = VerticalSpan:new{ width = gap }
    group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = bar_h }, row }
    self[1] = FrameContainer:new{ background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = self.sw, height = self.sh, group }
end

function StatsScreen:onClose()
    for _, b in ipairs(self.buttons) do b:stop() end
    UIManager:close(self)
    UIManager:setDirty("all", "full")
    return true
end

return StatsScreen
