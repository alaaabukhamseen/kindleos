-- KindleOS > Tools > Spin the wheel: a wheel with your options on it. It spins and slows down, and the pointer at the top
-- shows the result. Options are one per line; "remove winner" is for picking an order (who goes first, second, ...).
local Blitbuffer = require("ffi/blitbuffer")
local ButtonTable = require("ui/widget/buttontable")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local InputDialog = require("ui/widget/inputdialog")
local RenderText = require("ui/rendertext")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TitleBar = require("kindleos.uikit").TitleBar -- (with a Back arrow)
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Widget = require("ui/widget/widget")
local Wheel = require("kindleos.tools.wheel")
local _ = require("gettext")

local Screen = Device.screen

local DEFAULT_OPTIONS = { "Yes", "No", "Maybe", "Ask again" }
local FRAMES = 11

--------------------------------------------------------------------------------------------------- the wheel picture

local WheelView = Widget:extend{ screen = nil }

function WheelView:getSize() return self.dimen end

function WheelView:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local s = self.screen
    local n = #s.active
    local w, h = self.dimen.w, self.dimen.h
    bb:paintRect(x, y, w, h, Blitbuffer.COLOR_WHITE)
    local cx, cy = x + w / 2, y + h / 2 + Screen:scaleBySize(10)
    local r = math.min(w, h) / 2 - Screen:scaleBySize(24)
    local seg = Wheel.TWO_PI / n
    local block = math.max(4, Screen:scaleBySize(3))
    local shades = { Blitbuffer.COLOR_WHITE, Blitbuffer.COLOR_LIGHT_GRAY, Blitbuffer.COLOR_GRAY }
    local ring = Screen:scaleBySize(3)
    local rot = s.rot
    local atan2 = math.atan2 or function(a, b) return math.atan(a / b) + ((b < 0) and math.pi or 0) end
    for by = -r, r, block do
        for bx = -r, r, block do
            local dx, dy = bx + block / 2, by + block / 2
            local dist = math.sqrt(dx * dx + dy * dy)
            if dist <= r then
                local color
                if dist > r - ring then
                    color = Blitbuffer.COLOR_BLACK
                else
                    -- the angle clockwise from the top, taken back by the rotation
                    local a = (atan2(dx, -dy) - rot) % Wheel.TWO_PI
                    local f = a / seg
                    local i = math.min(n, math.floor(f) + 1)
                    local edge = (f - math.floor(f)) * seg * dist -- distance (px) from the line between two options
                    local edge2 = (1 - (f - math.floor(f))) * seg * dist
                    if math.min(edge, edge2) < ring * 0.7 then color = Blitbuffer.COLOR_BLACK
                    else
                        local shade = (i % 2 == 0) and 2 or 1
                        if n % 2 == 1 and i == n then shade = 3 end
                        color = shades[shade]
                    end
                end
                bb:paintRect(math.floor(cx + bx), math.floor(cy + by), block, block, color)
            end
        end
    end
    -- the labels, written upright at the middle of each option
    local face = Font:getFace("cfont", n > 8 and 18 or 22)
    for i = 1, n do
        local mid = ((i - 0.5) * seg + rot)
        local lr = r * (n > 6 and 0.68 or 0.6)
        local lx, ly = cx + math.sin(mid) * lr, cy - math.cos(mid) * lr
        local label = s.active[i]
        local letters = {}
        for ch in label:gmatch("[%z\1-\127\194-\244][\128-\191]*") do letters[#letters + 1] = ch end
        if #letters > 10 then label = table.concat(letters, "", 1, 9) .. "…" end
        local size = RenderText:sizeUtf8Text(0, w, face, label, false, true)
        RenderText:renderUtf8Text(bb, math.floor(lx - size.x / 2), math.floor(ly + (size.y_bottom - size.y_top) / 2 - size.y_bottom / 2 + Screen:scaleBySize(6)), face, label, false, true, Blitbuffer.COLOR_BLACK)
    end
    -- the pointer: a black triangle above the top of the wheel, pointing down
    local tip_y = cy - r + ring * 3
    local ph = Screen:scaleBySize(34)
    for row = 0, ph do
        local half = (ph - row) * 0.55
        bb:paintRect(math.floor(cx - half), math.floor(tip_y - ph + row), math.max(1, math.floor(half * 2)), 1, Blitbuffer.COLOR_BLACK)
    end
    bb:paintRect(math.floor(cx - 3), math.floor(cy - 3), 6, 6, Blitbuffer.COLOR_BLACK) -- the hub
end

--------------------------------------------------------------------------------------------------- the screen

local WheelScreen = InputContainer:extend{
    name = "kindleos_wheel",
    covers_fullscreen = true,
    is_always_active = true,
    rot = 0, spinning = false, winner = nil,
}
--- where random numbers come from (replaced in tests)
WheelScreen.random = math.random

function WheelScreen.open()
    local s = WheelScreen:new{}
    UIManager:show(s)
    require("kindleos.refresh").opened("wheel")
    return s
end

function WheelScreen:init()
    self.sw, self.sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.sw, h = self.sh }
    local saved = G_reader_settings:readSetting("kindleos_wheel_options")
    self.options = (type(saved) == "table" and #saved >= 2) and saved or DEFAULT_OPTIONS
    self.remove_winner = G_reader_settings:isTrue("kindleos_wheel_remove")
    self.removed = {}
    self:resetActive()
    self.titlebar = TitleBar:new{
        width = self.sw, fullscreen = true, title = _("Spin the wheel"), with_bottom_line = true,
        close_callback = function() self:onClose() end, show_parent = self,
    }
    self.view = WheelView:new{ screen = self, dimen = Geom:new{ w = self.sw, h = math.floor(self.sh * 0.52) } }
    self.result_h = math.floor(self.sh * 0.14)
    self.result = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = self.result_h }, VerticalSpan:new{ width = 1 } }
    self:buildButtons()
    self:showResult()
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = self.sw, height = self.sh,
        VerticalGroup:new{ align = "left", self.titlebar, self.view, self.result, self.buttons },
    }
    self.key_events = Device:hasKeys() and { Close = { { "Back" } } } or {}
