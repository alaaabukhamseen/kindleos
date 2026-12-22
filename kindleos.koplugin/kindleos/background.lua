-- Automatic sync while the Kindle is awake. KOReader cannot run while the Kindle sleeps, so this does two things:
--   * every 20 minutes while KOReader is awake, it syncs if the last sync is older than your chosen number of hours
--   * a short while after the Kindle wakes up, it does the same check
-- It only syncs when Wi-Fi is ALREADY on (it never turns Wi-Fi on by itself: that would cost battery).
local UIManager = require("ui/uimanager")

local Background = {}

Background.CHOICES = { 0, 1, 3, 6, 12 } -- hours; 0 = off
local SETTING = "kindleos_background_hours"
local running, started = false, false

function Background.hours()
    local h = G_reader_settings:readSetting(SETTING)
    if type(h) ~= "number" or h < 0 or h > 48 then return 3 end
    return h
end

function Background.set_hours(h)
    G_reader_settings:saveSetting(SETTING, h)
    G_reader_settings:flush()
end

--- Next choice in the list (for the button that cycles through them).
function Background.next_choice()
    local cur = Background.hours()
    for i, h in ipairs(Background.CHOICES) do
        if h == cur then return Background.CHOICES[i % #Background.CHOICES + 1] end
    end
    return Background.CHOICES[1]
end

function Background.label(h)
    h = h or Background.hours()
    if h == 0 then return "off" end
    return h == 1 and "every hour" or ("every " .. h .. " hours")
end

--- Pure rule: is a sync due? (`last` is the time of the last sync or nil)
function Background.due(now, last, hours)
    if type(hours) ~= "number" or hours <= 0 then return false end
    if type(last) ~= "number" then return true end
    return now - last >= hours * 3600
end

--- Sync now if it is due, connected and online. `opts` is for tests: { now =, online =, run = function }.
--- Returns true when a sync was started.
function Background.maybe_sync(opts)
    opts = opts or {}
    if running then return false end
    if not G_reader_settings:nilOrTrue("kindleos_auto_sync") then return false end
    local Sync = require("kindleos.sync")
    if not Sync.is_configured() then return false end
    if not Background.due(opts.now or os.time(), Sync.config().last_time, Background.hours()) then return false end
    local online = opts.online
    if online == nil then
        local ok, result = pcall(function() return require("ui/network/manager"):isOnline() end)
        online = ok and result
    end
    if not online then return false end
    running = true
    local run = opts.run or function() require("kindleos.sync_ui").run({ silent = true }) end
    pcall(run)
    running = false
    return true
end

--- Start the 20-minute check (once per KOReader run, however many plugin copies load).
function Background.start()
    if started then return end
    started = true
    local function tick()
        pcall(function() require("kindleos.power").guard() end)
        Background.maybe_sync()
        UIManager:scheduleIn(20 * 60, tick)
    end
    UIManager:scheduleIn(20 * 60, tick)
end

--- The Kindle woke up: give Wi-Fi a moment to come back, then check.
function Background.on_resume()
    UIManager:scheduleIn(25, function()
        pcall(function() require("kindleos.power").guard() end)
        Background.maybe_sync()
    end)
end

return Background
