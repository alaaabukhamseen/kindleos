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

return Power
