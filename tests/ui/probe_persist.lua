local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local DataStorage = require("datastorage")
local Sync = require("kindleos.sync")
H.step(0.5, function()
    H.dismiss_popups()
    local path = DataStorage:getSettingsDir() .. "/kindleos_sync.lua"
    H.log("info: settings file would be " .. path)
    H.log("info: set_credentials -> " .. tostring((Sync.set_credentials("my-site.vercel.app", "kindle-pass-123"))))
    local f = io.open(path, "rb")
    H.log("info: file exists on disk: " .. tostring(f ~= nil))
    if f then H.log("info: file content: " .. (f:read("*a"):gsub("%s+", " "))); f:close() end
    -- what a NEW process would see: a brand-new LuaSettings object read from disk
    local fresh = require("luasettings"):open(path)
    H.log("info: fresh read server=" .. tostring(fresh:readSetting("server")) .. " password=" .. tostring(fresh:readSetting("password")))
    H.check("a fresh read sees the saved login", fresh:readSetting("password"), "kindle-pass-123")
end)
H.run()
