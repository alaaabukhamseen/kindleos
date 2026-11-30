-- The status panel: date, time, battery, Wi-Fi and free space, like the normal Kindle's top bar.
-- Alaa OS shows it when you swipe down from the top of the screen (or up from the bottom). Tap it to close.
local Blitbuffer = require("ffi/blitbuffer")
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

local Panel = InputContainer:extend{ name = "alaaos_status_panel" }

--- The lines of text, as a plain list (also used by the tests).
function Panel.lines(now)
    now = now or os.time()
    local out = {}
    out.time = os.date("%H:%M", now)
    out.date = os.date("%A, %d %B %Y", now)
    local battery = "?"
    pcall(function()
        local pd = Device:getPowerDevice()
        local cap = pd:getCapacity()
        battery = cap .. "%"
        if pd:isCharging() then battery = battery .. " " .. _("(charging)") end
    end)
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
    return out
end

function Panel:init()
    local sw = Screen:getWidth()
    local L = Panel.lines()
    local pad = Screen:scaleBySize(16)
    local function text(t, size, bold)
        return TextWidget:new{ text = t, face = Font:getFace("cfont", size), bold = bold, max_width = sw - 2 * pad }
    end
    local body = VerticalGroup:new{
        align = "center",
        VerticalSpan:new{ width = pad },
        text(L.time, 64, true),
        text(L.date, 28),
        VerticalSpan:new{ width = pad },
        text(L.battery .. "      " .. L.wifi, 26),
        text(L.storage, 26),
        VerticalSpan:new{ width = pad },
    }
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

function Panel:close()
    UIManager:close(self)
    UIManager:setDirty("all", "ui")
    return true
end
Panel.onTap = Panel.close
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
    if Existing and Existing.name == "alaaos_status_panel" then return end
    UIManager:show(Panel:new{})
end

return Panel
