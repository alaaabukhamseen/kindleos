-- KindleOS > Tools > Unit converter: type a number, and every unit of the category shows its value at once.
-- Tap a line of the list to convert from that unit instead.
local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local ButtonTable = require("ui/widget/buttontable")
local Calc = require("kindleos.tools.calc")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TitleBar = require("kindleos.uikit").TitleBar -- (with a Back arrow)
local UIManager = require("ui/uimanager")
local Units = require("kindleos.tools.units")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("gettext")

local Screen = Device.screen

local Converter = InputContainer:extend{
    name = "kindleos_units",
    covers_fullscreen = true,
    is_always_active = true,
    text = "1", from = nil, category = nil,
}

--- The list of categories (Length, Weight, ...): tap one to open the converter.
function Converter.choose()
    local dialog
    local rows = {}
    for __, cat in ipairs(Units.categories) do
        rows[#rows + 1] = { { text = _(cat.name), callback = function()
            UIManager:close(dialog)
            Converter.open(cat)
        end } }
    end
    dialog = ButtonDialog:new{ title = _("Unit converter"), buttons = rows }
    UIManager:show(dialog)
end

function Converter.open(category)
    local c = Converter:new{ category = category }
    UIManager:show(c)
    require("kindleos.refresh").opened("units")
    return c
end

function Converter:init()
    self.sw, self.sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.sw, h = self.sh }
    -- start from a unit people usually have: the 3rd for length (m), kg, °C, L, ... the first that is the base unit
    self.from = self.from or self.category.units[1][1]
    for __, u in ipairs(self.category.units) do
        if u[1] == self.category.base or (self.category.id == "temperature" and u[1] == "°C") then self.from = u[1]; break end
    end
    self.titlebar = TitleBar:new{
        width = self.sw, fullscreen = true, title = _(self.category.name), with_bottom_line = true,
        close_callback = function() self:onClose() end, show_parent = self,
    }
    self.input_h = math.floor(self.sh * 0.1)
    self.input_box = FrameContainer:new{ bordersize = 0, padding = 0, margin = 0, width = self.sw, height = self.input_h, VerticalSpan:new{ width = 1 } }
    self:buildKeypad()
    self.results = FrameContainer:new{ bordersize = 0, padding = 0, margin = 0, width = self.sw, VerticalSpan:new{ width = 1 } }
    self:update()
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = self.sw, height = self.sh,
        VerticalGroup:new{ align = "left", self.titlebar, self.input_box, self.keypad, self.results },
    }
    self.key_events = Device:hasKeys() and { Close = { { "Back" } } } or {}
end

function Converter:number()
    return tonumber(self.text) or 0
end

function Converter:press(key)
    local t = self.text
    if key == "C" then t = ""
    elseif key == "⌫" then t = t:sub(1, -2)
    elseif key == "±" then
        if t:sub(1, 1) == "-" then t = t:sub(2) else t = "-" .. t end
    elseif key == "." then
        if not t:find(".", 1, true) then t = (t == "" or t == "-") and (t .. "0.") or (t .. ".") end
    else
        if #t < 15 then t = (t == "0") and key or (t .. key) end
    end
    self.text = t
    self:update()
end

function Converter:chooseUnit()
    local dialog
    local rows, row = {}, {}
    for __, u in ipairs(self.category.units) do
        row[#row + 1] = { text = u[1], callback = function() UIManager:close(dialog); self.from = u[1]; self:update() end }
        if #row == 3 then rows[#rows + 1] = row; row = {} end
    end
    if #row > 0 then rows[#rows + 1] = row end
    dialog = ButtonDialog:new{ title = _("Convert from"), buttons = rows }
    UIManager:show(dialog)
end

function Converter:buildKeypad()
    local overhead = require("kindleos.tools.ui").row_overhead()
    local h = math.floor(self.sh * 0.066) - overhead
    local function k(text, extra)
        local b = { text = text, height = h, font_size = 32, font_bold = not text:match("^%d$"), callback = function() self:press(text) end }
        for key, v in pairs(extra or {}) do b[key] = v end
        return b
    end
    self.unit_button_row = {
        k("0"), k("."),
        { id = "unit", text = "", height = h, font_size = 30, font_bold = true, width = math.floor(self.sw / 2), callback = function() self:chooseUnit() end },
    }
    self.keypad = ButtonTable:new{
        width = self.sw, show_parent = self, zero_sep = false,
        buttons = {
            { k("7"), k("8"), k("9"), k("⌫") },
            { k("4"), k("5"), k("6"), k("C") },
            { k("1"), k("2"), k("3"), k("±") },
            self.unit_button_row,
        },
    }
end

--- Redraw the typed number and the list of results.
function Converter:update()
    local w = self.sw - 2 * Screen:scaleBySize(20)
    local shown = (self.text == "" and "0" or self.text) .. " " .. self.from
    self.input_box[1] = VerticalGroup:new{
        align = "left",
        VerticalSpan:new{ width = Screen:scaleBySize(14) },
        TextBoxWidget:new{ text = shown, face = Font:getFace("cfont", 40), width = w, alignment = "right", bold = true },
    }
    local unit_btn = self.keypad:getButtonById("unit")
    if unit_btn then unit_btn:setText(self.from .. "  ▾", unit_btn.width) end

    local rows = {}
    local value = self:number()
    -- the list gets what is left under the keys, shared between the units (at least 8 rows' worth)
    local used = self.titlebar:getSize().h + self.input_h + self.keypad:getSize().h
    local row_h = math.floor((self.sh - used) / math.max(#self.category.units, 8)) - require("kindleos.tools.ui").row_overhead()
    for __, r in ipairs(Units.all(self.category, value, self.from)) do
        local label
        if r.value then label = string.format("%s  %s   (%s)", Calc.format(r.value), r.symbol, _(r.name))
        else label = string.format("-  %s   (%s)", r.symbol, _(r.name)) end
        local is_from = r.symbol == self.from
        rows[#rows + 1] = { {
            text = label, align = "left", height = row_h, font_size = 24, font_bold = is_from,
            callback = function()
                if r.value then
                    self.text = Calc.format(r.value)
                    self.from = r.symbol
                    self:update()
                end
            end,
        } }
    end
    self.results[1] = ButtonTable:new{ width = self.sw, buttons = rows, show_parent = self, zero_sep = false }
    UIManager:setDirty(self, "ui")
    require("kindleos.refresh").tick("units")
end

function Converter:onClose()
    UIManager:close(self)
    UIManager:setDirty("all", "full")
    return true
end

return Converter
