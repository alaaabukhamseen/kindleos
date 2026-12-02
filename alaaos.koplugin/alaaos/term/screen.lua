-- The Alaa OS terminal screen: a text grid (drawn from the emulator), a row of special keys, and KOReader's on-screen
-- keyboard. Everything typed goes straight to the shell, one key at a time, so vi, nano, less and top work.
local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local ButtonTable = require("ui/widget/buttontable")
local Device = require("device")
local Emu = require("alaaos.term.emu")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local Pty = require("alaaos.term.pty")
local RenderText = require("ui/rendertext")
local Size = require("ui/size")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Widget = require("ui/widget/widget")
local _ = require("gettext")

local Screen = Device.screen

local FONT_NAMES = { "DroidSansMono.ttf", "NotoSansMono-Regular.ttf", "FreeMono.ttf" }
local DEFAULT_FONT_SIZE, MIN_FONT_SIZE, MAX_FONT_SIZE = 11, 7, 24

local function load_face(size)
    for _, name in ipairs(FONT_NAMES) do
        local ok, face = pcall(Font.getFace, Font, name, size)
        if ok and face then return face end
    end
    return Font:getFace("infont", size)
end

--------------------------------------------------------------------------------------------------- the text grid

local Grid = Widget:extend{ term = nil }

function Grid:getSize() return self.dimen end

function Grid:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local t = self.term
    local emu = t.emu
    local cw, ch, asc = t.cw, t.ch, t.ascender
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, Blitbuffer.COLOR_WHITE)
    -- what is on show: the screen, or (scrolled back) older lines above it
    local offset = t.view_offset
    local sb = emu.sb
    for r = 1, emu.rows do
        local row
        local idx = r - offset                       -- r-th line of the view; <= 0 means scrollback
        if idx >= 1 then row = emu.screen[idx]
        else row = sb[#sb + idx] end
        if row then
            local ry = y + (r - 1) * ch
            local cx = 1
            local cols = emu.cols
            while cx <= cols do
                local at = row.at[cx]
                -- one run = the same look all the way; plain ASCII is drawn in one go, anything else one cell at a time
                local ex = cx
                while ex < cols and row.at[ex + 1] == at do ex = ex + 1 end
                local inv = bit.band(at, Emu.INVERSE) ~= 0
                local px = x + (cx - 1) * cw
                if inv then bb:paintRect(px, ry, (ex - cx + 1) * cw, ch, Blitbuffer.COLOR_BLACK) end
                local fg = inv and Blitbuffer.COLOR_WHITE or (bit.band(at, Emu.DIM) ~= 0 and Blitbuffer.COLOR_DARK_GRAY or Blitbuffer.COLOR_BLACK)
                local bold = bit.band(at, Emu.BOLD) ~= 0
                local s = table.concat(row.ch, "", cx, ex)
                if s:find("^[ -~]*$") then
                    if s:find("%S") then
                        RenderText:renderUtf8Text(bb, px, ry + asc, t.face, s, false, bold, fg, (ex - cx + 1) * cw + 2)
                    end
                else
                    for c = cx, ex do
                        local g = row.ch[c]
                        if g ~= " " then
                            RenderText:renderUtf8Text(bb, x + (c - 1) * cw, ry + asc, t.face, g, false, bold, fg, cw + 2)
                        end
                    end
                end
                if bit.band(at, Emu.UNDERLINE) ~= 0 then
                    bb:paintRect(px, ry + ch - 2, (ex - cx + 1) * cw, 1, fg)
                end
                cx = ex + 1
            end
        end
    end
    -- the cursor: a solid block (drawn in reverse over the character under it)
    if emu.cursor_visible and offset == 0 and not t.exited then
        local cxp, cyp = x + (emu.cx - 1) * cw, y + (emu.cy - 1) * ch
        local row = emu.screen[emu.cy]
        bb:invertRect(cxp, cyp, cw, ch)
    end
end

--------------------------------------------------------------------------------------------------- the screen

local Terminal = InputContainer:extend{
    name = "alaaos_terminal",
    covers_fullscreen = true,
    -- the keyboard is a window on top of this one; without this flag KOReader would give it every tap
    is_always_active = true,
    ctrl = false, alt = false,
    view_offset = 0,
    exited = false,
}

--- Open the terminal. opts: cwd, shell.
function Terminal.open(opts)
    local t = Terminal:new{ opts = opts or {} }
    UIManager:show(t)
    require("alaaos.repaint").full()
    return t
end

function Terminal:init()
    self.sw, self.sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.sw, h = self.sh }
    self.font_size = G_reader_settings:readSetting("alaaos_term_font_size") or DEFAULT_FONT_SIZE
    self:measureFont()
    self.kb_open = G_reader_settings:nilOrTrue("alaaos_term_keyboard")
    self.grid = Grid:new{ term = self, dimen = Geom:new{ w = 1, h = 1 } }
    self:buildKeybar()
    self.cols, self.rows = self:fitSize()
    self.emu = Emu.new(self.cols, self.rows)
    self:layout()
    self.key_events = Device:hasKeys() and { Close = { { "Back" } } } or {}
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = self.dimen } },
        Swipe = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        TerminalHold = { GestureRange:new{ ges = "hold", range = self.dimen } },
    }
    self:startShell()
