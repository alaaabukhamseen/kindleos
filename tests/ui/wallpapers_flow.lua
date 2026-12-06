local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local W = require("kindleos.wallpapers")
local WUI = require("kindleos.wallpapers_ui")
local Screensaver = require("ui/screensaver")

ORIG = nil
local tool = os.getenv("KINDLEOS_UI_DIR") .. "/../../tools/make_wallpaper.py"
local function sh(cmd) local ok = os.execute(cmd); return ok == true or ok == 0 end
local function size_of(path) return lfs.attributes(path, "size") end
local function screensaver_pick()
    Screensaver:setup()
    local f = Screensaver.image_file
    Screensaver:cleanup() -- release what setup prepared, we only wanted to know the choice
    return f and f:match("([^/]+)$"), f
end
local function names(dir) local t = {} for n in lfs.dir(dir) do if n:sub(1, 1) ~= "." then t[#t + 1] = n end end table.sort(t) return t end

H.step(0.5, function()
    H.dismiss_popups()
    local dir = W.dir()
    sh("mkdir -p '" .. dir .. "'")
    H.check("make a_one", sh("python3 -I '" .. tool .. "' text ONE -o '" .. dir .. "/a_one.png'"), true)
    H.check("make b_two", sh("python3 -I '" .. tool .. "' text TWO --invert -o '" .. dir .. "/b_two.png'"), true)
    H.check("make c_three", sh("python3 -I '" .. tool .. "' text THREE --author Tester -o '" .. dir .. "/c_three.png'"), true)
    local f = io.open(dir .. "/notes.txt", "w"); f:write("not a picture"); f:close()
    sh("mkdir -p '" .. dir .. "/subfolder'")
    H.check("only real pictures are listed, in order", table.concat(W.list(), ","), "a_one.png,b_two.png,c_three.png")
    H.check("starts as normal sleep screen", W.mode(), "normal")
    ORIG = { type = G_reader_settings:readSetting("screensaver_type"), dir = G_reader_settings:readSetting("screensaver_dir"),
        cycle = G_reader_settings:readSetting("screensaver_cycle_images_alphabetically"),
        message = G_reader_settings:isTrue("screensaver_show_message") }
    H.check("fresh KOReader shows the Sleeping box by default (the reason we switch it off)", ORIG.message, true)
    H.check("restore does nothing when nothing changed", W.restore(), false)
end)

H.step(0.2, function()
    H.check("use_all random ok", W.use_all(true), true)
    H.check("mode random", W.mode(), "random")
    H.check("screensaver type set", G_reader_settings:readSetting("screensaver_type"), "random_image")
    H.check("screensaver dir set", G_reader_settings:readSetting("screensaver_dir"), W.dir())
    H.check("Sleeping box switched off while wallpapers are used", G_reader_settings:isTrue("screensaver_show_message"), false)
    local seen = {}
    for i = 1, 12 do local n = screensaver_pick(); seen[n or "nil"] = true end
    local ok = true; for n in pairs(seen) do if not (n == "a_one.png" or n == "b_two.png" or n == "c_three.png") then ok = false end end
    H.check("random mode only picks our pictures", ok, true)
    -- (KOReader's own picker reseeds from the clock on every pick, so picks within one second repeat; real sleeps are minutes apart)
end)

H.step(0.2, function()
    H.check("use_all in order ok", W.use_all(false), true)
    H.check("mode order", W.mode(), "order")
    H.check("1st picture", (screensaver_pick()), "a_one.png")
    H.check("2nd picture", (screensaver_pick()), "b_two.png")
    H.check("3rd picture", (screensaver_pick()), "c_three.png")
    H.check("wraps around", (screensaver_pick()), "a_one.png")
end)

H.step(0.2, function()
    H.check("use_single ok", W.use_single("b_two.png"), true)
    H.check("mode single", W.mode(), "single")
    H.check("current folder holds exactly that picture", table.concat(names(W.current_dir()), ","), "b_two.png")
    H.check("copy is the same size as the original", size_of(W.current_dir() .. "/b_two.png"), size_of(W.dir() .. "/b_two.png"))
    for i = 1, 4 do H.check("single always b_two #" .. i, (screensaver_pick()), "b_two.png") end
    H.check("switch single to c_three", W.use_single("c_three.png"), true)
    H.check("old copy replaced", table.concat(names(W.current_dir()), ","), "c_three.png")
    H.check("originals untouched", table.concat(W.list(), ","), "a_one.png,b_two.png,c_three.png")
    H.check("single_name", W.single_name(), "c_three.png")
end)

H.step(0.2, function()
    -- unsafe or wrong names are refused and change nothing
    for _, bad in ipairs({ "../../etc/passwd", "a/b.png", ".hidden.png", "missing.png", "notes.txt", "subfolder", "" }) do
        H.check("refused: '" .. bad .. "'", (W.use_single(bad)), false)
    end
    H.check("still single c_three", W.single_name(), "c_three.png")
end)

H.step(0.2, function()
    H.check("restore puts everything back", W.restore(), true)
    H.check("mode normal again", W.mode(), "normal")
    H.check("screensaver_type back to the original", G_reader_settings:readSetting("screensaver_type"), ORIG.type)
    H.check("screensaver_dir back to the original", G_reader_settings:readSetting("screensaver_dir"), ORIG.dir)
    H.check("cycle setting back to the original", G_reader_settings:readSetting("screensaver_cycle_images_alphabetically"), ORIG.cycle)
    H.check("Sleeping box setting back to the original", G_reader_settings:isTrue("screensaver_show_message"), ORIG.message)
    H.check("restore twice does nothing", W.restore(), false)
    -- a user who already had their own sleep screen setup gets exactly that back
    G_reader_settings:saveSetting("screensaver_type", "cover")
    G_reader_settings:saveSetting("screensaver_dir", "/somewhere/else")
    H.check("use_all from an existing setup", W.use_all(true), true)
    H.check("second change keeps the real original", W.use_single("a_one.png"), true)
    H.check("restore brings back the user's own settings", W.restore(), true)
    H.check("type restored", G_reader_settings:readSetting("screensaver_type"), "cover")
    H.check("dir restored", G_reader_settings:readSetting("screensaver_dir"), "/somewhere/else")
    G_reader_settings:delSetting("screensaver_dir")
    if ORIG.type then G_reader_settings:saveSetting("screensaver_type", ORIG.type) else G_reader_settings:delSetting("screensaver_type") end
end)

H.step(0.2, function()
    -- no pictures: refuses politely
    local dir = W.dir()
    sh("mkdir -p /tmp/kindleos_empty_probe")
    local keep = dir .. "_kept"
    sh("mv '" .. dir .. "' '" .. keep .. "' && mkdir -p '" .. dir .. "'")
    H.check("use_all refuses with no pictures", (W.use_all(true)), false)
    H.check("settings untouched", W.mode(), "normal")
    sh("rmdir '" .. dir .. "' && mv '" .. keep .. "' '" .. dir .. "'")
    H.check("pictures are back", #W.list(), 3)
end)

H.step(0.2, function()
    -- the real sleep screen shows our picture
    W.use_single("c_three.png")
    Screensaver:setup()
    Screensaver:show()
    H.check("real sleep screen chose our picture", Screensaver.image_file and Screensaver.image_file:find("wallpaper_current/c_three.png", 1, true) ~= nil, true)
end)
H.step(0.8, function()
    H.shot("30_sleep_screen_single")
    Screensaver:close()
    W.use_all(false)
    Screensaver:setup(); Screensaver:show()
end)
H.step(0.8, function()
    H.shot("31_sleep_screen_in_order")
    Screensaver:close()
    Screensaver:cleanup()
end)

H.step(0.3, function()
    -- the screens
    WUI.open()
end)
H.step(0.5, function()
    local d = UIManager:getTopmostVisibleWidget()
    H.check("dialog shows picture count and mode", tostring(d.title):find("3 pictures") ~= nil and tostring(d.title):find("one after the other") ~= nil, true)
    H.shot("32_wallpapers_dialog")
    -- tap "Choose one picture..."
    UIManager:close(d)
    d.buttons[2][1].callback()
end)
H.step(0.5, function()
    local d = UIManager:getTopmostVisibleWidget()
    H.shot("33_choose_list")
    UIManager:close(d)
    d.buttons[2][1].callback() -- b_two.png -> preview
end)
H.step(0.8, function()
    local p = H.find("kindleos_wallpaper_preview")
    H.check("preview open", p ~= nil, true)
    H.check("preview names the picture", p.picture, "b_two.png")
    H.shot("34_preview")
    p:onUse()
end)
H.step(0.5, function()
    H.check("preview 'use only this one' set single b_two", W.single_name(), "b_two.png")
    local d = UIManager:getTopmostVisibleWidget()
    H.check("dialog reopened with new status", tostring(d.title):find("only b_two.png") ~= nil, true)
    -- 'Normal sleep screen' button
    UIManager:close(d)
    d.buttons[3][1].callback()
end)
H.step(0.5, function()
    H.check("normal sleep screen button restored settings", W.mode(), "normal")
    local d = UIManager:getTopmostVisibleWidget()
    UIManager:close(d)
    d.buttons[4][1].callback() -- how to add
end)
H.step(0.5, function()
    local m = UIManager:getTopmostVisibleWidget()
    H.check("how-to names the folder", tostring(m.text):find(W.dir(), 1, true) ~= nil, true)
    H.shot("35_how_to")
    UIManager:close(m)
    -- home screen has the new button
    local Home = require("kindleos.home")
    UIManager:show(Home:new{})
end)
H.step(0.5, function()
    H.dismiss_popups()
    H.shot("36_home")
end)
H.run()
