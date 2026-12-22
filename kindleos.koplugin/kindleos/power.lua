-- Battery reading that is never stale. KOReader's getCapacity() remembers its answer for 60 seconds,
-- so right after plugging in or unplugging the Kindle it can still show the old percentage. We ask for a fresh
-- reading every time (it is one cheap read, and only done when the panel opens or the sync report is built).
local Device = require("device")

local Power = {}

--- { percent = 0..100, charging = true/false } or nil when the battery cannot be read. `powerd` is for tests.
function Power.read(powerd)
    local ok, result = pcall(function()
        powerd = powerd or Device:getPowerDevice()
        if not powerd then return nil end
        if powerd.invalidateCapacityCache then powerd:invalidateCapacityCache() end
        local pct = powerd:getCapacity()
        if type(pct) ~= "number" then return nil end
        pct = math.max(0, math.min(100, math.floor(pct + 0.5)))
        local charging = false
        pcall(function() charging = powerd:isCharging() and true or false end)
        return { percent = pct, charging = charging }
    end)
    return ok and result or nil
end

Power.LOW = 15
local warned = false

--- Battery low and not charging: turn Wi-Fi off, once. If you switch it on again it stays on until the battery
--- has been above the limit again. (Settings > KindleOS > Wi-Fi off when the battery is low). `opts` is for tests.
function Power.guard(opts)
    opts = opts or {}
    if G_reader_settings:readSetting("kindleos_battery_guard") == false then return false end
    local b = opts.battery or Power.read()
    if not b then return false end
    if b.charging or b.percent > Power.LOW then warned = false; return false end
    if warned then return false end
    local net = opts.net or require("ui/network/manager")
    local on = false
    pcall(function() on = net:isWifiOn() end)
    if not on then return false end
    warned = true
    net:turnOffWifi()
    local _ = require("gettext")
    require("ui/uimanager"):show(require("ui/widget/infomessage"):new{
        text = string.format(_("Battery %d%%: Wi-Fi was turned off to save power."), b.percent), timeout = 6 })
    return true
end

-- Charging that fails quietly (a loose cable, charger or port). KindleOS cannot repair that, only tell you.
local flips, last_told, plug = {}, 0, 0
Power.RISE_AFTER = 30 * 60

local function warn(text)
    require("ui/uimanager"):show(require("ui/widget/infomessage"):new{ name = "kindleos_charging", text = text })
end

--- The charger was connected (true) or disconnected (false). `opts` is for tests: now, read, later(seconds, fn).
function Power.plug_event(plugged, opts)
    opts = opts or {}
    local _ = require("gettext")
    local now = opts.now or os.time()
    local read = opts.read or Power.read
    plug = plug + 1
    local mine = plug
    flips[#flips + 1] = now
    while flips[1] and now - flips[1] > 120 do table.remove(flips, 1) end
    if #flips >= 4 and now - last_told > 600 then
        last_told = now
        warn(_("The charger keeps connecting and disconnecting.\n\nTry another cable and a wall charger, and check the Kindle's port for dust."))
        return "flicker"
    end
    if not plugged then return end
    local start = read()
    if not start or start.percent >= 95 then return end
    local later = opts.later or function(s, fn) require("ui/uimanager"):scheduleIn(s, fn) end
    later(Power.RISE_AFTER, function()
        if mine ~= plug then return end -- unplugged or plugged again meanwhile
        local b = read()
        if not b or not b.charging or b.percent > start.percent then return end
        warn(string.format(_("Plugged in for 30 minutes, but the battery is still at %d%%.\n\nTry another cable and a wall charger."), b.percent))
    end)
end

return Power
