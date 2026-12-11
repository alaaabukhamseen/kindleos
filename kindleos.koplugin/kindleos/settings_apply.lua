-- Applies the settings the website asked for. Only keys that are in settings_schema.json (the copy
-- shipped with this plugin) are ever touched, each with its own checked value and its own safe action.
local Device = require("device")
local Event = require("ui/event")
local JSON = require("json")
local UIManager = require("ui/uimanager")
local U = require("kindleos.syncutil")

local Apply = {}

local function load_schema()
    local path = package.searchpath("kindleos.settings_apply", package.path)
    local dir = path and path:match("^(.*)/[^/]*$")
    local f = dir and io.open(dir .. "/settings_schema.json", "rb")
    if not f then error("settings_schema.json is missing next to settings_apply.lua") end
    local text = f:read("*a")
    f:close()
    return JSON.decode(text)
end

local schema
function Apply.schema()
    schema = schema or load_schema()
    return schema
end

function Apply.def(key)
    for _, d in ipairs(Apply.schema().settings) do
        if d.key == key then return d end
    end
end

local function save(key, value) G_reader_settings:saveSetting(key, value) end

-- What each setting does. Each returns "applied" (already in effect), "restart" or "later".
local APPLIERS = {
    night_mode = function(v)
        UIManager:broadcastEvent(Event:new("SetNightMode", v))
        if G_reader_settings:isTrue("night_mode") ~= v then -- nothing was listening: do what KOReader does itself
            Device.screen:toggleNightMode()
            UIManager:setDirty("all", "full")
            UIManager:ToggleNightMode(v)
            save("night_mode", v)
        end
        return "applied"
    end,
    full_refresh_count = function(v)
        UIManager:setRefreshRate(v, nil)
        return "applied"
    end,
    low_pan_rate = function(v)
        Device.screen.low_pan_rate = v
        save("low_pan_rate", v)
        return "applied"
    end,
    screensaver_show_message = function(v) save("screensaver_show_message", v); return "applied" end,
    auto_suspend_timeout_seconds = function(v) save("auto_suspend_timeout_seconds", v); return "restart" end,
    copt_font_size = function(v) save("copt_font_size", v); return "later" end,
    auto_open_next = function(v)
        -- KOReader's own end-of-document action: open the next file in the folder, no question asked
        save("auto_open_next", v)
        save("end_document_action", v and "next_file" or "pop-up")
        -- "next file" walks the folder in the file browser's order; name order keeps ch 2 before ch 10
        if v then save("collate", "natural") end
        return "applied"
    end,
    language = function(v) save("language", v); return "restart" end,
    kindleos_open_on_start = function(v) save("kindleos_open_on_start", v); return "later" end,
    kindleos_auto_sync = function(v) save("kindleos_auto_sync", v); return "applied" end,
}

local function current(def)
    local v = G_reader_settings:readSetting(def.key)
    if def.type == "toggle" then return v == true end
    return v
end

--- The value a setting has now (as the website would send it).
function Apply.current(key)
    local def = Apply.def(key)
    return def and current(def)
end

--- Apply a settings table from the website.
--- Returns { applied = {keys}, restart = {keys}, later = {keys}, unchanged = {keys}, rejected = { {key=, error=}, ... } }
function Apply.apply_all(settings)
    local r = { applied = {}, restart = {}, later = {}, unchanged = {}, rejected = {} }
    local keys = {}
    for k in pairs(settings) do keys[#keys + 1] = tostring(k) end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local def = Apply.def(key)
        local fn = def and APPLIERS[key]
        if not def or not fn then
            r.rejected[#r.rejected + 1] = { key = key, error = "not a setting this Kindle accepts" }
        else
            local ok, value = U.validate_setting(def, settings[key])
            if not ok then
                r.rejected[#r.rejected + 1] = { key = key, error = value }
            elseif current(def) == value and key ~= "night_mode" then
                r.unchanged[#r.unchanged + 1] = key
            elseif key == "night_mode" and G_reader_settings:isTrue("night_mode") == value then
                r.unchanged[#r.unchanged + 1] = key
            else
                local worked, status = pcall(fn, value)
                if not worked then
                    r.rejected[#r.rejected + 1] = { key = key, error = "could not be applied: " .. tostring(status) }
                    status = nil
                end
                if status then
                    local bucket = status == "restart" and r.restart or status == "later" and r.later or r.applied
                    bucket[#bucket + 1] = key
                end
            end
        end
    end
    G_reader_settings:flush()
    return r
end

return Apply
