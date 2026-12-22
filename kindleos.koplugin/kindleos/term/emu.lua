-- A terminal emulator core (VT100 / xterm subset) in plain Lua: no screen, no KOReader, so it can be tested alone.
-- Feed it the bytes a program writes; it keeps a grid of characters. It understands what shells, vi, nano, less, top,
-- htop, ncurses programs, ls colours and prompts send: cursor movement, clearing, scrolling regions, the alternate
-- screen, bold / underline / reverse, tabs, UTF-8, and line-drawing characters. Colours are read and dropped (e-ink).
local Emu = {}
Emu.__index = Emu

local ATTR_BOLD, ATTR_UNDER, ATTR_INV, ATTR_DIM = 1, 2, 4, 8
Emu.BOLD, Emu.UNDERLINE, Emu.INVERSE, Emu.DIM = ATTR_BOLD, ATTR_UNDER, ATTR_INV, ATTR_DIM

local SCROLLBACK_MAX = 500

-- DEC "special graphics" set (ESC ( 0): what ncurses uses for boxes and lines
local DEC_GRAPHICS = {
    ["`"] = "◆", a = "▒", f = "°", g = "±", j = "┘", k = "┐", l = "┌", m = "└", n = "┼", o = "⎺", p = "⎻",
    q = "─", r = "⎼", s = "⎽", t = "├", u = "┤", v = "┴", w = "┬", x = "│", y = "≤", z = "≥", ["{"] = "π",
    ["|"] = "≠", ["}"] = "£", ["~"] = "·",
}

local function new_row(cols)
    local ch, at = {}, {}
    for x = 1, cols do ch[x] = " "; at[x] = 0 end
    return { ch = ch, at = at }
end

--- Make an emulator with `cols` x `rows` cells.
function Emu.new(cols, rows)
    local self = setmetatable({}, Emu)
    self.cols, self.rows = math.max(2, cols), math.max(1, rows)
    self.main = self:blank_screen()
    self.alt = nil
    self.screen = self.main             -- list of rows, 1-based; each row = { ch = {...}, at = {...} }
    self.in_alt = false
    self.sb = {}                        -- scrollback: rows that scrolled off the top of the main screen
    self.cx, self.cy = 1, 1             -- cursor, 1-based
    self.wrap_next = false              -- the cursor is past the last column: the next character wraps
    self.top, self.bot = 1, self.rows   -- scroll region
    self.attr = 0
    self.saved = { cx = 1, cy = 1, attr = 0, g0 = "B", g1 = "B", gl = 0, origin = false }
    self.g = { "B", "B" }               -- character sets for G0 / G1 ("B" = normal, "0" = line drawing)
    self.gl = 0
    self.autowrap = true
    self.origin = false
    self.insert = false
    self.cursor_visible = true
    self.app_cursor = false             -- ESC [ ? 1 h: arrow keys send ESC O A instead of ESC [ A
    self.app_keypad = false
    self.bracketed_paste = false
    self.tabs = {}
    for x = 9, self.cols, 8 do self.tabs[x] = true end
    self.reply = {}                     -- bytes to send back to the program (answers to ESC [ 6 n and so on)
    self.title = nil
    self.dirty = {}                     -- rows that changed since the screen was last drawn
    self.all_dirty = true
    self.bell = false
    self.state = "ground"
    self.params, self.cur, self.inter = {}, nil, ""
    self.utf_need = 0
    self.last_char = nil
    return self
end

function Emu:blank_screen()
    local s = {}
    for y = 1, self.rows do s[y] = new_row(self.cols) end
    return s
end

local function mark(self, y) self.dirty[y] = true end

--- The text of row y (1-based) as one string, trailing spaces removed. For tests and for copying.
function Emu:row_text(y, from_screen)
    local row = (from_screen or self.screen)[y]
    if not row then return "" end
    return (table.concat(row.ch):gsub("%s+$", ""))
end

local function line_of(row) return (table.concat(row.ch):gsub("%s+$", "")) end

--- The screen as text for copying: the last `history` lines that scrolled off (none on the alternate screen)
--- followed by the screen, trailing blank lines removed.
function Emu:dump(history)
    local lines = {}
    if not self.in_alt then
        for i = math.max(1, #self.sb - (history or 0) + 1), #self.sb do lines[#lines + 1] = line_of(self.sb[i]) end
    end
    for y = 1, self.rows do lines[#lines + 1] = line_of(self.screen[y]) end
    while #lines > 0 and lines[#lines] == "" do lines[#lines] = nil end
    return table.concat(lines, "\n")
end

--- All rows as one string (for tests).
function Emu:text()
    local t = {}
    for y = 1, self.rows do t[y] = self:row_text(y) end
    return table.concat(t, "\n")
end

--------------------------------------------------------------------------------------------------------- scrolling

local function scroll_up(self, n, top, bot, to_scrollback)
    n = math.min(n, bot - top + 1)
    for _ = 1, n do
        local gone = table.remove(self.screen, top)
        if to_scrollback and not self.in_alt and top == 1 then
            self.sb[#self.sb + 1] = gone
            if #self.sb > SCROLLBACK_MAX then table.remove(self.sb, 1) end
        end
        table.insert(self.screen, bot, new_row(self.cols))
    end
    for y = top, bot do mark(self, y) end
end

local function scroll_down(self, n, top, bot)
    n = math.min(n, bot - top + 1)
    for _ = 1, n do
        table.remove(self.screen, bot)
        table.insert(self.screen, top, new_row(self.cols))
    end
    for y = top, bot do mark(self, y) end
end

local function linefeed(self)
    if self.cy == self.bot then
        scroll_up(self, 1, self.top, self.bot, self.top == 1)
    elseif self.cy < self.rows then
        self.cy = self.cy + 1
    end
end

local function reverse_index(self)
    if self.cy == self.top then scroll_down(self, 1, self.top, self.bot)
    elseif self.cy > 1 then self.cy = self.cy - 1 end
end

--------------------------------------------------------------------------------------------------------- printing

local function put(self, c)
    if self.wrap_next then
        if self.autowrap then
            self.cx = 1
            linefeed(self)
        end
        self.wrap_next = false
    end
    local row = self.screen[self.cy]
    if self.insert then
        table.insert(row.ch, self.cx, c); table.remove(row.ch)
        table.insert(row.at, self.cx, self.attr); table.remove(row.at)
    else
        row.ch[self.cx] = c
        row.at[self.cx] = self.attr
    end
    mark(self, self.cy)
    if self.cx >= self.cols then
        self.wrap_next = true
    else
        self.cx = self.cx + 1
    end
    self.last_char = c
end

local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end

local function goto_xy(self, x, y)
    self.wrap_next = false
    self.cx = clamp(x, 1, self.cols)
    if self.origin then
        self.cy = clamp(y + self.top - 1, self.top, self.bot)
    else
        self.cy = clamp(y, 1, self.rows)
    end
end

local function erase_cells(self, y, x1, x2)
    local row = self.screen[y]
    for x = x1, x2 do row.ch[x] = " "; row.at[x] = 0 end
    mark(self, y)
end

--------------------------------------------------------------------------------------------------------- CSI

local function p(self, i, default)
    local v = self.params[i]
    if v == nil or v == 0 then return default end
    return v
end

local function set_mode(self, mode, on, private)
    if private then
        if mode == 1 then self.app_cursor = on
        elseif mode == 6 then self.origin = on; goto_xy(self, 1, 1)
        elseif mode == 7 then self.autowrap = on
        elseif mode == 25 then self.cursor_visible = on
        elseif mode == 2004 then self.bracketed_paste = on
        elseif mode == 47 or mode == 1047 or mode == 1049 then
            if on and not self.in_alt then
                if mode == 1049 then self.saved_main = { cx = self.cx, cy = self.cy, attr = self.attr } end
                self.alt = self:blank_screen()
                self.screen = self.alt
                self.in_alt = true
                if mode == 1049 then self.cx, self.cy, self.wrap_next = 1, 1, false end
                self.top, self.bot = 1, self.rows
            elseif (not on) and self.in_alt then
                self.screen = self.main
                self.in_alt = false
                self.alt = nil
                if mode == 1049 and self.saved_main then
                    self.cx, self.cy, self.attr = self.saved_main.cx, self.saved_main.cy, self.saved_main.attr
                    self.wrap_next = false
                end
                self.top, self.bot = 1, self.rows
            end
            self.all_dirty = true
        end
        -- other private modes (mouse, focus events, ...) are accepted and ignored
    else
        if mode == 4 then self.insert = on end
    end
end

local function sgr(self)
    local ps = self.params
    if #ps == 0 then ps = { 0 } end
    local i = 1
    while i <= #ps do
        local v = ps[i] or 0
        if v == 0 then self.attr = 0
        elseif v == 1 then self.attr = bit.bor(self.attr, ATTR_BOLD)
        elseif v == 2 then self.attr = bit.bor(self.attr, ATTR_DIM)
        elseif v == 4 then self.attr = bit.bor(self.attr, ATTR_UNDER)
        elseif v == 7 then self.attr = bit.bor(self.attr, ATTR_INV)
        elseif v == 22 then self.attr = bit.band(self.attr, bit.bnot(bit.bor(ATTR_BOLD, ATTR_DIM)))
        elseif v == 24 then self.attr = bit.band(self.attr, bit.bnot(ATTR_UNDER))
        elseif v == 27 then self.attr = bit.band(self.attr, bit.bnot(ATTR_INV))
        elseif v == 38 or v == 48 then
            -- extended colour: 38;5;N or 38;2;R;G;B  -> skip its arguments (colours are not shown)
            if ps[i + 1] == 5 then i = i + 2 elseif ps[i + 1] == 2 then i = i + 4 end
        end
        -- 3x, 4x, 9x, 10x colours and the rest are ignored
        i = i + 1
    end
end

local function csi(self, final)
    local c = final
    local priv = self.inter == "?"
    if c == "A" then self.wrap_next = false; self.cy = math.max(self.cy - p(self, 1, 1), self.cy >= self.top and self.top or 1)
    elseif c == "B" or c == "e" then self.wrap_next = false; self.cy = math.min(self.cy + p(self, 1, 1), self.cy <= self.bot and self.bot or self.rows)
    elseif c == "C" or c == "a" then self.wrap_next = false; self.cx = clamp(self.cx + p(self, 1, 1), 1, self.cols)
    elseif c == "D" then self.wrap_next = false; self.cx = clamp(self.cx - p(self, 1, 1), 1, self.cols)
    elseif c == "E" then self.cx = 1; self.wrap_next = false; self.cy = math.min(self.cy + p(self, 1, 1), self.cy <= self.bot and self.bot or self.rows)
    elseif c == "F" then self.cx = 1; self.wrap_next = false; self.cy = math.max(self.cy - p(self, 1, 1), self.cy >= self.top and self.top or 1)
    elseif c == "G" or c == "`" then self.wrap_next = false; self.cx = clamp(p(self, 1, 1), 1, self.cols)
    elseif c == "H" or c == "f" then goto_xy(self, p(self, 2, 1), p(self, 1, 1))
    elseif c == "d" then goto_xy(self, self.cx, p(self, 1, 1))
    elseif c == "I" then for _ = 1, math.min(p(self, 1, 1), self.cols) do self:tab() end
    elseif c == "Z" then
        for _ = 1, math.min(p(self, 1, 1), self.cols) do
            repeat self.cx = self.cx - 1 until self.cx <= 1 or self.tabs[self.cx]
            self.cx = math.max(1, self.cx)
        end
    elseif c == "J" then
        local m = p(self, 1, 0); if self.params[1] == 0 then m = 0 end
        if m == 0 then
            erase_cells(self, self.cy, self.cx, self.cols)
            for y = self.cy + 1, self.rows do erase_cells(self, y, 1, self.cols) end
        elseif m == 1 then
            for y = 1, self.cy - 1 do erase_cells(self, y, 1, self.cols) end
            erase_cells(self, self.cy, 1, self.cx)
        elseif m == 2 then
            for y = 1, self.rows do erase_cells(self, y, 1, self.cols) end
        elseif m == 3 then
            self.sb = {}
        end
    elseif c == "K" then
        local m = self.params[1] or 0
        if m == 0 then erase_cells(self, self.cy, self.cx, self.cols)
        elseif m == 1 then erase_cells(self, self.cy, 1, self.cx)
        elseif m == 2 then erase_cells(self, self.cy, 1, self.cols) end
    elseif c == "L" then
        if self.cy >= self.top and self.cy <= self.bot then
            scroll_down(self, p(self, 1, 1), self.cy, self.bot); self.cx = 1; self.wrap_next = false
        end
    elseif c == "M" then
        if self.cy >= self.top and self.cy <= self.bot then
            scroll_up(self, p(self, 1, 1), self.cy, self.bot, false); self.cx = 1; self.wrap_next = false
        end
    elseif c == "@" then
        local n = math.min(p(self, 1, 1), self.cols - self.cx + 1)
        local row = self.screen[self.cy]
        for _ = 1, n do
            table.insert(row.ch, self.cx, " "); table.remove(row.ch)
            table.insert(row.at, self.cx, 0); table.remove(row.at)
        end
        mark(self, self.cy)
    elseif c == "P" then
        local n = math.min(p(self, 1, 1), self.cols - self.cx + 1)
        local row = self.screen[self.cy]
        for _ = 1, n do
            table.remove(row.ch, self.cx); row.ch[self.cols] = " "
            table.remove(row.at, self.cx); row.at[self.cols] = 0
        end
        mark(self, self.cy)
    elseif c == "X" then
        erase_cells(self, self.cy, self.cx, math.min(self.cols, self.cx + p(self, 1, 1) - 1))
    elseif c == "S" then scroll_up(self, p(self, 1, 1), self.top, self.bot, self.top == 1)
    elseif c == "T" then scroll_down(self, p(self, 1, 1), self.top, self.bot)
    elseif c == "b" then
        if self.last_char then for _ = 1, math.min(p(self, 1, 1), self.cols * self.rows) do put(self, self.last_char) end end
    elseif c == "m" then sgr(self)
    elseif c == "r" then
        local t, b = p(self, 1, 1), p(self, 2, self.rows)
        t, b = clamp(t, 1, self.rows), clamp(b, 1, self.rows)
        if t < b then self.top, self.bot = t, b; goto_xy(self, 1, 1) end
    elseif c == "h" or c == "l" then
        for _, m in ipairs(self.params) do set_mode(self, m, c == "h", priv) end
    elseif c == "s" and not priv then self.saved_cx, self.saved_cy = self.cx, self.cy
    elseif c == "u" and not priv then
        if self.saved_cx then self.cx, self.cy, self.wrap_next = self.saved_cx, self.saved_cy, false end
    elseif c == "n" then
        local m = self.params[1]
        if m == 5 then self.reply[#self.reply + 1] = "\27[0n"
        elseif m == 6 then
            local y = self.cy - (self.origin and self.top - 1 or 0)
            self.reply[#self.reply + 1] = string.format("\27[%d;%dR", y, self.cx)
        end
    elseif c == "c" then
        if self.inter == ">" then self.reply[#self.reply + 1] = "\27[>0;115;0c"
        elseif self.inter == "" then self.reply[#self.reply + 1] = "\27[?1;2c" end
    elseif c == "t" or c == "q" then -- window ops / cursor style: ignored
    end
end

--------------------------------------------------------------------------------------------------------- other controls

function Emu:tab()
    self.wrap_next = false
    local x = self.cx + 1
    while x < self.cols and not self.tabs[x] do x = x + 1 end
    self.cx = math.min(x, self.cols)
end

function Emu:full_reset()
    local cols, rows = self.cols, self.rows
    local fresh = Emu.new(cols, rows)
    for k, v in pairs(fresh) do self[k] = v end
    self.all_dirty = true
end

local function esc_final(self, c)
    local inter = self.inter
    if inter == "(" or inter == ")" then
        self.g[inter == "(" and 1 or 2] = (c == "0") and "0" or "B"
    elseif inter == "#" then
        if c == "8" then -- DECALN: fill the screen with E (used by test programs)
            for y = 1, self.rows do for x = 1, self.cols do self.screen[y].ch[x] = "E" end; mark(self, y) end
        end
    elseif inter == "" then
        if c == "7" then
            self.saved = { cx = self.cx, cy = self.cy, attr = self.attr, g = { self.g[1], self.g[2] }, gl = self.gl, origin = self.origin }
        elseif c == "8" then
            local s = self.saved
            self.cx, self.cy, self.attr, self.origin = s.cx, s.cy, s.attr, s.origin
            if s.g then self.g = { s.g[1], s.g[2] }; self.gl = s.gl end
            self.wrap_next = false
        elseif c == "D" then linefeed(self)
        elseif c == "E" then self.cx = 1; self.wrap_next = false; linefeed(self)
        elseif c == "M" then reverse_index(self)
        elseif c == "H" then self.tabs[self.cx] = true
        elseif c == "c" then self:full_reset()
        elseif c == "=" then self.app_keypad = true
        elseif c == ">" then self.app_keypad = false
        end
    end
end

local function control(self, b)
    if b == 7 then self.bell = true
    elseif b == 8 then self.wrap_next = false; if self.cx > 1 then self.cx = self.cx - 1 end
    elseif b == 9 then self:tab()
    elseif b == 10 or b == 11 or b == 12 then linefeed(self)
    elseif b == 13 then self.cx = 1; self.wrap_next = false
    elseif b == 14 then self.gl = 1
    elseif b == 15 then self.gl = 0
    end
end

local function printable(self, c)
    if self.g[self.gl + 1] == "0" then c = DEC_GRAPHICS[c] or c end
    put(self, c)
end

--------------------------------------------------------------------------------------------------------- the parser

--- Process bytes from the program.
function Emu:feed(data)
    local byte, char = string.byte, string.char
    local state = self.state
    for i = 1, #data do
        local b = byte(data, i)
        if self.utf_need > 0 then
            if b >= 0x80 and b < 0xC0 then
                self.utf_str = self.utf_str .. char(b)
                self.utf_need = self.utf_need - 1
                if self.utf_need == 0 then
                    printable(self, self.utf_str)
                    self.utf_str = nil
                end
                goto continue
            else
                self.utf_need = 0 -- broken sequence: forget it and handle this byte normally
                self.utf_str = nil
            end
        end
        if b == 0x18 or b == 0x1A then state = "ground"            -- CAN / SUB cancel a sequence
        elseif b == 0x1B and state ~= "string" and state ~= "osc" and state ~= "string_esc" then state = "esc"; self.inter = ""
        elseif state == "ground" then
            if b >= 0x20 and b < 0x7F then printable(self, char(b))
            elseif b < 0x20 then control(self, b)
            elseif b >= 0xC2 and b < 0xF5 then
                self.utf_need = b >= 0xF0 and 3 or (b >= 0xE0 and 2 or 1)
                self.utf_str = char(b)
            end
        elseif state == "esc" then
            if b == 0x5B then state = "csi"; self.params = {}; self.cur = nil; self.inter = ""
            elseif b == 0x5D then state = "osc"; self.osc = {}
            elseif b == 0x50 or b == 0x58 or b == 0x5E or b == 0x5F then state = "string" -- DCS, SOS, PM, APC
            elseif b >= 0x20 and b <= 0x2F then self.inter = char(b)
            elseif b >= 0x30 and b <= 0x7E then
                esc_final(self, char(b)); state = "ground"
            else state = "ground" end
        elseif state == "csi" then
            if b >= 0x30 and b <= 0x39 then self.cur = (self.cur or 0) * 10 + (b - 0x30)
            elseif b == 0x3B or b == 0x3A then self.params[#self.params + 1] = self.cur or 0; self.cur = nil
            elseif b >= 0x3C and b <= 0x3F then self.inter = char(b)
            elseif b >= 0x20 and b <= 0x2F then self.inter = self.inter .. char(b)
            elseif b >= 0x40 and b <= 0x7E then
                if self.cur ~= nil or #self.params > 0 then self.params[#self.params + 1] = self.cur or 0 end
                self.cur = nil
                csi(self, char(b))
                state = "ground"
            elseif b < 0x20 then control(self, b) end -- control characters inside a sequence still act
        elseif state == "osc" then
            if b == 0x07 then self:osc_done(); state = "ground"
            elseif b == 0x1B then state = "osc_esc"
            else local o = self.osc; if #o < 256 then o[#o + 1] = char(b) end end
        elseif state == "osc_esc" then
            self:osc_done(); state = (b == 0x5C) and "ground" or "esc"
            if state == "esc" then self.inter = "" end
        elseif state == "string" then
            if b == 0x07 then state = "ground" elseif b == 0x1B then state = "string_esc" end
        elseif state == "string_esc" then
            state = (b == 0x5C) and "ground" or "string"
        end
        ::continue::
    end
    self.state = state
end

function Emu:osc_done()
    local s = table.concat(self.osc or {})
    local code, text = s:match("^(%d+);(.*)$")
    if code == "0" or code == "2" then self.title = text end
    self.osc = nil
end

--- Take (and clear) the bytes the emulator wants to send back to the program.
function Emu:take_reply()
    if #self.reply == 0 then return nil end
    local s = table.concat(self.reply)
    self.reply = {}
    return s
end

--------------------------------------------------------------------------------------------------------- resizing

--- Change the size, keeping what is on the screen (the cursor row is kept visible by dropping rows from the top).
function Emu:resize(cols, rows)
    cols, rows = math.max(2, cols), math.max(1, rows)
    if cols == self.cols and rows == self.rows then return end
    local function widen(row)
        for x = #row.ch + 1, cols do row.ch[x] = " "; row.at[x] = 0 end
    end
    for _, row in ipairs(self.sb) do widen(row) end -- the lines you can scroll back to need the new width too
    local function fit(screen, cy, keep_sb)
        for _, row in ipairs(screen) do
            widen(row)
            for x = #row.ch, cols + 1, -1 do row.ch[x] = nil; row.at[x] = nil end
        end
        while #screen > rows do
            if cy > 1 and keep_sb then
                self.sb[#self.sb + 1] = table.remove(screen, 1); cy = cy - 1
            elseif cy > 1 then table.remove(screen, 1); cy = cy - 1
            else table.remove(screen) end
        end
        while #screen < rows do screen[#screen + 1] = new_row(cols) end
        return cy
    end
    local main_cy = self.in_alt and (self.saved_main and self.saved_main.cy or 1) or self.cy
    main_cy = fit(self.main, main_cy, true)
    if self.in_alt then
        self.cy = fit(self.alt, self.cy, false)
        if self.saved_main then self.saved_main.cy = main_cy end
    else
        self.cy = main_cy
    end
    self.cols, self.rows = cols, rows
    self.cx = clamp(self.cx, 1, cols)
    self.top, self.bot = 1, rows
    self.wrap_next = false
    self.tabs = {}
    for x = 9, cols, 8 do self.tabs[x] = true end
    self.all_dirty = true
end

--------------------------------------------------------------------------------------------------------- keys

local KEYS = {
    up = { "A" }, down = { "B" }, right = { "C" }, left = { "D" }, home = { "H" }, ["end"] = { "F" },
}
local TILDE = { insert = 2, delete = 3, pgup = 5, pgdn = 6 }

--- The bytes to send to the program for a named key ("up", "pgup", "enter", "tab", "esc", "backspace", ...).
function Emu:key(name)
    local k = KEYS[name]
    if k then
        return (self.app_cursor and "\27O" or "\27[") .. k[1]
    end
    if TILDE[name] then return string.format("\27[%d~", TILDE[name]) end
    if name == "enter" then return "\r" end
    if name == "tab" then return "\t" end
    if name == "btab" then return "\27[Z" end
    if name == "esc" then return "\27" end
    if name == "backspace" then return "\127" end
    return nil
end

--- The bytes for a typed character, with Ctrl and / or Alt held.
function Emu:typed(text, ctrl, alt)
    if ctrl and #text == 1 then
        local c = text:byte()
        if c >= 0x40 and c <= 0x7E then text = string.char(bit.band(c, 0x1F))
        elseif c >= 0x61 and c <= 0x7A then text = string.char(c - 0x60)
        elseif c == 0x20 or c == 0x32 then text = "\0"
        elseif c == 0x3F then text = "\127" end
    end
    if alt then text = "\27" .. text end
    return text
end

return Emu
