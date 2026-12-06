package.path = "kindleos.koplugin/?.lua;" .. package.path
-- a fake KOReader power device that, like the real one, keeps an answer for 60 seconds until the cache is invalidated
package.preload["device"] = function() return { getPowerDevice = function() return nil end } end
local P = require("kindleos.power")
local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then failures = failures + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
local function fake(real)
    local pd = { cached = nil, charging = false, real = real }
    function pd:getCapacity() if self.cached == nil then self.cached = self.real end return self.cached end
    function pd:invalidateCapacityCache() self.cached = nil end
    function pd:isCharging() return self.charging end
    return pd
end
local pd = fake(80)
check("first read", P.read(pd).percent, 80)
pd.real = 74 -- the battery dropped; KOReader's own cache would still say 80
check("a stale cached value is never shown", P.read(pd).percent, 74)
pd.charging = true
check("charging is reported", P.read(pd).charging, true)
pd.real = 100.4
check("rounded", P.read(pd).percent, 100)
pd.real = 130
check("never above 100", P.read(pd).percent, 100)
pd.real = -5
check("never below 0", P.read(pd).percent, 0)
pd.real = "garbage"
check("garbage gives nothing", P.read(pd), nil)
check("a broken power device gives nothing", P.read({ getCapacity = function() error("boom") end }), nil)
check("no power device gives nothing", P.read(), nil)
local plain = { getCapacity = function() return 50 end } -- no invalidate function, no charging function
check("works without the extras", P.read(plain).percent, 50)
print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
