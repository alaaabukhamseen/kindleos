-- KindleOS > Tools > Smart home. Big tiles for the things you chose from Home Assistant: tap a light to switch it,
-- tap a scene to run it. "Choose" shows everything Home Assistant has so you can pick what appears here.
local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HA = require("kindleos.tools.ha")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local MultiInputDialog = require("ui/widget/multiinputdialog")
local RB = require("kindleos.tv.button")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TitleBar = require("kindleos.uikit").TitleBar -- (with a Back arrow)
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("gettext")

local Screen = Device.screen

local HAScreen = InputContainer:extend{ name = "kindleos_ha", covers_fullscreen = true }
HAScreen.PER_PAGE = 10

function HAScreen.open()
    local s = HAScreen:new{}
    UIManager:show(s)
    require("kindleos.refresh").opened("ha")
    if HA.is_configured() then
        require("ui/network/manager"):runWhenOnline(function() s:load() end)
    end
    return s
end

function HAScreen:init()
    self.sw, self.sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.sw, h = self.sh }
    self.titlebar = TitleBar:new{
        width = self.sw, fullscreen = true, title = _("Smart home"), with_bottom_line = true,
        close_callback = function() self:onClose() end, show_parent = self,
    }
    self.entities, self.mode, self.page, self.status = {}, "view", 1, ""
    self:build()
    self.key_events = Device:hasKeys() and { Close = { { "Back" } } } or {}
end

--- Fetch everything from Home Assistant, then draw.
function HAScreen:load()
    local list, err = HA.list()
    if not list then
        self.status = tostring(err)
    else
        self.entities = list
        self.status = ""
        if #HA.config().shown == 0 and #list > 0 then self.mode = "pick"; self.status = _("Tap the things you want here, then tap Done.") end
    end
    self:redraw()
end

function HAScreen:redraw()
    self:build()
    UIManager:setDirty(self, "ui")
end

--- What the tile grid shows now: everything (when choosing) or only the chosen ones.
function HAScreen:visible()
    if self.mode == "pick" then return self.entities end
    local chosen = {}
    for _, id in ipairs(HA.config().shown) do chosen[id] = true end
    local out = {}
    for _, e in ipairs(self.entities) do if chosen[e.id] then out[#out + 1] = e end end
    return out
end

function HAScreen:chosen_set()
    local set = {}
    for _, id in ipairs(HA.config().shown) do set[id] = true end
    return set
end

function HAScreen:tap(e)
    if self.mode == "pick" then
        local set = self:chosen_set()
        set[e.id] = not set[e.id] or nil
        local list = {}
        for _, x in ipairs(self.entities) do if set[x.id] then list[#list + 1] = x.id end end
        HA.set_shown(list)
        return self:redraw()
    end
    if e.kind == "read" then return end
    local ok, err = HA.activate(e)
    if not ok then self.status = tostring(err); return self:redraw() end
    local fresh = HA.refresh(e)
    if fresh then for i, x in ipairs(self.entities) do if x.id == e.id then self.entities[i] = fresh end end end
    self.status = ""
    self:redraw()
end

function HAScreen:build()
    local pad, gap = Screen:scaleBySize(16), Screen:scaleBySize(10)
    local inner = self.sw - 2 * pad
    local group = VerticalGroup:new{ align = "left", self.titlebar }
    self.buttons = {}
    local function add_row(specs, h)
        group[#group + 1] = VerticalSpan:new{ width = gap }
        local row, btns = RB.row(specs, inner, h, gap)
        for _, b in ipairs(btns) do self.buttons[#self.buttons + 1] = b end
        group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = h }, row }
    end
    local bar_h = math.floor(self.sh * 0.07)
    local status_h = math.floor(self.sh * 0.06)
    if not HA.is_configured() then
        group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = math.floor(self.sh * 0.5) },
            TextBoxWidget:new{ width = inner, alignment = "center", face = Font:getFace("cfont", 26),
                text = _("Control your lights and scenes from Home Assistant.\n\nYou need your Home Assistant address (like 192.168.1.5) and a long-lived access token. Make the token for a normal (not admin) Home Assistant user.") } }
        add_row({ { label = _("Set up"), size = 34, dark = true, on_press = function() self:setup() end } }, bar_h)
        add_row({ { label = _("Close"), size = 28, on_press = function() self:onClose() end } }, bar_h)
    else
        local msg = self.status ~= "" and self.status or (#self.entities == 0 and _("Loading...") or "")
        group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = status_h },
            TextBoxWidget:new{ width = inner, alignment = "center", face = Font:getFace("cfont", 22), text = msg ~= "" and msg or " " } }
        local items = self:visible()
        local per = HAScreen.PER_PAGE
        local pages = math.max(1, math.ceil(#items / per))
        if self.page > pages then self.page = pages end
        local tile_h = math.floor(self.sh * 0.1)
        local set = self.mode == "pick" and self:chosen_set() or nil
        for r = 0, per / 2 - 1 do
            local specs = {}
            for c = 1, 2 do
                local e = items[(self.page - 1) * per + r * 2 + c]
                if e then
                    specs[#specs + 1] = {
                        label = e.name, sub = set and (set[e.id] and _("shown here") or e.text) or e.text, size = 26,
                        dark = set and set[e.id] or (not set and e.on), on_press = function() self:tap(e) end,
                    }
                else specs[#specs + 1] = { label = " ", ghost = true, size = 20, on_press = function() end } end
            end
            if specs[1].label ~= " " then add_row(specs, tile_h) end
        end
        add_row({
            { label = "‹", size = 34, weight = 0.6, on_press = function() if self.page > 1 then self.page = self.page - 1; self:redraw() end end },
            { label = string.format("%d / %d", self.page, pages), size = 24, weight = 1, on_press = function() end },
            { label = "›", size = 34, weight = 0.6, on_press = function() if self.page < pages then self.page = self.page + 1; self:redraw() end end },
        }, bar_h)
        add_row({
            self.mode == "pick" and { label = _("Done"), size = 26, dark = true, on_press = function() self.mode = "view"; self.page = 1; self:redraw() end }
                or { label = _("Choose"), size = 26, on_press = function() self.mode = "pick"; self.page = 1; self:redraw() end },
            { label = _("Refresh"), size = 26, on_press = function() self:load() end },
            { label = _("Set up"), size = 26, on_press = function() self:setup() end },
            { label = _("Close"), size = 26, on_press = function() self:onClose() end },
        }, bar_h)
    end
    self[1] = FrameContainer:new{ background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = self.sw, height = self.sh, group }
end

function HAScreen:setup()
    local c = HA.config()
    local dialog
    dialog = MultiInputDialog:new{
        title = _("Home Assistant"),
        fields = {
            { text = c.url and c.url:gsub("^http://", "") or "", hint = _("Address, like 192.168.1.5:8123") },
            { text = "", hint = _("Long-lived access token (non-admin user)"), text_type = "password" },
        },
        buttons = { {
            { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = _("Save"), callback = function()
                local f = dialog:getFields()
                local ok, err = HA.save_login(f[1], f[2])
                if not ok then return UIManager:show(InfoMessage:new{ text = err, timeout = 6 }) end
                UIManager:close(dialog)
                self.entities, self.mode, self.page = {}, "view", 1
                self:redraw()
                require("ui/network/manager"):runWhenOnline(function() self:load() end)
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function HAScreen:onClose()
    for _, b in ipairs(self.buttons) do b:stop() end
    UIManager:close(self)
    UIManager:setDirty("all", "full")
    return true
end

return HAScreen
