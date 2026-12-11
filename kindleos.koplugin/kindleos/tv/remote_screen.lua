-- KindleOS > TV remote: buttons for an Android TV / Google TV on your home Wi-Fi. First time: type the TV's address, then
-- the 6-character code the TV shows. After that the screen opens straight to the buttons.
local Atv = require("kindleos.tv.atv")
local Blitbuffer = require("ffi/blitbuffer")
local RB = require("kindleos.tv.button")
local CenterContainer = require("ui/widget/container/centercontainer")
local Config = require("kindleos.tv.config")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local InputDialog = require("ui/widget/inputdialog")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TitleBar = require("kindleos.uikit").TitleBar -- (with a Back arrow)
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("gettext")

local Screen = Device.screen
local K = Atv.KEY

local RemoteScreen = InputContainer:extend{
    name = "kindleos_tv",
    covers_fullscreen = true,
}

function RemoteScreen.open()
    local s = RemoteScreen:new{}
    UIManager:show(s)
    require("kindleos.refresh").opened("tv")
    return s
end

function RemoteScreen:init()
    self.sw, self.sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.sw, h = self.sh }
    self.titlebar = TitleBar:new{
        width = self.sw, fullscreen = true, title = _("TV remote"), with_bottom_line = true,
        close_callback = function() self:onClose() end, show_parent = self,
    }
    self.status = ""
    self:build()
    self.key_events = Device:hasKeys() and { Close = { { "Back" } } } or {}
end

--- Options for the network code (tests point it at a pretend TV).
function RemoteScreen:net_opts() return self.opts or {} end

function RemoteScreen:set_status(text)
    self.status = text
    self:build()
    UIManager:setDirty(self, "ui")
end

function RemoteScreen:build()
    local paired = Config.paired()
    local pad, gap = Screen:scaleBySize(16), Screen:scaleBySize(10)
    local inner = self.sw - 2 * pad
    local group = VerticalGroup:new{ align = "left", self.titlebar }
    self.buttons = {}
    local nrows = paired and 8 or 2
    local status_h = math.floor(self.sh * 0.06)
    local avail = self.sh - self.titlebar:getHeight() - status_h - (nrows + 1) * gap
    local kh = math.max(Screen:scaleBySize(48), math.min(math.floor(self.sh * 0.085), math.floor(avail / nrows)))
    local message = self.status ~= "" and self.status
        or paired and string.format(_("TV: %s"), Config.host())
        or _("No TV set up yet.\n\nTurn the TV on, put it on the same Wi-Fi as this Kindle, then tap Set up TV.")
    local function add_row(specs)
        group[#group + 1] = VerticalSpan:new{ width = gap }
        local row, btns = RB.row(specs, inner, kh, gap)
        for __, b in ipairs(btns) do self.buttons[#self.buttons + 1] = b end
        group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = kh }, row }
    end
    local function key(label, code, size, hold, dark)
        return { label = label, size = size or 30, repeatable = hold, dark = dark, on_press = function(quiet) self:press(code, quiet) end }
    end
    if paired then
        group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = status_h },
            TextBoxWidget:new{ width = inner, alignment = "center", face = Font:getFace("cfont", 22), text = message } }
        add_row{ key(_("Power"), K.POWER), key(_("Input"), K.TV_INPUT), key(_("Mute"), K.MUTE) }
        add_row{ key(_("Vol +"), K.VOLUME_UP, 30, true), key("▲", K.UP, 40, true), key(_("Ch +"), K.CHANNEL_UP, 30, true) }
        add_row{ key("◀", K.LEFT, 40, true), key(_("OK"), K.OK, 38, false, true), key("▶", K.RIGHT, 40, true) }
        add_row{ key(_("Vol -"), K.VOLUME_DOWN, 30, true), key("▼", K.DOWN, 40, true), key(_("Ch -"), K.CHANNEL_DOWN, 30, true) }
        add_row{ key(_("Back"), K.BACK), key(_("Home"), K.HOME), key(_("Menu"), K.MENU) }
        add_row{ key("⏪", K.REWIND, 36, true), key("⏯", K.PLAY_PAUSE, 36), key("⏩", K.FAST_FORWARD, 36, true) }
        add_row{ key(_("Settings"), K.SETTINGS, 26), { label = _("Keyboard"), size = 28, on_press = function() self:open_keyboard() end }, key(_("Info"), K.INFO, 26) }
    else
        group[#group + 1] = CenterContainer:new{ dimen = Geom:new{ w = self.sw, h = math.floor(self.sh * 0.35) },
            TextBoxWidget:new{ width = inner, alignment = "center", face = Font:getFace("cfont", 26), text = message } }
        add_row{ { label = _("Set up TV"), size = 34, dark = true, on_press = function() self:setup() end } }
    end
    add_row{
        { label = _("Change TV"), size = 26, on_press = function() self:setup() end },
        { label = _("Close"), size = 26, on_press = function() self:onClose() end },
    }
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = self.sw, height = self.sh, group,
    }
