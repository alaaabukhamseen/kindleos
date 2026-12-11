-- KindleOS > Weather: the weather the website sent at the last sync (now, and the next days). The Kindle never calls a
-- weather service; "Update" runs a normal sync, which brings the newest value.
local Blitbuffer = require("ffi/blitbuffer")
local ButtonTable = require("ui/widget/buttontable")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local InputContainer = require("ui/widget/container/inputcontainer")
local LeftContainer = require("ui/widget/container/leftcontainer")
local LineWidget = require("ui/widget/linewidget")
local RightContainer = require("ui/widget/container/rightcontainer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local TitleBar = require("kindleos.uikit").TitleBar -- (with a Back arrow)
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Weather = require("kindleos.weather")
local _ = require("gettext")

local Screen = Device.screen

local WeatherScreen = InputContainer:extend{
    name = "kindleos_weather",
    covers_fullscreen = true,
}

function WeatherScreen.open()
    local s = WeatherScreen:new{}
    UIManager:show(s)
    require("kindleos.refresh").opened("weather")
    return s
end

function WeatherScreen:init()
    self.sw, self.sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.sw, h = self.sh }
    self.titlebar = TitleBar:new{
        width = self.sw, fullscreen = true, title = _("Weather"), with_bottom_line = true,
        close_callback = function() self:onClose() end, show_parent = self,
    }
    self.pad = Screen:scaleBySize(20)
    self.content_h = self.sh - self.titlebar:getHeight()
    self:build()
    self.key_events = Device:hasKeys() and { Close = { { "Back" } } } or {}
end

local function text(str, size, bold, max_width)
    return TextWidget:new{ text = str, face = Font:getFace("cfont", size), bold = bold, max_width = max_width }
end

--- One row of the forecast: day, words, high/low, chance of rain.
function WeatherScreen:day_row(day, today)
    local rh = math.floor(self.sh * 0.062)
    local inner = self.sw - 2 * self.pad
    local c1, c3, c4 = math.floor(inner * 0.30), math.floor(inner * 0.22), math.floor(inner * 0.12)
    local c2 = inner - c1 - c3 - c4
    local function cell(Container, w, widget) return Container:new{ dimen = Geom:new{ w = w, h = rh }, widget } end
    local words = Weather.title_case(day.code, true)
    local temps = string.format("%d° / %d°", day.max, day.min)
    local rain = day.rain and string.format("%d%%", day.rain) or ""
    return HorizontalGroup:new{
        cell(LeftContainer, c1, text(Weather.day_name(day.date, today), 28, day.date == today, c1)),
        cell(LeftContainer, c2, text(words, 26, false, c2)),
        cell(RightContainer, c3, text(temps, 28, false, c3)),
        cell(RightContainer, c4, text(rain, 24, false, c4)),
    }
end

function WeatherScreen:body()
    local w = Weather.current()
    local group = VerticalGroup:new{ align = "left" }
    local inner = self.sw - 2 * self.pad
    if not w then
        group[#group + 1] = VerticalSpan:new{ width = Screen:scaleBySize(40) }
        group[#group + 1] = CenterContainer:new{
            dimen = Geom:new{ w = self.sw, h = math.floor(self.sh * 0.3) },
            TextBoxWidget:new{
                width = inner, alignment = "center", face = Font:getFace("cfont", 30),
                text = _("No weather yet.\n\nOn your website open the Weather card and pick a city, then tap Update here."),
            },
        }
        return group
    end
    local now = os.time()
    local today = os.date("%Y-%m-%d", now)
    group[#group + 1] = VerticalSpan:new{ width = Screen:scaleBySize(16) }
    group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = Screen:scaleBySize(110) },
        text(string.format("%d°C", w.temperature), 90, true) }
    group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = Screen:scaleBySize(46) },
        text(Weather.title_case(w.code, w.is_day), 34, false, inner) }
    if w.place ~= "" then
        group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = Screen:scaleBySize(40) },
            text(w.place, 28, false, inner) }
    end
    if w.updated then
        local age = Weather.ago(now - w.updated)
        group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = Screen:scaleBySize(40) },
            text(string.format(_("Updated %s"), age) .. ((now - w.updated) > 12 * 3600 and _(" (old)") or ""), 24, false, inner) }
    end
    group[#group + 1] = VerticalSpan:new{ width = Screen:scaleBySize(18) }
    if w.daily and #w.daily > 0 then
        for __, day in ipairs(w.daily) do
            group[#group + 1] = LineWidget:new{ dimen = Geom:new{ w = self.sw, h = Screen:scaleBySize(1) }, background = Blitbuffer.COLOR_DARK_GRAY }
            group[#group + 1] = HorizontalGroup:new{ self:pad_span(), self:day_row(day, today) }
        end
        group[#group + 1] = LineWidget:new{ dimen = Geom:new{ w = self.sw, h = Screen:scaleBySize(1) }, background = Blitbuffer.COLOR_DARK_GRAY }
    else
        group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = Screen:scaleBySize(60) },
            text(_("No forecast yet: update the website, then tap Update."), 24, false, inner) }
    end
    return group
end

function WeatherScreen:pad_span()
    return require("ui/widget/horizontalspan"):new{ width = self.pad }
end

function WeatherScreen:build()
    local kh = math.floor(self.sh * 0.075)
    self.buttons = ButtonTable:new{
        width = self.sw, show_parent = self, zero_sep = false,
        buttons = { {
            { text = _("Update (sync now)"), height = kh, font_size = 30, callback = function() self:update() end },
            { text = _("Close"), height = kh, font_size = 30, callback = function() self:onClose() end },
        } },
    }
    local body = self:body()
    local used = self.titlebar:getHeight() + body:getSize().h + self.buttons:getSize().h
    local gap = math.max(0, self.sh - used)
    self.group = VerticalGroup:new{ align = "left", self.titlebar, body, VerticalSpan:new{ width = gap }, self.buttons }
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = self.sw, height = self.sh,
        self.group,
    }
end

--- A normal sync (it pulls the newest weather), then draw again.
function WeatherScreen:update()
    require("kindleos.sync_ui").sync_now(function()
        self:build()
        UIManager:setDirty(self, "ui")
    end)
end

function WeatherScreen:onClose()
    UIManager:close(self)
    UIManager:setDirty("all", "full")
    return true
end

return WeatherScreen
