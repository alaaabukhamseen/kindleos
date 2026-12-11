-- Bug hunt: presses every home tile, every Tools item, every game in the Games list, every Settings section and every
-- row inside each section (and the pickers they open), closing what opened each time. Any Lua error is a failure.
-- Rows that would really leave (restart KOReader, open a Kindle app) are pressed with those exits caught.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local Kindle = require("kindleos.kindle")
local home_dir = os.getenv("KO_HOME") .. "/kindle_home"
require("libs/libkoreader-lfs").mkdir(home_dir)
G_reader_settings:saveSetting("home_dir", home_dir)
Kindle.on_exit_for_tests = function() end
Kindle.on_reboot_for_tests = function() end
require("kindleos.update_ui").restart_now = function() end -- (would end the test)
G_reader_settings:saveSetting("kindleos_update_notice", false)

local base -- how many widgets are on screen before each press
local function stack_size() return #UIManager._window_stack end
local function close_new()
    for __ = 1, 20 do
        if stack_size() <= base then break end
        local w = UIManager._window_stack[#UIManager._window_stack].widget
        if w.onClose and w.name and tostring(w.name):find("^kindleos") and w.name ~= "kindleos_home" then
            local ok = pcall(w.onClose, w)
            if not ok or UIManager._window_stack[#UIManager._window_stack].widget == w then UIManager:close(w) end
        else
            UIManager:close(w)
        end
    end
end
local function press(what, fn)
    local ok, err = xpcall(fn, debug.traceback)
    H.check("no error: " .. what .. (ok and "" or ("  -> " .. tostring(err):sub(1, 300))), ok, true)
end
local function top() return UIManager._window_stack[#UIManager._window_stack].widget end

local steps = {}
local function later(fn) steps[#steps + 1] = fn end

H.step(0.5, function()
    H.dismiss_popups()
    local Home = require("kindleos.home")
    if not H.find("kindleos_home") then UIManager:show(Home:new{}) end
    base = stack_size()
end)

-- every home tile
for i = 1, 12 do
    H.step(0.6, function()
        local home = H.find("kindleos_home")
        local t = home.tiles[i]
        if t.label == "KOReader" then return end -- (closes KindleOS on purpose)
        press("home tile " .. t.label, function() t.callback() end)
    end)
    H.step(0.8, function() close_new() end)
end

-- every Tools item and every game
H.step(0.3, function()
    for __, tool in ipairs(require("kindleos.tools.menu").list) do
        later(function() press("tool " .. tool.id, tool.open) end)
    end
    for __, game in ipairs(require("kindleos.games")) do
        later(function() press("game " .. game.name, game.open) end)
    end
end)
for k = 1, 20 do
    H.step(0.7, function() if steps[k] then steps[k]() end end)
    H.step(0.7, function() if steps[k] then close_new() end end)
end

-- every Settings section, every row in it, and one level of the pickers those rows open
local S = require("kindleos.settings_ui")
local SECTIONS = { "wifi", "screen", "reading", "power", "language", "storage", "security", "kindleos", "apps" }
local SKIP = { ["Restart KOReader"] = true } -- (pressed above with the restart caught)
for __, sec in ipairs(SECTIONS) do
    for r = 1, 9 do
        H.step(0.35, function()
            close_new()
            press("open section " .. sec, function() S["open_" .. sec]() end)
            local d = H.find("kindleos_settings_" .. sec)
            if not d or not d.buttons[r] then return end
            local text = d.buttons[r][1].text
            if SKIP[text] then return end
            press(sec .. " > " .. text, function() d.buttons[r][1].callback() end)
        end)
        H.step(0.5, function()
            -- a picker or dialog opened by the row: press its first button too (not OK on a question)
            local w = top()
            if w and w.buttons and type(w.buttons[1]) == "table" and w.buttons[1][1] and w.buttons[1][1].callback and not w.ok_callback then
                local t = w.buttons[1][1].text or "?"
                if not tostring(t):find("Turn prayer times off", 1, true) then
                    press(sec .. " row " .. r .. " > picker > " .. tostring(t), function() w.buttons[1][1].callback() end)
                end
            end
        end)
        H.step(0.4, function() close_new() end)
    end
end
-- the main Settings list and About
H.step(0.3, function() press("Settings list", function() S.open{} end) end)
H.step(0.4, function()
    local d = H.find("kindleos_settings")
    press("About this Kindle", function() d.buttons[#d.buttons][1].callback() end)
end)
H.step(0.4, function()
    H.check("About opens", H.find("kindleos_about") ~= nil, true)
    close_new()
end)
H.run()
