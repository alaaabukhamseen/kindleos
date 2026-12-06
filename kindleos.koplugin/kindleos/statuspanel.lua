-- The status panel: date, time, battery, Wi-Fi and free space, like the normal Kindle's top bar.
-- KindleOS shows it when you swipe down from the top of the screen (or up from the bottom). Tap it to close.
local Blitbuffer = require("ffi/blitbuffer")
local Button = require("ui/widget/button")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local Size = require("ui/size")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local CenterContainer = require("ui/widget/container/centercontainer")
local util = require("util")
local _ = require("gettext")

local Screen = Device.screen

local Panel = InputContainer:extend{ name = "kindleos_status_panel" }

--- The lines of text, as a plain list (also used by the tests).
function Panel.lines(now)
    now = now or os.time()
    local out = {}
    out.time = os.date("%H:%M", now)
    out.date = os.date("%A, %d %B %Y", now)
    local battery = "?"
    local b = require("kindleos.power").read()
    if b then battery = b.percent .. "%" .. (b.charging and (" " .. _("(charging)")) or "") end
    out.battery = _("Battery: ") .. battery
    local wifi = _("unknown")
    pcall(function()
        local NetworkMgr = require("ui/network/manager")
        if NetworkMgr:isOnline() then wifi = _("connected")
        elseif NetworkMgr:isWifiOn() then wifi = _("on, not connected")
        else wifi = _("off") end
    end)
    out.wifi = _("Wi-Fi: ") .. wifi
    local free = "?"
    pcall(function()
        local u = util.diskUsage(require("datastorage"):getDataDir())
        if u.available then free = string.format("%.1f GB", u.available / 1073741824) end
    end)
    out.storage = _("Free space: ") .. free
    pcall(function() out.weather = require("kindleos.weather").line(now) end)
    return out
end

-- ---------------------------------------------------------------------------------------------
-- brightness (the front light): the same controls KOReader uses, so it behaves like the normal Kindle slider
-- ---------------------------------------------------------------------------------------------
--- { level =, max =, on = } or nil when this device has no front light.
function Panel.light_state(powerd)
    local ok, state = pcall(function()
        powerd = powerd or Device:getPowerDevice()
        if not powerd or not Device:hasFrontlight() then return nil end
        return { level = powerd:frontlightIntensity(), max = powerd.fl_max, min = powerd.fl_min, on = powerd:isFrontlightOn() }
    end)
    return ok and state or nil
end

--- Move the brightness up or down by about a tenth of the range (delta = +1 / -1). Returns the new level or nil.
function Panel.change_light(delta, powerd)
    powerd = powerd or Device:getPowerDevice()
    local st = Panel.light_state(powerd)
    if not st then return nil end
    local step = math.max(1, math.floor((st.max - st.min) / 10 + 0.5))
    local level = math.max(st.min, math.min(st.max, st.level + delta * step))
    powerd:setIntensity(level)
    return level
end

function Panel.toggle_light(powerd)
    powerd = powerd or Device:getPowerDevice()
    if not Panel.light_state(powerd) then return nil end
    powerd:toggleFrontlight()
    return true
end

function Panel:lightText()
    local st = Panel.light_state()
    if not st then return "" end
    return string.format(_("Brightness %d / %d"), st.on and st.level or st.min, st.max)
end

function Panel:night_on()
    return G_reader_settings ~= nil and G_reader_settings:isTrue("night_mode") or false
end