end

--- The options on the wheel now: all of them, except the winners already taken out.
function WheelScreen:resetActive()
    self.active = {}
    for i, o in ipairs(self.options) do if not self.removed[i] then self.active[#self.active + 1] = o end end
    self.active_index = {}
    for i = 1, #self.options do if not self.removed[i] then self.active_index[#self.active_index + 1] = i end end
    self.rot = 0
end

function WheelScreen:buildButtons()
    local overhead = require("kindleos.tools.ui").row_overhead()
    local h = math.floor(self.sh * 0.085) - overhead
    local any_removed = next(self.removed) ~= nil
    local rows = {
        { { text = _("SPIN"), height = h, font_size = 40, font_bold = true, callback = function() self:spin() end } },
        {
            { text = _("Options..."), height = h, font_size = 26, callback = function() self:editOptions() end },
            { text = (self.remove_winner and "✓ " or "") .. _("Remove winner"), height = h, font_size = 26, callback = function()
                self.remove_winner = not self.remove_winner
                G_reader_settings:saveSetting("kindleos_wheel_remove", self.remove_winner)
                self:refreshButtons()
            end },
            { text = _("Put all back"), height = h, font_size = 26, enabled = any_removed, callback = function()
                self.removed = {}; self.winner = nil; self.pending_reset = false; self:resetActive(); self:refreshButtons(); self:showResult()
                UIManager:setDirty(self, "ui")
            end },
        },
    }
    self.buttons = ButtonTable:new{ width = self.sw, buttons = rows, show_parent = self, zero_sep = false }
end

function WheelScreen:refreshButtons()
    self:buildButtons()
    self[1][1][4] = self.buttons
    UIManager:setDirty(self, "ui")
end

function WheelScreen:showResult()
    local w = self.sw - 2 * Screen:scaleBySize(20)
    local text
    if self.spinning then text = _("Spinning...")
    elseif self.winner then text = self.winner
    else text = _("Tap SPIN") end
    self.result[1] = TextBoxWidget:new{
        text = text, face = Font:getFace("cfont", self.winner and not self.spinning and 40 or 30), width = w,
        alignment = "center", bold = self.winner ~= nil and not self.spinning, height_adjust = true,
    }
end

function WheelScreen:spin()
    if self.spinning then return end
    local n = #self.active
    if n < 2 then
        UIManager:show(InfoMessage:new{ text = _("The wheel needs at least 2 options. Tap \"Put all back\"."), timeout = 4 })
        return
    end
    if self.pending_reset then self.pending_reset = false; self:resetActive(); n = #self.active end
    self.spinning = true
    self.winner = nil
    local target, final = Wheel.spin(n, function() return WheelScreen.random() end)
    self.target = target
    self:showResult()
    UIManager:setDirty(self, "ui", self.result.dimen)
    local frames = Wheel.frames(final, FRAMES)
    local t = 0.05
    for i, rot in ipairs(frames) do
        t = t + 0.18 + i * 0.05 -- later frames come further apart: the wheel slows down
        UIManager:scheduleIn(t, function()
            if self.closed then return end
            self.rot = rot
            if i < #frames then
                UIManager:setDirty(self.view, "fast")
            else
                self:finish(final, target)
            end
        end)
    end
end

function WheelScreen:finish(final, target)
    self.rot = final
    self.spinning = false
    -- what the pointer shows is what counts (the same as the plan)
    local shown = Wheel.segment_at(final, #self.active)
    self.winner = self.active[shown]
    self.winner_index = self.active_index[shown]
    self.last_shown = shown
    if self.remove_winner and #self.active > 2 then
        self.removed[self.winner_index] = true
    end
    self:showResult()
    self:buildButtons()
    self[1][1][4] = self.buttons
    UIManager:setDirty(self, "ui")
    require("kindleos.refresh").tick("wheel")
    if self.remove_winner and self.removed[self.winner_index] then
        -- the wheel loses that option the next time it is drawn (after the result has been seen)
        self.pending_reset = true
    end
end

function WheelScreen:editOptions()
    local dialog
    dialog = InputDialog:new{
        title = _("One option per line (2 to 12)"),
        input = table.concat(self.options, "\n"),
        allow_newline = true,
        fullscreen = true,
        buttons = { {
            { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = _("Save"), callback = function()
                local list = Wheel.parse(dialog:getInputText())
                if #list < 2 then
                    UIManager:show(InfoMessage:new{ text = _("Please write at least 2 options, one per line."), timeout = 4 })
                    return
                end
                UIManager:close(dialog)
                self.options = list
                G_reader_settings:saveSetting("kindleos_wheel_options", list)
                self.removed, self.winner = {}, nil
                self:resetActive()
                self:showResult()
                self:refreshButtons()
                UIManager:setDirty(self, "ui")
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function WheelScreen:onClose()
    self.closed = true
    UIManager:close(self)
    UIManager:setDirty("all", "full")
    return true
end

return WheelScreen