end

function RemoteScreen:open_keyboard()
    local ok, err = self:connect()
    if not ok then self:set_status(tostring(err or _("Could not reach the TV."))); return end
    require("kindleos.tv.keyboard_screen").open(self)
end

-- ---- buttons ----
function RemoteScreen:connect()
    if self.remote and self.remote:alive() then return true end
    local host = Config.host()
    if not host then return nil, _("No TV set up yet.") end
    if not Config.have_certificate() then
        return nil, _("This Kindle has no TV certificate. Run the installer again from your computer (it makes one).")
    end
    local remote, err = Atv.open_remote(host, Config.cert_path(), Config.key_path(), self:net_opts())
    if not remote then return nil, err end
    self.remote = remote
    self:start_polling()
    return true
end

--- Send one key without touching the screen. Returns true, or nil and a message (and drops a dead connection).
function RemoteScreen:press_quiet(code)
    local ok, err = self:connect()
    if ok then ok, err = self.remote:send_key(code) end
    if not ok then
        if self.remote then self.remote:close(); self.remote = nil end
        return nil, err
    end
    return true
end

--- A button press. While a button is held (quiet) nothing is redrawn, so the repeats stay fast.
function RemoteScreen:press(code, quiet)
    local ok, err = self:press_quiet(code)
    if not ok then self:set_status(tostring(err or _("Could not reach the TV."))); return end
    if self.status ~= "" and not quiet then self:set_status("") end
end

-- The TV pings now and then and drops us if nobody answers, so look for messages about once a second while open.
function RemoteScreen:start_polling()
    if self.polling then return end
    self.polling = true
    local function tick()
        if not self.polling then return end
        if self.remote and self.remote:alive() then
            if not self.remote:poll() then self.remote:close(); self.remote = nil end
        end
        UIManager:scheduleIn(1, tick)
    end
    self.tick = tick
    UIManager:scheduleIn(1, tick)
end

function RemoteScreen:stop()
    self.polling = false
    if self.tick then UIManager:unschedule(self.tick) end
    if self.remote then self.remote:close(); self.remote = nil end
end

-- ---- setting up ----
function RemoteScreen:setup()
    if not Config.have_certificate() then
        UIManager:show(InfoMessage:new{ text = _("This Kindle has no TV certificate yet. Run the installer again from your computer: it makes one and copies it here."), timeout = 8 })
        return
    end
    local dialog
    dialog = InputDialog:new{
        title = _("TV address (on your Wi-Fi)"),
        input = Config.host() or "192.168.",
        input_hint = "192.168.1.50",
        buttons = { {
            { text = _("Cancel"), callback = function() UIManager:close(dialog) end },
            { text = _("Next"), is_enter_default = true, callback = function()
                local host, why = Config.clean_host(dialog:getInputText())
                if not host then UIManager:show(InfoMessage:new{ text = _(why), timeout = 5 }); return end
                UIManager:close(dialog)
                self:pair(host)
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function RemoteScreen:pair(host)
    self:stop()
    local session, err = Atv.pair_start(host, Config.cert_path(), Config.key_path(), self:net_opts())
    if not session then
        UIManager:show(InfoMessage:new{ text = tostring(err), timeout = 8 })
        return
    end
    self:ask_code(host, session)
end

function RemoteScreen:ask_code(host, session)
    local dialog
    dialog = InputDialog:new{
        title = _("Code shown on the TV"),
        input = "", input_hint = "6 letters or numbers",
        buttons = { {
            { text = _("Cancel"), callback = function() Atv.pair_cancel(session); UIManager:close(dialog) end },
            { text = _("Pair"), is_enter_default = true, callback = function()
                local code = dialog:getInputText()
                local ok, why, kind = Atv.pair_finish(session, code, Config.cert_path(), Atv.sha256, self:net_opts())
                if ok then
                    UIManager:close(dialog)
                    Config.save(host, true)
                    self:set_status(string.format(_("Paired. TV: %s"), host))
                elseif kind == "code" then
                    UIManager:show(InfoMessage:new{ text = tostring(why), timeout = 5 }) -- same session, try another code
                else
                    UIManager:close(dialog)
                    UIManager:show(InfoMessage:new{ text = tostring(why), timeout = 8 })
                end
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function RemoteScreen:onClose()
    self:stop()
    UIManager:close(self)
    UIManager:setDirty("all", "full")
    return true
end

return RemoteScreen
