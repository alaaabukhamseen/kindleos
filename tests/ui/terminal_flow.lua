-- Runs inside headless KOReader. Opens the Alaa OS terminal and types into it by tapping the real on-screen keys.
local H = dofile(os.getenv("ALAAOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local Terminal = require("alaaos.term.screen")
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
local function screen_text() return term.emu:text() end

local flashes = 0
local real_setDirty = UIManager.setDirty
UIManager.setDirty = function(self, w, mode, ...)
    if w == "all" and mode == "full" then flashes = flashes + 1 end
    return real_setDirty(self, w, mode, ...)
end
H.step(0.5, function()
    H.dismiss_popups()
    term = Terminal.open{ cwd = "/tmp" }
end)
H.step(0.6, function()
    H.check("opening the terminal flashes the whole screen once", flashes, 1)
end)
H.step(1.5, function()
    UIManager:forceRePaint()
    H.check("a shell started", term.pty ~= nil, true)
    H.check("the keyboard is up", term.vk ~= nil and term.vk.visible == true, true)
    H.check("the prompt is on the screen", term.emu:row_text(1):find("%$") ~= nil or term.emu:row_text(1):find("#") ~= nil, true)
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
    local want = term.emu.rows .. " " .. term.emu.cols
    H.check("the shell knows the window size", screen_text():find("\n" .. want .. "\n", 1, true) ~= nil, true)
    H.shot("72_terminal_typed")
    -- Ctrl as a latch: Ctrl then c stops a running program
    type_text("sleep 60")
    press("\n")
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
    H.check("nano uses the alternate screen", term.emu.in_alt, true)
    H.check("nano drew its title bar", term.emu:row_text(1):find("nano") ~= nil, true)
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
    H.check("nano has ended and the shell screen is back", term.emu.in_alt, false)
    -- hide the keyboard by tapping the text: the grid becomes taller
    local rows_before = term.emu.rows
    tap_at(100, 100)
end)
H.step(1.0, function()
    H.check("the keyboard is hidden", term.kb_open, false)
    H.check("the grid got more rows", term.emu.rows > 20, true)
    H.shot("74_terminal_no_keyboard")
    term:send("exit\r")
end)
H.step(1.5, function()
    H.check("when the shell ends the screen says so", term.exited, true)
    H.shot("75_terminal_exited")
    tap_at(100, 100)
end)
H.step(0.5, function()
    H.check("a tap then closes the terminal", H.find("alaaos_terminal"), nil)
end)
H.run()