end

function Terminal:paintTo(bb, x, y)
    -- white everywhere first, or the screen underneath shows through between the text and the keys
    bb:paintRect(x, y, self.sw, self.sh, Blitbuffer.COLOR_WHITE)
    InputContainer.paintTo(self, bb, x, y)
end

function Terminal:measureFont()
    self.face = load_face(self.font_size)
    local m = RenderText:sizeUtf8Text(0, Screen:getWidth(), self.face, "M", false, false)
    self.cw = math.max(4, math.ceil(m.x))
    local h, asc = self.face.ftsize:getHeightAndAscender()
    self.ch = math.max(8, math.ceil(h))
    self.ascender = math.ceil(asc)
end

--- The keyboard (made once, shown and hidden). It types into this screen through `inputbox`.
function Terminal:getKeyboard()
    if not self.vk then
        local VirtualKeyboard = require("ui/widget/virtualkeyboard")
        self.vk = VirtualKeyboard:new{ inputbox = self:makeInputBox(), enter_callback = function() end }
    end
    return self.vk
end

--- A stand-in for a text box: the keyboard calls these functions, and each becomes bytes for the shell.
function Terminal:makeInputBox()
    local t = self
    local box = { parent = nil }
    function box:addChars(text) t:sendTyped(text) end
    function box:delChar() t:send("\127") end
    function box:delWord() t:send("\23") end
    function box:delToStartOfLine() t:send("\21") end
    function box:leftChar() t:sendKey("left") end
    function box:rightChar() t:sendKey("right") end
    function box:upLine() t:sendKey("up") end
    function box:downLine() t:sendKey("down") end
    function box:goToStartOfLine() t:sendKey("home") end
    function box:goToEndOfLine() t:sendKey("end") end
    function box:scrollUp() t:sendKey("pgup") end
    function box:scrollDown() t:sendKey("pgdn") end
    return box
end

function Terminal:keyboardHeight()
    if not self.kb_open then return 0 end
    return self:getKeyboard().height or 0
end

--- How many columns and rows fit above the key row (and the keyboard, when it is up).
function Terminal:fitSize()
    local avail_h = self.sh - self.keybar_h - self:keyboardHeight() - Size.line.thick
    local rows = math.max(5, math.floor(avail_h / self.ch))
    local cols = math.max(20, math.floor((self.sw - 4) / self.cw))
    return cols, rows
end

function Terminal:buildKeybar()
    local function btn(id, text, cb) return { id = id, text = text, callback = cb, font_bold = true } end
    local ctrl_text = self.ctrl and "[Ctrl]" or "Ctrl"
    local alt_text = self.alt and "[Alt]" or "Alt"
    self.keybar = ButtonTable:new{
        width = self.sw,
        buttons = { {
            btn("kb", "\u{2328}", function() self:toggleKeyboard() end),
            btn("esc", "Esc", function() self:sendKey("esc") end),
            btn("tab", "Tab", function() self:sendKey("tab") end),
            btn("ctrl", ctrl_text, function() self.ctrl = not self.ctrl; self:refreshKeybar() end),
            btn("alt", alt_text, function() self.alt = not self.alt; self:refreshKeybar() end),
            btn("up", "\u{2191}", function() self:sendKey("up") end),
            btn("down", "\u{2193}", function() self:sendKey("down") end),
            btn("left", "\u{2190}", function() self:sendKey("left") end),
            btn("right", "\u{2192}", function() self:sendKey("right") end),
            btn("menu", "\u{22EF}", function() self:showMenu() end),
        } },
        show_parent = self,
        zero_sep = false,
    }
    self.keybar_h = self.keybar:getSize().h
