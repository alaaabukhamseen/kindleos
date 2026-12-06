-- Tests for the terminal emulator core (kindleos/term/emu.lua). Run with KOReader's LuaJIT (see run_tests.sh).
package.path = "kindleos.koplugin/?.lua;" .. package.path
local Emu = require("kindleos.term.emu")
local fails, total = 0, 0
local function check(name, got, want)
    total = total + 1
    if got ~= want then fails = fails + 1; print(string.format("FAIL %s\n   got:  %q\n   want: %q", name, tostring(got), tostring(want))) end
end
local function new(c, r) return Emu.new(c or 20, r or 5) end
local function row(e, y) return e:row_text(y) end

do local e = new()
    e:feed("hello")
    check("plain text", row(e, 1), "hello"); check("cursor after text", e.cx, 6)
    e:feed("\r\nworld")
    check("CR LF", row(e, 2), "world")
    e:feed("\bX"); check("backspace overwrites", row(e, 2), "worlX")
end
do local e = new(5, 3)
    e:feed("abcdefgh")
    check("wraps at the right edge", row(e, 1) .. "|" .. row(e, 2), "abcde|fgh")
    e = new(5, 3); e:feed("abcde")
    check("last column does not wrap yet", e.cy, 1)
    e:feed("f"); check("wraps on the next character", row(e, 2), "f")
end
do local e = new(10, 3)
    e:feed("1\r\n2\r\n3\r\n4")
    check("scrolls at the bottom", row(e, 1) .. row(e, 2) .. row(e, 3), "234")
    check("scrolled line goes to scrollback", e.sb[1] and table.concat(e.sb[1].ch):gsub("%s", ""), "1")
end
do local e = new()
    e:feed("abc\27[2D"); check("cursor left", e.cx, 2)
    e:feed("\27[3C"); check("cursor right", e.cx, 5)
    e:feed("\27[3;7H"); check("cursor position", e.cx * 100 + e.cy, 703)
    e:feed("\27[H"); check("home", e.cx * 100 + e.cy, 101)
    e:feed("\27[99;99H"); check("position clamps", e.cx * 100 + e.cy, 2005)
    e:feed("\27[2A"); check("up", e.cy, 3)
    e:feed("\27[1B"); check("down", e.cy, 4)
    e:feed("\27[10G"); check("column", e.cx, 10)
    e:feed("\27[2d"); check("row", e.cy, 2)
end
do local e = new(10, 3)
    e:feed("aaaaaaaaaa\r\nbbbbbbbbbb\r\ncccccccccc")
    e:feed("\27[2;5H\27[K"); check("erase to end of line", row(e, 2), "bbbb")
    e:feed("\27[1;3H\27[1K"); check("erase to start of line", row(e, 1), "   aaaaaaa")
    e:feed("\27[2J"); check("clear screen", e:text(), "\n\n")
    e:feed("\27[Hxy\27[3Pq"); check("delete chars", row(e, 1), "xyq")
end
do local e = new(10, 3)
    e:feed("abcdef\27[1;3H\27[2@"); check("insert blanks", row(e, 1), "ab  cdef")
    e:feed("\27[1;1H\27[2P"); check("delete chars", row(e, 1), "  cdef")
    e:feed("\27[1;1H\27[3X"); check("erase chars", row(e, 1), "   def")
end
do local e = new(10, 4)
    e:feed("1\r\n2\r\n3\r\n4\27[2;3r")
    check("scroll region sets cursor home", e.cx * 100 + e.cy, 101)
    e:feed("\27[3;1H\n"); check("scroll inside region only", row(e, 1) .. row(e, 2) .. row(e, 3) .. row(e, 4), "13" .. "" .. "4")
    e:feed("\27[r")
end
do local e = new(10, 3)
    e:feed("a\r\nb\r\nc\27[1;1H\27[L"); check("insert line", row(e, 1) .. row(e, 2) .. row(e, 3), "ab")
    e:feed("\27[M"); check("delete line", row(e, 1) .. row(e, 2) .. row(e, 3), "ab")
    e:feed("\27[1;1H\27M"); check("reverse index scrolls down at top", row(e, 1) .. row(e, 2), "a" .. "")
    check("reverse index shifts text", row(e, 2), "a")
end
do local e = new(10, 3)
    e:feed("\27[1mB\27[0mn\27[7mR\27[4mU\27[0m")
    check("bold", e.screen[1].at[1], Emu.BOLD)
    check("normal", e.screen[1].at[2], 0)
    check("inverse", e.screen[1].at[3], Emu.INVERSE)
    check("inverse + underline", e.screen[1].at[4], Emu.INVERSE + Emu.UNDERLINE)
    e:feed("\27[31;1;44mC\27[0m"); check("colours are dropped, bold kept", e.screen[1].at[5], Emu.BOLD)
    e:feed("\27[38;5;196mD\27[38;2;1;2;3mE\27[0m"); check("extended colours skipped", e.screen[1].at[6] + e.screen[1].at[7], 0)
    check("text still printed", row(e, 1), "BnRUCDE")
