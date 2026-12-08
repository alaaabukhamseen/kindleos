-- Battery saver: sets the KOReader options that decide how long the Kindle stays awake and when Wi-Fi is on.
-- Before the first change the old values are kept, so "Normal" puts everything back exactly as it was.
-- Sleep timers are read by KOReader when it starts, so a restart is needed for them to take effect.
local Battery = {}

local BACKUP = "kindleos_battery_backup"
local MODE = "kindleos_battery_mode"

--- Each profile: the KOReader setting names and values it sets. (A missing value in "normal" means: back to KOReader's default.)
Battery.PROFILES = {
    saver = {
        name = "Saver",
        info = "Sleeps after 2 idle minutes, turns Wi-Fi off by itself when idle, powers off after 1 day idle, gentler scrolling.",
        values = { auto_suspend_timeout_seconds = 120, autoshutdown_timeout_seconds = 86400, auto_disable_wifi = true, low_pan_rate = true },
    },
    max = {
        name = "Maximum",
        info = "Sleeps after 1 idle minute, Wi-Fi off when idle, powers off after 12 idle hours, no automatic sync at start, gentler scrolling.",
        values = { auto_suspend_timeout_seconds = 60, autoshutdown_timeout_seconds = 43200, auto_disable_wifi = true, low_pan_rate = true, kindleos_auto_sync = false },
    },
}
Battery.ORDER = { "saver", "max" }

local function keys_of_all()
    local seen, list = {}, {}
    for __, id in ipairs(Battery.ORDER) do
        for k in pairs(Battery.PROFILES[id].values) do
            if not seen[k] then seen[k] = true; list[#list + 1] = k end
        end
    end
    table.sort(list)
    return list
end

--- "normal", "saver" or "max": what was last chosen here.
function Battery.mode()
    local m = G_reader_settings:readSetting(MODE)
    return Battery.PROFILES[m] and m or "normal"
end

local function remember_originals()
    if type(G_reader_settings:readSetting(BACKUP)) == "table" then return end -- already kept: never overwrite the real originals
    local backup = {}
    for __, k in ipairs(keys_of_all()) do
        local v = G_reader_settings:readSetting(k)
        backup[k] = { had = v ~= nil, value = v }
    end
    G_reader_settings:saveSetting(BACKUP, backup)
end

--- Switch to "saver", "max" or "normal". Returns true, or nil and a message.
function Battery.set(mode)
    if mode == "normal" then
        local backup = G_reader_settings:readSetting(BACKUP)
        if type(backup) == "table" then
            for k, b in pairs(backup) do
                if type(b) == "table" and b.had then G_reader_settings:saveSetting(k, b.value) else G_reader_settings:delSetting(k) end
            end
            G_reader_settings:delSetting(BACKUP)
        end
        G_reader_settings:delSetting(MODE)
        G_reader_settings:flush()
        return true
    end
    local profile = Battery.PROFILES[mode]
    if not profile then return nil, "Unknown mode." end
    remember_originals()
    for __, k in ipairs(keys_of_all()) do
        local v = profile.values[k]
        local b = G_reader_settings:readSetting(BACKUP)[k]
        if v ~= nil then G_reader_settings:saveSetting(k, v)
        elseif b and b.had then G_reader_settings:saveSetting(k, b.value) -- this profile does not touch it: keep the user's value
        else G_reader_settings:delSetting(k) end
    end
    G_reader_settings:saveSetting(MODE, mode)
    G_reader_settings:flush()
    -- gentle scrolling takes effect at once; the sleep timers after a restart
    pcall(function() require("device").screen.low_pan_rate = G_reader_settings:isTrue("low_pan_rate") end)
    return true
end

return Battery