end

function Terminal:refreshKeybar()
    self:buildKeybar()
    self:layout()
    UIManager:setDirty(self, "ui", self.keybar.dimen)
end

function Terminal:layout()
    local grid_h = self.rows * self.ch
    self.grid.dimen = Geom:new{ x = 0, y = 0, w = self.sw, h = grid_h }
    self.keybar_y = self.sh - self.keybar_h - self:keyboardHeight()
    self[1] = VerticalGroup:new{
        align = "left",
        self.grid,
        VerticalSpan:new{ width = math.max(0, self.keybar_y - grid_h) },
        self.keybar,
    }
end

--------------------------------------------------------------------------------------------------- shell

function Terminal:startShell()
    local here = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "."
    local terminfo = here .. "/terminfo"
    local lfs = require("libs/libkoreader-lfs")
    if lfs.attributes(terminfo, "mode") ~= "directory" then terminfo = nil end
    local cwd = self.opts.cwd or "/mnt/us"
    if lfs.attributes(cwd, "mode") ~= "directory" then cwd = os.getenv("HOME") or "/" end
    local pty, err = Pty.open{ cols = self.cols, rows = self.rows, cwd = cwd, shell = self.opts.shell, terminfo = terminfo }
    if not pty then
        self.exited = true
        UIManager:nextTick(function()
            UIManager:show(InfoMessage:new{ text = _("The terminal could not start.") .. "\n" .. tostring(err) })
        end)
        return
    end
    self.pty = pty
    self.poll_delay = 0.05
    self:schedulePoll()
    if self.kb_open then
        UIManager:nextTick(function() if not self.closed then UIManager:show(self:getKeyboard()) end end)
    end
end

function Terminal:schedulePoll()
    UIManager:unschedule(self.pollTick)
    self.pollTick = self.pollTick or function() self:poll() end
    UIManager:scheduleIn(self.poll_delay, self.pollTick)
end

function Terminal:poll()
    if self.closed or not self.pty then return end
    local data = self.pty:read()
    if data ~= "" then
        self.emu:feed(data)
        local reply = self.emu:take_reply()
        if reply then self.pty:write(reply) end
        if self.view_offset ~= 0 then self.view_offset = 0 end
        if self.emu.title then self.title = self.emu.title end
        self:repaintGrid()
        self.poll_delay = 0.06
    else
        -- nothing to show: look less often (saves battery), but quickly again after a key press or output
        self.poll_delay = math.min(0.4, self.poll_delay * 1.5)
    end
    if self.pty.dead and not self.pty:alive() then
        self.exited = true
        self.emu:feed("\r\n\27[7m[the shell has ended - tap to close]\27[0m")
        self:repaintGrid()
        return
    end
    self:schedulePoll()
end

function Terminal:repaintGrid()
    local first, last
    if self.emu.all_dirty then
        first, last = 1, self.emu.rows
    else
        for y in pairs(self.emu.dirty) do
            if not first or y < first then first = y end
            if not last or y > last then last = y end
        end
    end
    self.emu.all_dirty = false
    self.emu.dirty = {}
    -- always include the cursor row (the cursor moves without changing text)
    local cy = self.emu.cy
    first = math.min(first or cy, cy, self.prev_cy or cy)
    last = math.max(last or cy, cy, self.prev_cy or cy)
    self.prev_cy = cy
    local region = Geom:new{ x = 0, y = (first - 1) * self.ch, w = self.sw, h = (last - first + 1) * self.ch }
    UIManager:setDirty(self, function() return (last - first > 10) and "partial" or "ui", region end)
end

--------------------------------------------------------------------------------------------------- keys

function Terminal:send(bytes)
    if not self.pty or self.exited then return end
    self.pty:write(bytes)
    self.poll_delay = 0.03
    self:schedulePoll()
end

function Terminal:sendKey(name)
    local seq = self.emu:key(name)
    if not seq then return end
    if self.alt then seq = "\27" .. seq; self.alt = false; self:refreshKeybar() end
    self.ctrl = false
    self:send(seq)
end

