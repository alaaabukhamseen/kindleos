-- The KindleOS terminal screen: a text grid (drawn from the emulator), a row of special keys, and KOReader's on-screen
-- keyboard. Everything typed goes straight to the shell, one key at a time, so vi, nano, less and top work.
local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local ButtonTable = require("ui/widget/buttontable")
local Device = require("device")
local Emu = require("kindleos.term.emu")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local Manager = require("kindleos.term.manager")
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
    local emu = t.s.emu
    local cw, ch, asc = t.cw, t.ch, t.ascender
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, Blitbuffer.COLOR_WHITE)
    -- what is on show: the screen, or (scrolled back) older lines above it
    local offset = t.s.view_offset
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
    if emu.cursor_visible and offset == 0 and not t.s.exited then
        local cxp, cyp = x + (emu.cx - 1) * cw, y + (emu.cy - 1) * ch
        local row = emu.screen[emu.cy]
        bb:invertRect(cxp, cyp, cw, ch)
    end
end

--------------------------------------------------------------------------------------------------- the screen

local Terminal = InputContainer:extend{
    name = "kindleos_terminal",
    covers_fullscreen = true,
    -- the keyboard is a window on top of this one; without this flag KOReader would give it every tap
    is_always_active = true,
    ctrl = false, alt = false,
}

--- Open the terminal. It shows the tabs that are already running (opening it again never starts over).
--- opts: cwd, shell.
function Terminal.open(opts)
    if Manager.visible() then return Manager.screen end
    local t = Terminal:new{ opts = opts or {} }
    UIManager:show(t)
    require("kindleos.refresh").opened("terminal")
    return t
end

function Terminal:init()
    self.sw, self.sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.sw, h = self.sh }
    self.font_size = G_reader_settings:readSetting("kindleos_term_font_size") or DEFAULT_FONT_SIZE
    self:measureFont()
    self.kb_open = G_reader_settings:nilOrTrue("kindleos_term_keyboard")
    self.grid = Grid:new{ term = self, dimen = Geom:new{ w = 1, h = 1 } }
    self:buildKeybar()
    self.tabbar_h = 0
    self:buildTabs()
    self.cols, self.rows = self:fitSize()
    if #Manager.sessions == 0 then
        local s, err = Manager.new_session(self.cols, self.rows, self.opts)
        if not s then
            -- no shell could start: show why, in a screen that closes on a tap
            local Emu = require("kindleos.term.emu")
            s = { emu = Emu.new(self.cols, self.rows), exited = true, view_offset = 0 }
            s.emu:feed(_("The terminal could not start.") .. "\r\n" .. tostring(err))
            self.dummy = true
        end
        self.s = s
    else
        self.s = Manager.current()
        self.s.unread = false
        self:fit(self.s)
    end
    Manager.screen = self
    self:buildTabs()
    self:layout()
    self.key_events = Device:hasKeys() and { Close = { { "Back" } } } or {}
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = self.dimen } },
        Swipe = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        TerminalHold = { GestureRange:new{ ges = "hold", range = self.dimen } },
    }
    Manager.wake(0.05)
    if self.kb_open then
        UIManager:nextTick(function() if not self.closed then UIManager:show(self:getKeyboard()) end end)
    end
end

--- Make a session's size match the room this screen has (the shell is told, so programs redraw).
function Terminal:fit(s)
    local cols, rows = self:fitSize()
    if s.emu.cols ~= cols or s.emu.rows ~= rows then
        s.emu:resize(cols, rows)
        if s.pty then s.pty:resize(cols, rows) end
    end
    self.cols, self.rows = cols, rows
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
    local avail_h = self.sh - self.tabbar_h - self.keybar_h - self:keyboardHeight() - Size.line.thick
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
    self.grid.dimen = Geom:new{ x = 0, y = self.tabbar_h, w = self.sw, h = grid_h }
    self.keybar_y = self.sh - self.keybar_h - self:keyboardHeight()
    self[1] = VerticalGroup:new{
        align = "left",
        self.tabbar,
        self.grid,
        VerticalSpan:new{ width = math.max(0, self.keybar_y - self.tabbar_h - grid_h) },
        self.keybar,
    }
end

