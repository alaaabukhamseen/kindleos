-- A keyboard for the TV: every key you tap is sent to the TV at once (no Send button). Select the TV's search box first.
local Atv = require("kindleos.tv.atv")
local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local InputContainer = require("ui/widget/container/inputcontainer")
local RB = require("kindleos.tv.button")
local TextWidget = require("ui/widget/textwidget")
local TitleBar = require("kindleos.uikit").TitleBar -- (with a Back arrow)
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("gettext")

local Screen = Device.screen

local KeyboardScreen = InputContainer:extend{ name = "kindleos_tv_keyboard", covers_fullscreen = true, owner = nil }

local ROWS = { "1234567890", "qwertyuiop", "asdfghjkl", "zxcvbnm" }

function KeyboardScreen.open(owner)
    local s = KeyboardScreen:new{ owner = owner }
    UIManager:show(s)
    -- the whole keyboard, with one full flash so nothing of the remote stays behind it (Settings > Screen refresh > TV remote)
    require("kindleos.refresh").opened("tv")
    return s
end

function KeyboardScreen:init()
    self.sw, self.sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.sw, h = self.sh }
    self.typed = ""
    self.titlebar = TitleBar:new{
        width = self.sw, fullscreen = true, title = _("TV keyboard"), with_bottom_line = true,
        close_callback = function() self:onClose() end, show_parent = self,
    }
    local pad, gap = Screen:scaleBySize(16), Screen:scaleBySize(10)
    local inner = self.sw - 2 * pad
    local kh = math.floor(self.sh * 0.105)
    self.echo = TextWidget:new{ text = " ", face = Font:getFace("cfont", 28), max_width = inner }
    local group = VerticalGroup:new{ align = "left", self.titlebar,
        VerticalSpan:new{ width = gap },
        CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = math.floor(self.sh * 0.07) }, self.echo },
    }
    self.buttons = {}
    local function add_row(specs)
        group[#group + 1] = VerticalSpan:new{ width = gap }
        local row, btns = RB.row(specs, inner, kh, gap)
        for __, b in ipairs(btns) do self.buttons[#self.buttons + 1] = b end
        group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = kh }, row }
    end
    local function letter(ch) return { label = ch, size = 34, on_press = function() self:type(ch) end } end
    for r, chars in ipairs(ROWS) do
        local specs = {}
        for ch in chars:gmatch(".") do specs[#specs + 1] = letter(ch) end
        if r == #ROWS then specs[#specs + 1] = { label = "⌫", size = 34, weight = 1.6, repeatable = true, on_press = function(quiet) self:delete(quiet) end } end
        add_row(specs)
    end
    add_row{ letter("."), letter("-"), letter("@"), letter("/"), { label = _("space"), size = 28, weight = 3, on_press = function() self:type(" ") end } }
    add_row{
        { label = _("Search / Enter"), size = 28, weight = 2, dark = true, on_press = function() self:enter() end },
        { label = _("Back to remote"), size = 28, weight = 2, on_press = function() self:onClose() end },
    }
    self[1] = FrameContainer:new{ background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = self.sw, height = self.sh, group }
    self.key_events = Device:hasKeys() and { Close = { { "Back" } } } or {}
end

function KeyboardScreen:show_echo()
    local shown = self.typed
    if #shown > 40 then shown = "…" .. shown:sub(-39) end
    self.echo:setText(shown ~= "" and shown or " ")
    UIManager:setDirty(self, "fast", self.echo.dimen)
end

--- Send one key to the TV. If it fails the owner shows why and this screen closes.
function KeyboardScreen:send(code, quiet)
    local ok, err = self.owner:press_quiet(code)
    if not ok then
        self:onClose()
        self.owner:set_status(tostring(err or _("Could not reach the TV.")))
        return false
    end
    return true
end

function KeyboardScreen:type(ch)
    local code = Atv.char_key(ch)
    if code and self:send(code) then self.typed = self.typed .. ch; self:show_echo() end
end

function KeyboardScreen:delete(quiet)
    if self:send(Atv.KEY.DELETE) then
        self.typed = self.typed:sub(1, -2)
        if not quiet then self:show_echo() end
    end
end

function KeyboardScreen:enter()
    if self:send(Atv.KEY.ENTER) then self.typed = ""; self:show_echo() end
end

function KeyboardScreen:onClose()
    for __, b in ipairs(self.buttons) do b:stop() end
    UIManager:close(self)
    UIManager:setDirty("all", "full")
    return true
end

return KeyboardScreen
