-- KindleOS > TV remote: buttons for an Android TV / Google TV on your home Wi-Fi. First time: type the TV's address, then
-- the 6-character code the TV shows. After that the screen opens straight to the buttons.
local Atv = require("kindleos.tv.atv")
local Blitbuffer = require("ffi/blitbuffer")
local ButtonTable = require("ui/widget/buttontable")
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
local TitleBar = require("ui/widget/titlebar")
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
    local nrows = paired and 9 or 2
    -- rows share the space left under the title and the status line, so every button is on the screen
    local status_h = math.floor(self.sh * 0.07)
    local avail = self.sh - self.titlebar:getHeight() - status_h
    local kh = math.max(Screen:scaleBySize(48), math.min(math.floor(self.sh * 0.085), math.floor(avail / nrows)))
    local function key(label, code, size)
        return { text = label, height = kh, font_size = size or 30, callback = function() self:press(code) end }
    end
    local blank = { text = " ", height = kh, enabled = false }
    local rows
    if paired then
        rows = {
            { key(_("Power"), K.POWER), key(_("Input"), K.TV_INPUT), key(_("Mute"), K.MUTE) },
            { key(_("Vol +"), K.VOLUME_UP), key("▲", K.UP, 36), key(_("Ch +"), K.CHANNEL_UP) },
            { key("◀", K.LEFT, 36), key(_("OK"), K.OK, 34), key("▶", K.RIGHT, 36) },
            { key(_("Vol -"), K.VOLUME_DOWN), key("▼", K.DOWN, 36), key(_("Ch -"), K.CHANNEL_DOWN) },
            { key(_("Back"), K.BACK), key(_("Home"), K.HOME), key(_("Menu"), K.MENU) },
            { key("⏪", K.REWIND, 34), key("⏯", K.PLAY_PAUSE, 34), key("⏩", K.FAST_FORWARD, 34) },
            { key(_("Settings"), K.SETTINGS, 26), { text = _("Type text…"), height = kh, font_size = 26, callback = function() self:type_text() end }, key(_("Info"), K.INFO, 26) },
        }
    else
        rows = { { { text = _("Set up TV"), height = kh, font_size = 32, callback = function() self:setup() end } } }
    end
    rows[#rows + 1] = {
        { text = _("Change TV"), height = kh, font_size = 26, callback = function() self:setup() end },
        { text = _("Close"), height = kh, font_size = 26, callback = function() self:onClose() end },
    }
    self.buttons = ButtonTable:new{ width = self.sw, show_parent = self, zero_sep = false, buttons = rows }
    local message = self.status ~= "" and self.status
        or paired and string.format(_("TV: %s"), Config.host())
        or _("No TV set up yet.\n\nTurn the TV on, put it on the same Wi-Fi as this Kindle, then tap Set up TV.")
    local body_h = self.sh - self.titlebar:getHeight() - self.buttons:getSize().h
    local body = CenterContainer:new{
        dimen = Geom:new{ w = self.sw, h = math.max(0, body_h) },
        TextBoxWidget:new{ width = self.sw - 2 * Screen:scaleBySize(20), alignment = "center", face = Font:getFace("cfont", paired and 22 or 26), text = message },
    }
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = self.sw, height = self.sh,
        VerticalGroup:new{ align = "left", self.titlebar, body, self.buttons },
    }
end

--- Type on the TV: write the text here, it is sent as key presses (select the TV's search box first).
function RemoteScreen:type_text()
    local dialog
    local function send(text, enter)
        local ok, err = self:connect()
        local sent, skipped
        if ok then
            sent, skipped = self.remote:send_text(text)
            if sent and enter then ok, err = self.remote:send_key(K.ENTER) end
            if not sent then ok, err = nil, skipped end
        end
        if not ok then
            if self.remote then self.remote:close(); self.remote = nil end
            self:set_status(tostring(err or _("Could not reach the TV.")))
            return
        end
        local note = string.format(_("Typed %d characters."), sent)
        if skipped and skipped > 0 then note = note .. " " .. string.format(_("%d skipped (the TV has no key for them, like Arabic letters)."), skipped) end
        self:set_status(note)
    end
    dialog = InputDialog:new{
        title = _("Type on the TV (select its search box first)"),
        input = "", input_hint = _("letters, numbers, space"),
        buttons = {
            { { text = _("Close"), callback = function() UIManager:close(dialog) end },
              { text = _("Delete key"), callback = function() self:press(K.DELETE) end } },
            { { text = _("Send"), callback = function() send(dialog:getInputText(), false); dialog:setInputText("") end },
              { text = _("Send + Enter"), is_enter_default = true, callback = function() send(dialog:getInputText(), true); UIManager:close(dialog) end } },
        },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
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

function RemoteScreen:press(code)
    local ok, err = self:connect()
    if ok then ok, err = self.remote:send_key(code) end
    if not ok then
        if self.remote then self.remote:close(); self.remote = nil end
        self:set_status(tostring(err or _("Could not reach the TV.")))
        return
    end
    self:set_status(string.format(_("TV: %s"), Config.host()))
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