--- Typed text (from the keyboard): Ctrl and Alt apply to the next character only.
function Terminal:sendTyped(text)
    if text == "\n" then return self:sendKey("enter") end
    local ctrl, alt = self.ctrl, self.alt
    if ctrl or alt then
        self.ctrl, self.alt = false, false
        self:refreshKeybar()
    end
    self:send(self.emu:typed(text, ctrl, alt))
end

function Terminal:toggleKeyboard()
    self.kb_open = not self.kb_open
    G_reader_settings:saveSetting("alaaos_term_keyboard", self.kb_open)
    local vk = self:getKeyboard()
    if self.kb_open then UIManager:show(vk) else UIManager:close(vk) end
    self:applySize()
end

--- The space for the grid changed (keyboard shown or hidden, font size): resize everything.
function Terminal:applySize()
    local cols, rows = self:fitSize()
    if cols ~= self.emu.cols or rows ~= self.emu.rows then
        self.emu:resize(cols, rows)
        self.cols, self.rows = cols, rows
        if self.pty then self.pty:resize(cols, rows) end
    end
    self:layout()
    self.view_offset = 0
    UIManager:setDirty(self, "ui")
    self.poll_delay = 0.05
    if self.pty then self:schedulePoll() end
end

function Terminal:changeFont(delta)
    local size = math.max(MIN_FONT_SIZE, math.min(MAX_FONT_SIZE, self.font_size + delta))
    if size == self.font_size then return end
    self.font_size = size
    G_reader_settings:saveSetting("alaaos_term_font_size", size)
    self:measureFont()
    self:applySize()
end

--------------------------------------------------------------------------------------------------- touch

--- Because this screen gets events even with windows on top (see is_always_active), touch handlers must check that
--- nothing but the keyboard is above it, or a tap on a menu would also act here.
function Terminal:isOnTop()
    local top = UIManager:getTopmostVisibleWidget()
    return top == self or (self.vk ~= nil and top == self.vk)
end

function Terminal:onTap(arg, ges)
    if not self:isOnTop() then return end
    if self.exited and self.pty then
        self:onClose()
        return true
    end
    if self.exited then return true end
    -- a tap on the text shows or hides the keyboard
    if ges.pos.y < self.grid.dimen.h then
        self:toggleKeyboard()
        return true
    end
end

function Terminal:onSwipe(arg, ges)
    if not self:isOnTop() then return end
    if ges.pos.y >= self.grid.dimen.h then return end
    local dir = ges.direction
    if dir ~= "north" and dir ~= "south" then return end
    if self.emu.in_alt then
        -- vi, less, ... : a swipe pages through the file
        self:sendKey(dir == "north" and "pgdn" or "pgup")
    else
        local step = math.max(1, math.floor(self.emu.rows / 2))
        local maxoff = #self.emu.sb
        if dir == "south" then self.view_offset = math.min(maxoff, self.view_offset + step)
        else self.view_offset = math.max(0, self.view_offset - step) end
        UIManager:setDirty(self, "partial", self.grid.dimen)
    end
    return true
end

--- Copying: show the text in a viewer where a long press (or press and drag) on a word or lines copies them.
function Terminal:copyView()
    local Notification = require("ui/widget/notification")
    local TextViewer = require("ui/widget/textviewer")
    local text = self.emu:dump(150)
    if text == "" then text = " " end
    self.copy_text = text
    local function copy(what)
        if Device:hasClipboard() then
            Device.input.setClipboardText(what)
            UIManager:show(Notification:new{ text = _("Copied.") })
        end
    end
    -- the keyboard is a modal window and would stay on top of the viewer: put it away while copying
    if self.kb_open and self.vk then UIManager:close(self.vk) end
    local function restore_keyboard()
        if self.kb_open and self.vk and not self.closed then UIManager:show(self.vk) end
    end
    -- a selection made with the finger is copied by the viewer itself; remember it, so that "send" sends just that
    local selected
    local function payload() return selected or text end
    local viewer
    viewer = TextViewer:new{
        close_callback = restore_keyboard,
        title = _("Hold on text, drag, let go: copied"),
        text = text,
        text_type = "code",
        text_selection_callback = function(sel)
            selected = sel
            copy(sel)
            UIManager:show(Notification:new{ text = _("Copied. \"Copy and send to website\" sends just this.") })
        end,
        buttons_table = {
            {
                { id = "copy_all", text = _("Copy all"), callback = function() selected = nil; copy(text) end },
                { text = _("Copy screen"), callback = function() selected = self.emu:dump(0); copy(selected) end },
                { text = _("Close"), callback = function() UIManager:close(viewer) end },
            },
            {
                { id = "send", text = _("Copy and send to website"), callback = function()
                    copy(payload())
                    self:sendToWebsite(payload())
                end },
            },
        },
    }
    UIManager:show(viewer)
