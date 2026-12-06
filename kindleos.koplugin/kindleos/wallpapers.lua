-- Wallpapers: choose what KOReader shows when the Kindle goes to sleep.
--
-- This only uses KOReader's own sleep-screen settings (screensaver_type = "random_image",
-- screensaver_dir, screensaver_cycle_images_alphabetically). Your own pictures live in
-- <koreader>/kindleos/wallpapers/. The settings that were in place before are remembered, so
-- "Normal sleep screen" puts everything back exactly as it was.
local DataStorage = require("datastorage")
local DocumentRegistry = require("document/documentregistry")
local ffiUtil = require("ffi/util")
local LuaSettings = require("luasettings")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")

local Wallpapers = {}

function Wallpapers.dir() return DataStorage:getDataDir() .. "/kindleos/wallpapers" end
function Wallpapers.current_dir() return DataStorage:getDataDir() .. "/kindleos/wallpaper_current" end

local function memory()
    return LuaSettings:open(DataStorage:getSettingsDir() .. "/kindleos_wallpaper.lua")
end

--- Sorted list of picture file names in a folder (same rule KOReader's sleep screen uses).
local function pictures_in(dir)
    local out = {}
    if lfs.attributes(dir, "mode") ~= "directory" then return out end
    for name in lfs.dir(dir) do
        if name:sub(1, 1) ~= "." and lfs.attributes(dir .. "/" .. name, "mode") == "file"
            and DocumentRegistry:isImageFile(name) then
            out[#out + 1] = name
        end
    end
    table.sort(out, function(a, b) return a:lower() < b:lower() end)
    return out
end

function Wallpapers.list() return pictures_in(Wallpapers.dir()) end

--- "random" | "order" | "single" when the sleep screen uses our pictures, otherwise "normal".
function Wallpapers.mode()
    if G_reader_settings:readSetting("screensaver_type") ~= "random_image" then return "normal" end
    local dir = G_reader_settings:readSetting("screensaver_dir")
    if dir == Wallpapers.current_dir() then return "single" end
    if dir == Wallpapers.dir() then
        return G_reader_settings:isTrue("screensaver_cycle_images_alphabetically") and "order" or "random"
    end
    return "normal"
end

--- Remember the settings that were active before we first changed them.
local function remember_original()
    if Wallpapers.mode() ~= "normal" then return end -- already ours: keep the real original
    local m = memory()
    m:saveSetting("saved", true)
    m:saveSetting("type", G_reader_settings:readSetting("screensaver_type") or false)
    m:saveSetting("dir", G_reader_settings:readSetting("screensaver_dir") or false)
    m:saveSetting("cycle", G_reader_settings:readSetting("screensaver_cycle_images_alphabetically") or false)
    m:saveSetting("message", G_reader_settings:isTrue("screensaver_show_message"))
    m:flush()
end

local function apply(dir, cycle)
    G_reader_settings:saveSetting("screensaver_type", "random_image")
    G_reader_settings:saveSetting("screensaver_dir", dir)
    G_reader_settings:saveSetting("screensaver_cycle_images_alphabetically", cycle)
    -- a fresh KOReader shows a "Sleeping" box on top of the sleep picture: switch it off so the picture is clean
    G_reader_settings:saveSetting("screensaver_show_message", false)
    G_reader_settings:flush()
end

--- Use every picture in the wallpapers folder. random = true: a random one each time; false: one after the other.
--- Returns true, or false + reason.
function Wallpapers.use_all(random)
    if #Wallpapers.list() == 0 then return false, "no pictures" end
    remember_original()
    apply(Wallpapers.dir(), not random)
    return true
end

--- Use one picture only. `name` must be a file in the wallpapers folder.
function Wallpapers.use_single(name)
    if type(name) ~= "string" or name:find("[/\\]") or name:sub(1, 1) == "." then return false, "bad name" end
    local src = Wallpapers.dir() .. "/" .. name
    if lfs.attributes(src, "mode") ~= "file" or not DocumentRegistry:isImageFile(name) then return false, "not found" end
    remember_original()
    local cur = Wallpapers.current_dir()
    util.makePath(cur)
    -- copy first (to a name that is not a picture), and only when it is complete replace the one in use
    local tmp = cur .. "/" .. name .. ".part"
    local err = ffiUtil.copyFile(src, tmp)
    if err or lfs.attributes(tmp, "size") ~= lfs.attributes(src, "size") then
        os.remove(tmp)
        return false, "could not copy the picture (" .. tostring(err or "the Kindle may be full") .. ")"
    end
    -- this folder is ours and only ever holds the one picture in use
    for _, old in ipairs(pictures_in(cur)) do os.remove(cur .. "/" .. old) end
    if not os.rename(tmp, cur .. "/" .. name) then
        os.remove(tmp)
        return false, "could not put the picture in place"
    end
    apply(cur, false)
    return true
end

--- Go back to the sleep screen settings KOReader had before. Returns true, or false when we changed nothing.
function Wallpapers.restore()
    local m = memory()
    if not m:isTrue("saved") then
        if Wallpapers.mode() == "normal" then return false end
        G_reader_settings:delSetting("screensaver_type") -- ours but no memory (should not happen): back to default
        G_reader_settings:delSetting("screensaver_dir")
        G_reader_settings:delSetting("screensaver_cycle_images_alphabetically")
        G_reader_settings:flush()
        return true
    end
    local function put(key, value)
        if value == false or value == nil then G_reader_settings:delSetting(key) else G_reader_settings:saveSetting(key, value) end
    end
    put("screensaver_type", m:readSetting("type"))
    put("screensaver_dir", m:readSetting("dir"))
    put("screensaver_cycle_images_alphabetically", m:readSetting("cycle"))
    G_reader_settings:saveSetting("screensaver_show_message", m:isTrue("message"))
    G_reader_settings:flush()
    m:delSetting("saved")
    m:flush()
    return true
end

--- Name of the picture kept for "single" mode, if any.
function Wallpapers.single_name()
    return pictures_in(Wallpapers.current_dir())[1]
end

return Wallpapers
