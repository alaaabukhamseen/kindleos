-- The saved TV: its home-network address, whether this Kindle has been paired with it, and where the client certificate is.
-- The certificate is made on your computer by the installer (the Kindle has no openssl) and copied to the settings folder.
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local Atv = require("kindleos.tv.atv")

local Config = {}

local function dir() return DataStorage:getSettingsDir() end
local function store() return LuaSettings:open(dir() .. "/kindleos_tv.lua") end

function Config.cert_path() return dir() .. "/kindleos_tv_cert.pem" end
function Config.key_path() return dir() .. "/kindleos_tv_key.pem" end

local function exists(path)
    local f = io.open(path, "rb")
    if f then f:close() end
    return f ~= nil
end

function Config.have_certificate() return exists(Config.cert_path()) and exists(Config.key_path()) end

--- Tidy what was typed: spaces removed. Returns the address, or nil and a message (only private home addresses are accepted).
function Config.clean_host(text)
    local host = tostring(text or ""):gsub("%s", "")
    if host == "" then return nil, "Type the TV's address, like 192.168.1.50." end
    if not Atv.is_home_address(host) then
        return nil, "That is not a home-network address. It looks like 192.168.1.50 (see your TV's Wi-Fi settings)."
    end
    return host
end

function Config.host() return store():readSetting("host") end
function Config.paired() return store():isTrue("paired") and Config.host() ~= nil end

function Config.save(host, paired)
    local s = store()
    s:saveSetting("host", host)
    s:saveSetting("paired", paired and true or false)
    s:flush()
end

function Config.forget()
    local s = store()
    s:delSetting("host"); s:delSetting("paired")
    s:flush()
end

return Config