end

--- Save text as a note and, when the Kindle is connected to the website, send it (asking for Wi-Fi if it is off).
function Terminal:sendToWebsite(text)
    local Notification = require("ui/widget/notification")
    local Share = require("alaaos.term.share")
    local note, trimmed = Share.save(text)
    if not note then
        UIManager:show(InfoMessage:new{ text = _("There is nothing to send."), timeout = 3 })
        return
    end
    local extra = trimmed and ("\n" .. _("It was too long: only the last part was kept.")) or ""
    if not require("alaaos.sync").is_configured() then
        UIManager:show(InfoMessage:new{ text = _("Copied and saved as a note on the Kindle.") .. "\n" ..
            _("Connect to your website (Alaa OS > Connection) to send it.") .. extra })
        return
    end
    local NetworkMgr = require("ui/network/manager")
    NetworkMgr:runWhenOnline(function()
        local ok, why = Share.push()
        if ok then
            UIManager:show(InfoMessage:new{ text = _("Copied and sent. It is in the Notes tab of your website.") .. extra, timeout = 4 })
        else
            UIManager:show(InfoMessage:new{ text = _("Copied and saved as a note. It could not be sent now:") .. "\n" .. tostring(why) ..
                "\n" .. _("It goes with the next sync.") .. extra })
        end
    end)
end

function Terminal:onTerminalHold(arg, ges)
    if not self:isOnTop() then return end
    if self.exited or ges.pos.y >= self.grid.dimen.h then return end
    self:copyView()
    return true
end

function Terminal:showMenu()
    local dialog
    local function item(text, cb)
        return { { text = text, callback = function() UIManager:close(dialog); cb() end } }
    end
    dialog = ButtonDialog:new{
        title = self.title or _("Terminal"),
        buttons = {
            { { text = "Ctrl-C", callback = function() UIManager:close(dialog); self:send("\3") end },
              { text = "Ctrl-D", callback = function() UIManager:close(dialog); self:send("\4") end },
              { text = "Ctrl-Z", callback = function() UIManager:close(dialog); self:send("\26") end } },
            { { text = "Page up", callback = function() UIManager:close(dialog); self:sendKey("pgup") end },
              { text = "Page down", callback = function() UIManager:close(dialog); self:sendKey("pgdn") end },
              { text = "Home", callback = function() UIManager:close(dialog); self:sendKey("home") end },
              { text = "End", callback = function() UIManager:close(dialog); self:sendKey("end") end } },
            { { text = "Delete", callback = function() UIManager:close(dialog); self:sendKey("delete") end },
              { text = _("Copy..."), callback = function() UIManager:close(dialog); self:copyView() end },
              { text = _("Paste"), callback = function() UIManager:close(dialog); self:paste() end } },
            { { text = _("Smaller text"), callback = function() UIManager:close(dialog); self:changeFont(-1) end },
              { text = _("Bigger text"), callback = function() UIManager:close(dialog); self:changeFont(1) end } },
            item(_("Redraw the screen"), function() UIManager:setDirty("all", "full") end),
            item(_("Close the terminal"), function() self:onClose() end),
        },
    }
    UIManager:show(dialog)
end

function Terminal:paste()
    local text = Device.input and Device.input.getClipboardText and Device.input.getClipboardText()
    if text and text ~= "" then
        if self.emu.bracketed_paste then text = "\27[200~" .. text .. "\27[201~" end
        self:send(text)
    else
        UIManager:show(InfoMessage:new{ text = _("There is nothing to paste. Copy text in a book first."), timeout = 3 })
    end
end

function Terminal:onClose()
    if self.closed then return true end
    self.closed = true
    UIManager:unschedule(self.pollTick)
    if self.pty then self.pty:close(); self.pty = nil end
    if self.vk then UIManager:close(self.vk) end
    UIManager:close(self)
    UIManager:setDirty("all", "full")
    return true
end

return Terminal