--- Invert the screen now. KOReader's own night-mode handler does the whole job (invert, setting, full-refresh
--- rate, a reader's colour cache), so ask it first; if nothing is listening, do the same steps here.
function Panel.toggle_night_mode()
    local on = Panel:night_on()
    local Event = require("ui/event")
    pcall(function() UIManager:broadcastEvent(Event:new("SetNightMode", not on)) end)
    if Panel:night_on() == on then -- no handler took it: do what KOReader does itself
        pcall(function() Screen:toggleNightMode() end)
        UIManager:ToggleNightMode(not on)
        if G_reader_settings then
            G_reader_settings:saveSetting("night_mode", not on)
            G_reader_settings:flush()
        end
        -- a book underneath keeps a cache of its colours: clear it, or the page would come back with the old ones
        pcall(function()
            local ReaderUI = require("apps/reader/readerui")
            local ui = ReaderUI.instance
            if ui and ui.document and ui.document.provider == "crengine" then ui.document:resetCallCache() end
        end)
        UIManager:setDirty("all", "full")
    end
    -- whichever way it was switched, repaint the whole screen once the change has settled (e-ink keeps old pixels
    -- outside the panel otherwise)
    UIManager:scheduleIn(0.2, function() UIManager:setDirty("all", "full") end)
    return Panel:night_on()
end

function Panel:nightText()
    return _("Dark mode") .. ": " .. (Panel:night_on() and _("On") or _("Off"))
end

function Panel:wifiText()
    local state = _("unknown")
    pcall(function()
        local NetworkMgr = require("ui/network/manager")
        if NetworkMgr:isOnline() then state = _("connected")
        elseif NetworkMgr:isWifiOn() then state = _("on")
        else state = _("off") end
    end)
    return _("Wi-Fi") .. ": " .. state
end

--- Turn Wi-Fi on or off. Returns true when the switch could be pressed.
function Panel.toggle_wifi()
    return pcall(function()
        local NetworkMgr = require("ui/network/manager")
        if NetworkMgr:isWifiOn() then NetworkMgr:toggleWifiOff() else NetworkMgr:toggleWifiOn() end
    end)
end

