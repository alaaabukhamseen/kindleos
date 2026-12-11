-- One simple full-screen page for the party games (Hangman, Barra Alsalfa, Mafia): a title, some big text,
-- and a list of buttons. Showing a new page replaces the previous one, so a game is just a chain of pages.
local Blitbuffer = require("ffi/blitbuffer")
local Button = require("ui/widget/button")
local CenterContainer = require("ui/widget/container/centercontainer")
local ConfirmBox = require("ui/widget/confirmbox")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InputContainer = require("ui/widget/container/inputcontainer")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TitleBar = require("kindleos.uikit").TitleBar -- (with a Back arrow)
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("gettext")

local Screen = Device.screen

local PartyUI = {}
local current -- the page on screen

local Page = InputContainer:extend{
    name = "kindleos_party_page",
    covers_fullscreen = true,
    title = "", body = nil, buttons = nil, columns = 1,
    body_size = 34, button_size = 30,
    leave_text = nil, -- when set, the X asks this question before leaving
    on_close = nil,
}

function Page:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    local pad = Screen:scaleBySize(16)
    local title = TitleBar:new{
        width = sw, fullscreen = true, title = self.title, with_bottom_line = true,
        close_callback = function() self:askClose() end, show_parent = self,
    }
    local group = VerticalGroup:new{ align = "center", title, VerticalSpan:new{ width = pad * 2 } }
    if self.body and self.body ~= "" then
        group[#group + 1] = TextBoxWidget:new{
            text = self.body, face = Font:getFace("cfont", self.body_size), width = sw - 4 * pad, alignment = "center",
        }
        group[#group + 1] = VerticalSpan:new{ width = pad * 2 }
    end
    local list = self.buttons or {}
    local cols = math.max(1, math.min(self.columns, 4))
    local gap = Screen:scaleBySize(10)
    local bw = math.floor((sw - 4 * pad - (cols - 1) * gap) / cols)
    self.button_widgets = {}
    for i = 1, #list, cols do
        local row = HorizontalGroup:new{ align = "center" }
        for j = i, math.min(i + cols - 1, #list) do
            local def = list[j]
            local button = Button:new{
                text = def.text, width = bw, bordersize = Size.border.thick, radius = Screen:scaleBySize(10),
                padding_v = Screen:scaleBySize(cols == 1 and 16 or 10), text_font_size = self.button_size,
                enabled = def.enabled ~= false,
                callback = function() if def.callback then def.callback() end end, show_parent = self,
            }
            self.button_widgets[#self.button_widgets + 1] = button
            row[#row + 1] = button
            if j < math.min(i + cols - 1, #list) then row[#row + 1] = HorizontalSpan:new{ width = gap } end
        end
        group[#group + 1] = row
        group[#group + 1] = VerticalSpan:new{ width = gap }
    end
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = sw, height = sh, group,
    }
end

function Page:askClose()
    if not self.leave_text then return self:leave() end
    UIManager:show(ConfirmBox:new{
        text = self.leave_text, ok_text = _("Leave"), cancel_text = _("Stay"),
        ok_callback = function() self:leave() end,
    })
    return true
end

function Page:leave()
    if current == self then current = nil end
    UIManager:close(self)
    UIManager:setDirty("all", "ui")
    if self.on_close then self.on_close() end
    return true
end

Page.onClose = Page.askClose

--- Show a page (closing the one before). opts: title, body, buttons = { {text=, callback=, enabled=}, ... }, columns,
--- body_size, button_size, leave_text (ask before the X leaves), on_close (called when the player leaves).
function PartyUI.show(opts)
    local old = current
    current = Page:new(opts)
    UIManager:show(current)
    if old then UIManager:close(old) end
    UIManager:setDirty("all", "ui")
    return current
end

--- The page on screen, or nil.
function PartyUI.current() return current end

--- Close the game page without calling on_close.
function PartyUI.close()
    if current then
        UIManager:close(current)
        current = nil
        UIManager:setDirty("all", "ui")
    end
end

PartyUI.Page = Page
return PartyUI
