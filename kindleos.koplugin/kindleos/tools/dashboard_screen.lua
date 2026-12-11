-- KindleOS > Tools > Dashboard. One calm screen: the time, the date, battery, weather, the book you are reading and
-- how long you read today. The clock updates once a minute (not every second: that would drain the battery).
local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Continue = require("kindleos.continue")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local InputContainer = require("ui/widget/container/inputcontainer")
local Power = require("kindleos.power")
local RB = require("kindleos.tv.button")
local Stats = require("kindleos.stats")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Weather = require("kindleos.weather")
local _ = require("gettext")

local Screen = Device.screen

local Dashboard = InputContainer:extend{ name = "kindleos_dashboard", covers_fullscreen = true }

--- Everything the screen shows, as plain text. `now` and `stats_path` are for tests.
function Dashboard.facts(now, stats_path)
    now = now or os.time()
    local f = { time = os.date("%H:%M", now), date = os.date("%A, %d %B %Y", now) }
    local b = Power.read()
    f.battery = b and string.format("%d%%%s", b.percent, b.charging and " (charging)" or "") or _("unknown")
    f.weather = Weather.line(now) or _("No weather yet. Sync with the website.")
    local book = Continue.current()
    if book then
        f.book = book.title
        f.progress = book.percent and string.format("%d%% read", math.floor(book.percent * 100 + 0.5)) or ""
    else
        f.book, f.progress = _("No book started yet"), ""
    end
    local s = Stats.summary(stats_path, now)
    f.today = s and Stats.minutes_text(s.today) or "0m"
    f.streak = s and s.streak or 0
    return f
end

function Dashboard.open(stats_path)
    local s = Dashboard:new{ stats_path = stats_path }
    UIManager:show(s)
    require("kindleos.refresh").opened("other") -- (the whole screen, not only the corner that was tapped)
    return s
end

function Dashboard:init()
    self.sw, self.sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.sw, h = self.sh }
    self.buttons = {}
    self:build()
    self.key_events = Device:hasKeys() and { Close = { { "Back" } } } or {}
    self.tick = function()
        self:build()
        UIManager:setDirty(self, "ui")
        UIManager:scheduleIn(60 - os.time() % 60, self.tick)
    end
    UIManager:scheduleIn(60 - os.time() % 60, self.tick)
end

function Dashboard:build()
    local f = Dashboard.facts(nil, self.stats_path)
    self.facts = f
    local pad, gap = Screen:scaleBySize(20), Screen:scaleBySize(14)
    local inner = self.sw - 2 * pad
    local cw = inner - 2 * pad - 8
    local function line(label, text, size)
        return VerticalGroup:new{ align = "left",
            TextWidget:new{ text = label, face = Font:getFace("cfont", 20), max_width = cw },
            TextBoxWidget:new{ text = text, width = cw, face = Font:getFace("cfont", size or 30), bold = true } }
    end
    local group = VerticalGroup:new{ align = "center",
        VerticalSpan:new{ width = math.floor(self.sh * 0.02) },
        TextWidget:new{ text = f.time, face = Font:getFace("cfont", 130), bold = true, max_width = inner },
        TextWidget:new{ text = f.date, face = Font:getFace("cfont", 32), max_width = inner },
        VerticalSpan:new{ width = math.floor(self.sh * 0.03) },
    }
    local card = VerticalGroup:new{ align = "left",
        line(_("Battery"), f.battery), VerticalSpan:new{ width = gap },
        line(_("Weather"), f.weather), VerticalSpan:new{ width = gap },
        line(_("Reading now"), f.book .. (f.progress ~= "" and ("  -  " .. f.progress) or "")), VerticalSpan:new{ width = gap },
        line(_("Read today"), f.today .. (f.streak > 1 and string.format("   (%d day streak)", f.streak) or "")),
    }
    group[#group + 1] = FrameContainer:new{ bordersize = 2, radius = Screen:scaleBySize(16), padding = pad, margin = 0, width = inner, card }
    group[#group + 1] = VerticalSpan:new{ width = math.floor(self.sh * 0.03) }
    local bar_h = math.floor(self.sh * 0.07)
    local row, btns = RB.row({ { label = _("Close"), size = 28, on_press = function() self:onClose() end } }, inner, bar_h, gap)
    self.buttons = btns
    group[#group + 1] = row
    self[1] = FrameContainer:new{ background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = self.sw, height = self.sh,
        CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = self.sh }, group } }
end

function Dashboard:onClose()
    UIManager:unschedule(self.tick)
    for _, b in ipairs(self.buttons) do b:stop() end
    UIManager:close(self)
    UIManager:setDirty("all", "full")
    return true
end

return Dashboard