function Panel:init()
    local sw = Screen:getWidth()
    local L = Panel.lines()
    local pad = Screen:scaleBySize(16)
    local function text(t, size, bold)
        return TextWidget:new{ text = t, face = Font:getFace("cfont", size), bold = bold, max_width = sw - 2 * pad }
    end
    self.w_time, self.w_date = text(L.time, 64, true), text(L.date, 28)
    self.w_status, self.w_storage = text(L.battery .. "      " .. L.wifi, 26), text(L.storage, 26)
    self.w_weather = text(L.weather or "", 26)
    local body = VerticalGroup:new{
        align = "center",
        VerticalSpan:new{ width = pad },
        self.w_time,
        self.w_date,
        VerticalSpan:new{ width = pad },
        self.w_status,
        self.w_storage,
        self.w_weather,
        VerticalSpan:new{ width = pad },
    }
    -- brightness row, only on devices with a front light
    if Panel.light_state() then
        local function btn(label, fn, w)
            return Button:new{ text = label, width = math.floor(sw * (w or 0.15)), bordersize = Size.border.thick, radius = Screen:scaleBySize(10),
                text_font_size = 30, callback = function() fn(); self:refresh_controls() end, show_parent = self }
        end
        self.light_label = Button:new{ text = self:lightText(), bordersize = 0, width = math.floor(sw * 0.36), text_font_size = 24,
            callback = function() end, show_parent = self }
        self.light_row = HorizontalGroup:new{
            align = "center",
            btn("-", function() Panel.change_light(-1) end, 0.13),
            self.light_label,
            btn("+", function() Panel.change_light(1) end, 0.13),
            HorizontalSpan:new{ width = Screen:scaleBySize(8) },
            btn(_("On/Off"), function() Panel.toggle_light() end, 0.24),
        }
        body[#body + 1] = self.light_row
        body[#body + 1] = VerticalSpan:new{ width = pad }
    end
    -- quick switches: Wi-Fi and dark mode
    self.wifi_btn = Button:new{ text = self:wifiText(), width = math.floor(sw * 0.46), bordersize = Size.border.thick,
        radius = Screen:scaleBySize(10), text_font_size = 24,
        callback = function() Panel.toggle_wifi(); self:refresh_controls(true) end, show_parent = self }
    self.night_btn = Button:new{ text = self:nightText(), width = math.floor(sw * 0.46), bordersize = Size.border.thick,
        radius = Screen:scaleBySize(10), text_font_size = 24,
        callback = function() Panel.toggle_night_mode(); self:refresh_controls(true) end, show_parent = self }
    self.switch_row = HorizontalGroup:new{
        align = "center",
        self.wifi_btn,
        HorizontalSpan:new{ width = Screen:scaleBySize(8) },
        self.night_btn,
    }
    body[#body + 1] = self.switch_row
    body[#body + 1] = VerticalSpan:new{ width = pad }
    self.frame = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, bordersize = Size.border.thick, radius = 0, padding = 0, margin = 0,
        width = sw, CenterContainer:new{ dimen = Geom:new{ w = sw, h = body:getSize().h }, body },
    }
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = Screen:getHeight() }
    self[1] = self.frame
    local full = Geom:new{ x = 0, y = 0, w = sw, h = Screen:getHeight() }
    self.ges_events = { Tap = { GestureRange:new{ ges = "tap", range = full } },
                        Swipe = { GestureRange:new{ ges = "swipe", range = full } } }
end

--- Redraw the labels of the controls (brightness, Wi-Fi, dark mode). wifi_delay: look again in 3 s, because the
--- Kindle takes a moment before Wi-Fi really says "connected".
function Panel:refresh_controls(wifi_delay)
    if self.light_label then self.light_label:setText(self:lightText()) end
    if self.wifi_btn then self.wifi_btn:setText(self:wifiText(), self.wifi_btn.width) end
    if self.night_btn then self.night_btn:setText(self:nightText(), self.night_btn.width) end
    UIManager:setDirty(self, "ui")
    if wifi_delay and not self._wifi_wait then
        self._wifi_wait = true
        UIManager:scheduleIn(3, function()
            self._wifi_wait = false
            if not self.closed then self:refresh_controls() end
        end)
    end
end

--- A tap on the brightness or switch buttons must reach them (KOReader gives it to the button first); a tap anywhere
--- else closes the panel.
function Panel:onTap()
    return self:close()
end

--- Read everything again (the clock moves, the battery changes) and redraw.
function Panel:update()
    local L = Panel.lines()
    self.w_time:setText(L.time)
    self.w_date:setText(L.date)
    self.w_status:setText(L.battery .. "      " .. L.wifi)
    self.w_storage:setText(L.storage)
    self.w_weather:setText(L.weather or "")
    self:refresh_controls()
end

--- While the panel is open it refreshes itself every 20 seconds.
function Panel:scheduleUpdate()
    self._tick = function()
        if self.closed then return end
        self:update()
        UIManager:scheduleIn(20, self._tick)
    end
    UIManager:scheduleIn(20, self._tick)
end

function Panel:close()
    self.closed = true
    if self._tick then UIManager:unschedule(self._tick) end
    UIManager:close(self)
    UIManager:setDirty("all", "ui")
    return true
end
Panel.onSwipe = Panel.close

--- Call from a screen's swipe handler: shows the panel and returns true when this swipe starts at the top edge
--- going down (or at the bottom edge going up), otherwise returns false and does nothing.
function Panel.maybe_show(ges)
    local sh = Screen:getHeight()
    local y = ges and ges.pos and ges.pos.y or 0
    if ges and ((ges.direction == "south" and y < sh * 0.25) or (ges.direction == "north" and y > sh * 0.75)) then
        Panel.show()
        return true
    end
    return false
end

--- Show the panel (one at a time).
function Panel.show()
    local Existing = UIManager:getTopmostVisibleWidget()
    if Existing and Existing.name == "kindleos_status_panel" then return end
    local panel = Panel:new{}
    UIManager:show(panel)
    -- a tap on the Status tile shows it from a timer, right after the tile's own flash: make sure the e-ink screen
    -- really redraws the panel (the whole panel, not just the corner the tile covered)
    UIManager:nextTick(function() UIManager:setDirty("all", "ui") end)
    panel:scheduleUpdate()
end

return Panel