end
do local e = new(10, 3)
    e:feed("main\27[?1049h")
    check("alt screen starts empty", e:text(), "\n\n"); check("alt flag", e.in_alt, true)
    e:feed("vi stuff")
    e:feed("\27[?1049l")
    check("main screen comes back", row(e, 1), "main"); check("cursor restored", e.cx, 5)
end
do local e = new(10, 3)
    e:feed("\27[?25l"); check("cursor hidden", e.cursor_visible, false)
    e:feed("\27[?25h"); check("cursor shown", e.cursor_visible, true)
    e:feed("\27[?1h"); check("application cursor keys", e:key("up"), "\27OA")
    e:feed("\27[?1l"); check("normal cursor keys", e:key("up"), "\27[A")
end
do local e = new(10, 3)
    e:feed("é€😀x")
    check("UTF-8 characters", row(e, 1), "é€😀x")
    e = new(10, 3); e:feed("\195"); e:feed("\169!")
    check("UTF-8 split between two feeds", row(e, 1), "é!")
    e = new(10, 3); e:feed("\195A"); check("broken UTF-8 does not eat the next byte", row(e, 1), "A")
end
do local e = new(10, 3)
    e:feed("\27(0lqqk\27(B lqk")
    check("line drawing", row(e, 1), "┌──┐ lqk")
end
do local e = new(20, 3)
    e:feed("a\tb"); check("tab to column 9", e.cx, 10)
    e:feed("\27[Zx"); check("back tab", e.cx, 10)
end
do local e = new(10, 3)
    e:feed("\27]0;my title\7ok"); check("OSC title (BEL)", e.title, "my title"); check("text after OSC", row(e, 1), "ok")
    e:feed("\27]2;t2\27\\!"); check("OSC title (ST)", e.title, "t2"); check("text after ST", row(e, 1), "ok!")
    e:feed("\27Pdcs junk\27\\z"); check("DCS ignored", row(e, 1), "ok!z")
    e:feed("\27[?2004h\27[?1000h\27[?1006h"); check("unknown modes are harmless", row(e, 1), "ok!z")
end
do local e = new(10, 5)
    e:feed("\27[3;4H\27[6n"); check("cursor position report", e:take_reply(), "\27[3;4R")
    check("reply is taken once", e:take_reply(), nil)
    e:feed("\27[c"); check("device attributes", e:take_reply(), "\27[?1;2c")
    e:feed("\27[5n"); check("status report", e:take_reply(), "\27[0n")
end
do local e = new(10, 3)
    e:feed("ab\0\1\2cd"); check("control characters are ignored", row(e, 1), "abcd")
    e:feed("\27[?7l\27[1;10Hxy"); check("no wrap when autowrap is off", row(e, 1), "abcd     y")
    e:feed("\27c"); check("full reset clears", e:text(), "\n\n"); check("reset restores wrap", e.autowrap, true)
end
do local e = new(10, 3)
    e:feed("ab\27[4h"); e:feed("\27[1;1HX"); check("insert mode shifts", row(e, 1), "Xab")
end
do local e = new(10, 4)
    e:feed("1\r\n2\r\n3\r\n4")
    e:resize(10, 2); check("shrinking keeps the bottom", row(e, 1) .. row(e, 2), "34")
    check("cursor stays on its text", e.cy, 2)
    e:resize(12, 4); check("growing adds blank rows", #e.screen, 4); check("columns grow", #e.screen[1].ch, 12)
    e:resize(5, 4); check("narrower cuts columns", #e.screen[1].ch, 5)
end
do local e = new(10, 3)
    check("enter", e:key("enter"), "\r"); check("backspace", e:key("backspace"), "\127"); check("pgup", e:key("pgup"), "\27[5~")
    check("ctrl-c", e:typed("c", true), "\3"); check("ctrl-C upper", e:typed("C", true), "\3"); check("ctrl-[", e:typed("[", true), "\27")
    check("alt-x", e:typed("x", false, true), "\27x"); check("plain", e:typed("é"), "é")
end
do local e = new(10, 3)
    e:feed("one\r\ntwo\r\nthree\r\nfour")
    check("dump has the history and the screen", e:dump(10), "one\ntwo\nthree\nfour")
    check("dump can limit the history", e:dump(0), "two\nthree\nfour")
    e:feed("\27[?1049h\27[1;1Hvi text")
    check("dump of the alternate screen is just the screen", e:dump(10), "vi text")
end
-- a long burst of output must be fast (the Kindle has a slow CPU)
do local e = new(80, 50)
    local line = ("x"):rep(79) .. "\r\n"
    local t0 = os.clock(); for _ = 1, 400 do e:feed(line) end
    check("32 KB of output is processed in well under a second", os.clock() - t0 < 1.0, true)
end
print(string.format("%d checks, %d failures", total, fails))
os.exit(fails == 0 and 0 or 1)