--- The row of tabs: 1 2 3 ... [+] [Hide]. The tab you are in is in brackets; a dot means new output in another tab.
function Terminal:buildTabs()
    local small = math.floor(self.sw * 0.14)
    local n = #Manager.sessions
    local btns = {}
    local tab_w = n > 0 and math.floor((self.sw - 2 * small - 4 * n) / n) or 0
    for i, s in ipairs(Manager.sessions) do
        local label = tostring(i)
        if s.exited then label = label .. "\u{2715}" elseif s.unread then label = label .. "\u{2022}" end
        if i == Manager.active then label = "[" .. label .. "]" end
        btns[#btns + 1] = { id = "tab" .. i, text = label, width = tab_w, font_bold = i == Manager.active, font_size = 24,
            callback = function() self:switchTo(i) end }
    end
    if n < Manager.MAX then
        btns[#btns + 1] = { id = "newtab", text = "+", width = small, font_bold = true, font_size = 28, callback = function() self:newTab() end }
    else
        btns[#btns + 1] = { id = "newtab", text = "", width = small, enabled = false, callback = function() end }
    end
    btns[#btns + 1] = { id = "hide", text = _("Hide"), width = small, font_size = 22, callback = function() self:onClose() end }
    self.tabbar = ButtonTable:new{ width = self.sw, buttons = { btns }, show_parent = self, zero_sep = false }
    self.tabbar_h = self.tabbar:getSize().h
end

function Terminal:onTabsChanged()
    self:buildTabs()
    self:layout()
    UIManager:setDirty(self, "ui", Geom:new{ x = 0, y = 0, w = self.sw, h = self.tabbar_h })
end

function Terminal:switchTo(i)
    local s = Manager.sessions[i]
    if not s or s == self.s then return end
    Manager.active = i
    self.s = s
    s.unread = false
    self:fit(s)
    self:buildTabs()
    self:layout()
    UIManager:setDirty(self, "ui")
    require("kindleos.refresh").opened("terminal", 0.2) -- a different screen's text: clear the ghost of the last one
end

function Terminal:newTab()
    local s, err = Manager.new_session(self.cols, self.rows, self.opts)
    if not s then
        UIManager:show(InfoMessage:new{ text = tostring(err), timeout = 4 })
        return
    end
    self.s = s
    self:fit(s)
    self:buildTabs()
    self:layout()
    UIManager:setDirty(self, "ui")
end

--- End the tab you are in: its shell is stopped. With no tabs left the terminal screen is closed.
function Terminal:endTab()
    if self.dummy then return self:onClose() end
    local left = Manager.remove(Manager.active)
    if left == 0 then return self:onClose() end
    self.s = Manager.current()
    self.s.unread = false
    self:fit(self.s)
    self:buildTabs()
    self:layout()
    UIManager:setDirty(self, "ui")
    require("kindleos.refresh").opened("terminal", 0.2)
end

--------------------------------------------------------------------------------------------------- shell

--- The shell of the tab on screen wrote something (called by the manager).
function Terminal:onOutput(s)
    if s ~= self.s then return end
    self:repaintGrid()
    require("kindleos.refresh").tick("terminal")
end

function Terminal:repaintGrid()
    local emu = self.s.emu
    local first, last
    if emu.all_dirty then
        first, last = 1, emu.rows
    else
        for y in pairs(emu.dirty) do
            if not first or y < first then first = y end
            if not last or y > last then last = y end
        end
    end
    emu.all_dirty = false
    emu.dirty = {}
    -- always include the cursor row (the cursor moves without changing text)
    local cy = emu.cy
    first = math.min(first or cy, cy, self.prev_cy or cy)
    last = math.max(last or cy, cy, self.prev_cy or cy)
    self.prev_cy = cy
    local region = Geom:new{ x = 0, y = self.tabbar_h + (first - 1) * self.ch, w = self.sw, h = (last - first + 1) * self.ch }
    UIManager:setDirty(self, function() return (last - first > 10) and "partial" or "ui", region end)
end

--------------------------------------------------------------------------------------------------- keys

function Terminal:send(bytes)
    if not self.s.pty or self.s.exited then return end
    self.s.pty:write(bytes)
    Manager.wake(0.03)
end

function Terminal:sendKey(name)
    local seq = self.s.emu:key(name)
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
    self:send(self.s.emu:typed(text, ctrl, alt))
end

function Terminal:toggleKeyboard()
    self.kb_open = not self.kb_open
    G_reader_settings:saveSetting("kindleos_term_keyboard", self.kb_open)
    local vk = self:getKeyboard()
    if self.kb_open then UIManager:show(vk) else UIManager:close(vk) end
    self:applySize()
end

--- The space for the grid changed (keyboard shown or hidden, font size): resize everything.
function Terminal:applySize()
    self:fit(self.s)
    self:layout()
    self.s.view_offset = 0
    UIManager:setDirty(self, "ui")
    Manager.wake(0.05)
end

function Terminal:changeFont(delta)
    local size = math.max(MIN_FONT_SIZE, math.min(MAX_FONT_SIZE, self.font_size + delta))
    if size == self.font_size then return end
    self.font_size = size
    G_reader_settings:saveSetting("kindleos_term_font_size", size)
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

--- Is this a touch on the text area (not the tabs, not the key row)?
function Terminal:inGrid(pos)
    return pos.y >= self.tabbar_h and pos.y < self.tabbar_h + self.rows * self.ch
end

function Terminal:onTap(arg, ges)
    if not self:isOnTop() then return end
    -- a finished shell: a tap ends its tab (or closes the screen when no shell could be started)
    if self.s.exited then
        if self:inGrid(ges.pos) then self:endTab(); return true end
        return
    end
    -- a tap on the text shows or hides the keyboard
    if self:inGrid(ges.pos) then
        self:toggleKeyboard()
        return true
    end
end

function Terminal:onSwipe(arg, ges)
    if not self:isOnTop() then return end
    if not self:inGrid(ges.pos) then return end
    local dir = ges.direction
    if dir ~= "north" and dir ~= "south" then return end
    local s = self.s
    if s.emu.in_alt then
        -- vi, less, ... : a swipe pages through the file
        self:sendKey(dir == "north" and "pgdn" or "pgup")
    else
        local step = math.max(1, math.floor(s.emu.rows / 2))
        local maxoff = #s.emu.sb
        if dir == "south" then s.view_offset = math.min(maxoff, s.view_offset + step)
        else s.view_offset = math.max(0, s.view_offset - step) end
        UIManager:setDirty(self, "partial", self.grid.dimen)
    end
    return true
end

--- Copying: show the text in a viewer where a long press (or press and drag) on a word or lines copies them.
function Terminal:copyView()
    local Notification = require("ui/widget/notification")
    local TextViewer = require("ui/widget/textviewer")
    local text = self.s.emu:dump(150)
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
                { text = _("Copy screen"), callback = function() selected = self.s.emu:dump(0); copy(selected) end },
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
    local Share = require("kindleos.term.share")
    local note, trimmed, reason = Share.save(text)
    if not note then
        UIManager:show(InfoMessage:new{ text = _(reason or "There is nothing to send."), timeout = 3 })
        return
    end
    local extra = trimmed and ("\n" .. _("It was too long: only the last part was kept.")) or ""
    if not require("kindleos.sync").is_configured() then
        UIManager:show(InfoMessage:new{ text = _("Copied and saved as a note on the Kindle.") .. "\n" ..
            _("Connect to your website (KindleOS > Connection) to send it.") .. extra })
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
    if self.s.exited or not self:inGrid(ges.pos) then return end
    self:copyView()
    return true
end

function Terminal:showMenu()
    local dialog
    local function item(text, cb)
        return { { text = text, callback = function() UIManager:close(dialog); cb() end } }
    end
    dialog = ButtonDialog:new{
        title = self.s.title or _("Terminal"),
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
            { { text = _("New tab"), callback = function() UIManager:close(dialog); self:newTab() end },
              { text = _("End this tab"), callback = function() UIManager:close(dialog); self:endTab() end } },
            item(_("Redraw the screen"), function() UIManager:setDirty("all", "full") end),
            item(_("Hide the terminal (everything keeps running)"), function() self:onClose() end),
        },
    }
    UIManager:show(dialog)
end

function Terminal:paste()
    local text = Device.input and Device.input.getClipboardText and Device.input.getClipboardText()
    if text and text ~= "" then
        if self.s.emu.bracketed_paste then text = "\27[200~" .. text .. "\27[201~" end
        self:send(text)
    else
        UIManager:show(InfoMessage:new{ text = _("There is nothing to paste. Copy text in a book first."), timeout = 3 })
    end
end

--- Leave the terminal screen. The shells are NOT stopped: open the terminal again and everything is as you left it.
function Terminal:onClose()
    if self.closed then return true end
    self.closed = true
    if Manager.screen == self then Manager.screen = nil end
    if self.vk then UIManager:close(self.vk) end
    UIManager:close(self)
    UIManager:setDirty("all", "full")
    Manager.wake(0.6) -- hidden tabs are looked at slowly
    return true
end

return Terminal
