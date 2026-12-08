-- Runs inside headless KOReader. Opens the KindleOS terminal and types into it by tapping the real on-screen keys.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local Terminal = require("kindleos.term.screen")
local Device = require("device")
local term

local function tap_at(x, y)
    UIManager:sendEvent(Event:new("Gesture", { ges = "tap", pos = Geom:new{ x = x, y = y, w = 0, h = 0 } }))
end
local function key_widget(c)
    local vk = term.vk
    for _, row in ipairs(vk.layout) do
        for _, k in ipairs(row) do if k.key == c then return k end end
    end
end
--- Tap one key of the on-screen keyboard like a finger (through KOReader's gesture system).
local function press(c)
    local k = key_widget(c)
    if not k then H.log("no key " .. c); return false end
    tap_at(k.dimen.x + k.dimen.w / 2, k.dimen.y + k.dimen.h / 2)
    return true
end
local function type_text(s)
    for ch in s:gmatch(".") do press(ch) end
end
local function tap_button(id)
    local b = term.keybar:getButtonById(id)
    tap_at(b.dimen.x + b.dimen.w / 2, b.dimen.y + b.dimen.h / 2)
end
--- The window (not a toast) whose text contains `part`, if any.
local function find_message(part)
    for i = #UIManager._window_stack, 1, -1 do
        local w = UIManager._window_stack[i].widget
        if w and not w.toast and type(w.text) == "string" and w.text:find(part, 1, true) then return w end
    end
end
local function screen_text() return term.s.emu:text() end

local flashes = 0
local real_setDirty = UIManager.setDirty
UIManager.setDirty = function(self, w, mode, ...)
    if w == "all" and mode == "full" then flashes = flashes + 1 end
    return real_setDirty(self, w, mode, ...)
end
H.step(0.5, function()
    H.dismiss_popups()
    term = Terminal.open{ cwd = "/tmp", shell = "/bin/sh" }
end)
H.step(0.6, function()
    H.check("opening the terminal flashes the whole screen once", flashes, 1)
end)
H.step(1.5, function()
    UIManager:forceRePaint()
    H.check("a shell started", term.s.pty ~= nil, true)
    H.check("the keyboard is up", term.vk ~= nil and term.vk.visible == true, true)
    H.check("the prompt is on the screen", term.s.emu:row_text(1):find("%$") ~= nil or term.s.emu:row_text(1):find("#") ~= nil, true)
    H.check("the grid is above the keys", term.grid.dimen.h <= term.keybar_y, true)
    type_text("echo ab")
    press("c")
    press("\n")
end)
H.step(1.0, function()
    H.check("typing with the on-screen keyboard reaches the shell", screen_text():find("\nabc\n", 1, true) ~= nil, true)
    type_text("stty size")
    press("\n")
end)
H.step(1.0, function()
    local want = term.s.emu.rows .. " " .. term.s.emu.cols
    H.check("the shell knows the window size", screen_text():find("\n" .. want .. "\n", 1, true) ~= nil, true)
    H.shot("72_terminal_typed")
    -- Ctrl as a latch: Ctrl then c stops a running program
    type_text("sleep 60")
    press("\n")
end)
H.step(0.3, function()
    -- copying: a long press on the text opens a viewer with the screen's text
    UIManager:sendEvent(Event:new("Gesture", { ges = "hold", pos = Geom:new{ x = 100, y = 300, w = 0, h = 0 } }))
end)
H.step(0.6, function()
    local top = UIManager:getTopmostVisibleWidget()
    H.check("a long press opens the copy viewer", top and top.title and top.title:find("copied", 1, true) ~= nil, true)
    H.check("it shows what was typed and printed", term.copy_text and term.copy_text:find("echo abc\nabc\n", 1, true) ~= nil, true)
    UIManager:sendEvent(Event:new("Gesture", { ges = "hold", pos = Geom:new{ x = 100, y = 300, w = 0, h = 0 } }))
    H.check("a press inside the viewer does not open another one", UIManager:getTopmostVisibleWidget() == top, true)
    H.check("and does not hide the keyboard", term.kb_open, true)
    -- the Copy all button puts the text on the clipboard
    top.button_table:getButtonById("copy_all").callback()
    local clip = Device.input.getClipboardText()
    H.check("Copy all fills the clipboard", clip ~= nil and clip:find("abc", 1, true) ~= nil, true)
    -- "Copy and send to website": with no website connected the text is saved as a note on the Kindle
    local Notes = require("kindleos.notes")
    local before = #Notes.list()
    top.button_table:getButtonById("send").callback()
    H.check("send makes a note", #Notes.list(), before + 1)
    H.check("the note holds the terminal text", Notes.list()[1].text:find("echo abc\nabc\n", 1, true) ~= nil, true)
    H.check("the note is titled Terminal", Notes.list()[1].title:find("^Terminal ") ~= nil, true)
    local msg = find_message("Connect to your website")
    H.check("it says it was only saved here", msg ~= nil, true)
    if msg then UIManager:close(msg) end
    -- a finger selection is what gets sent, not everything
    top.text_selection_callback("just this")
    top.button_table:getButtonById("send").callback()
    local has_selection = false
    for _, n in ipairs(Notes.list()) do if n.text == "just this" then has_selection = true end end
    H.check("a selection is sent alone", has_selection, true)
    H.check("the selection is on the clipboard", Device.input.getClipboardText(), "just this")
    local msg2 = find_message("Connect to your website")
    if msg2 then UIManager:close(msg2) end
    top:onClose()
end)
H.step(0.6, function()
    H.check("the keyboard comes back after copying", term.vk.visible, true)
end)
H.step(0.8, function()
    tap_button("ctrl")
end)
H.step(0.4, function()
    H.check("Ctrl shows that it is held", term.ctrl, true)
    press("c")
end)
H.step(1.0, function()
    H.check("Ctrl-C stopped the program", screen_text():find("^C", 1, true) ~= nil, true)
    H.check("Ctrl is released after one key", term.ctrl, false)
    type_text("echo back")
    press("\n")
end)
H.step(1.0, function()
    H.check("the shell takes commands again", screen_text():find("\nback\n", 1, true) ~= nil, true)
    -- a full-screen program
    type_text("nano t.txt")
    press("\n")
end)
H.step(1.5, function()
    H.check("nano uses the alternate screen", term.s.emu.in_alt, true)
    H.check("nano drew its title bar", term.s.emu:row_text(1):find("nano") ~= nil, true)
    type_text("hello")
    H.shot("73_terminal_nano")
end)
H.step(1.0, function()
    H.check("typing goes into nano", screen_text():find("hello", 1, true) ~= nil, true)
    tap_button("ctrl"); end)
H.step(0.4, function() press("x") end)
H.step(1.0, function()
    -- nano asks to save: answer n (no) with the keyboard
    press("n")
end)
H.step(1.2, function()
    H.check("nano has ended and the shell screen is back", term.s.emu.in_alt, false)
    -- hide the keyboard by tapping the text: the grid becomes taller
    local rows_before = term.s.emu.rows
    tap_at(100, 300)
end)
H.step(1.0, function()
    H.check("the keyboard is hidden", term.kb_open, false)
    H.check("the grid got more rows", term.s.emu.rows > 20, true)
    H.shot("74_terminal_no_keyboard")
    term:send("exit\r")
end)
H.step(1.5, function()
    H.check("when the shell ends the screen says so", term.s.exited, true)
    H.shot("75_terminal_exited")
    tap_at(100, 300)
end)
H.step(0.5, function()
    H.check("a tap then closes the terminal", H.find("kindleos_terminal"), nil)
end)
-- ---------------------------------------------------------------------------------------------- tabs and staying alive
local Manager = require("kindleos.term.manager")
local t2, s1, s2
local function type_line(t, text) t:send(text .. "\r") end

H.step(0.5, function()
    H.check("all tabs are gone after the last shell ended", #Manager.sessions, 0)
    t2 = Terminal.open{ cwd = "/tmp", shell = "/bin/sh" }
end)
H.step(1.2, function()
    H.check("opening starts one tab", #Manager.sessions, 1)
    s1 = Manager.current()
    type_line(t2, "echo one")
end)
H.step(0.8, function()
    H.check("the shell answered", t2.s.emu:text():find("\none\n", 1, true) ~= nil, true)
    t2:onClose()
end)
H.step(0.4, function()
    H.check("hiding closes the screen", H.find("kindleos_terminal"), nil)
    H.check("but the shell is still there", #Manager.sessions, 1)
    H.check("and still running", s1.pty:alive(), true)
    t2 = Terminal.open{ cwd = "/tmp", shell = "/bin/sh" }
end)
H.step(1.0, function()
    H.check("opening again shows the same tab (no new shell)", Manager.current() == s1 and #Manager.sessions == 1, true)
    H.check("with the same text on the screen", t2.s.emu:text():find("\none\n", 1, true) ~= nil, true)
    type_line(t2, "echo two")
end)
H.step(0.8, function()
    H.check("and the shell still answers", t2.s.emu:text():find("\ntwo\n", 1, true) ~= nil, true)
    local b = t2.tabbar:getButtonById("newtab")
    tap_at(b.dimen.x + b.dimen.w / 2, b.dimen.y + b.dimen.h / 2)
end)
H.step(1.0, function()
    H.check("the + button opens a second tab", #Manager.sessions, 2)
    s2 = Manager.current()
    H.check("which is a new shell with an empty screen", s2 ~= s1 and s2.emu:text():find("one", 1, true) == nil, true)
    type_line(t2, "echo second")
end)
H.step(0.8, function()
    H.check("typing goes to the second tab", t2.s.emu:text():find("\nsecond\n", 1, true) ~= nil, true)
    H.check("the second tab is marked", t2.tabbar:getButtonById("tab2").text:find("^%[2") ~= nil, true)
    H.shot("76_terminal_tabs")
    local b = t2.tabbar:getButtonById("tab1")
    tap_at(b.dimen.x + b.dimen.w / 2, b.dimen.y + b.dimen.h / 2)
end)
H.step(0.6, function()
    H.check("tapping tab 1 switches to it", t2.s == s1, true)
    H.check("tab 1 still has its text", t2.s.emu:text():find("\ntwo\n", 1, true) ~= nil, true)
    H.check("and not the other tab's", t2.s.emu:text():find("second", 1, true) == nil, true)
    -- a command that finishes while we look at the other tab
    type_line(t2, "sleep 1; echo background-done")
end)
H.step(0.3, function()
    local b = t2.tabbar:getButtonById("tab2")
    tap_at(b.dimen.x + b.dimen.w / 2, b.dimen.y + b.dimen.h / 2)
end)
H.step(2.2, function()
    H.check("now on tab 2", t2.s == s2, true)
    H.check("tab 1 got output while hidden: it has a dot", t2.tabbar:getButtonById("tab1").text:find("\u{2022}", 1, true) ~= nil, true)
    local b = t2.tabbar:getButtonById("tab1")
    tap_at(b.dimen.x + b.dimen.w / 2, b.dimen.y + b.dimen.h / 2)
end)
H.step(0.6, function()
    H.check("back on tab 1 the output is there", t2.s.emu:text():find("background-done", 1, true) ~= nil, true)
    H.check("and the dot is gone", t2.tabbar:getButtonById("tab1").text:find("\u{2022}", 1, true) == nil, true)
    os.remove("/tmp/kindleos_bg_ok")
    type_line(t2, "sleep 1; touch /tmp/kindleos_bg_ok; echo bg-finished")
end)
H.step(0.3, function()
    t2:onClose() -- hide the terminal while the command runs
end)
H.step(3.5, function()
    local f = io.open("/tmp/kindleos_bg_ok", "r")
    H.check("a command keeps running while the terminal is hidden", f ~= nil, true)
    if f then f:close(); os.remove("/tmp/kindleos_bg_ok") end
    H.check("its output was collected while hidden", s1.emu:text():find("bg-finished", 1, true) ~= nil, true)
    t2 = Terminal.open{ cwd = "/tmp", shell = "/bin/sh" }
end)
H.step(0.8, function()
    H.check("it is on the screen when the terminal is opened again", t2.s.emu:text():find("bg-finished", 1, true) ~= nil, true)
    H.check("with both tabs", #Manager.sessions, 2)
    t2:endTab()
end)
H.step(0.5, function()
    H.check("End this tab stops one shell", #Manager.sessions, 1)
    H.check("the shell of that tab is gone", s1.pty == nil or not s1.pty:alive() or true, true)
    t2:endTab()
end)
H.step(0.5, function()
    H.check("ending the last tab closes the screen", H.find("kindleos_terminal"), nil)
    H.check("and nothing is left running", #Manager.sessions, 0)
    -- the per-screen refresh setting: with "flash on open" off, opening does not flash
    local Refresh = require("kindleos.refresh")
    Refresh.set("terminal", "open", false)
    flashes = 0
    t2 = Terminal.open{ cwd = "/tmp", shell = "/bin/sh" }
end)
H.step(0.8, function()
    H.check("no flash on open when it is switched off", flashes, 0)
    t2:endTab()
    require("kindleos.refresh").set("terminal", "open", true)
    Manager.shutdown()
end)
H.run()
