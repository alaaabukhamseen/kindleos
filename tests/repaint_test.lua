-- kindleos/repaint.lua: one full flash a moment after something opens, never several.
package.path = "kindleos.koplugin/?.lua;" .. package.path
local scheduled, dirty = {}, {}
package.loaded["ui/uimanager"] = {
    scheduleIn = function(_, delay, fn) scheduled[#scheduled + 1] = { delay = delay, fn = fn } end,
    unschedule = function(_, fn) for i = #scheduled, 1, -1 do if scheduled[i].fn == fn then table.remove(scheduled, i) end end end,
    setDirty = function(_, what, mode) dirty[#dirty + 1] = tostring(what) .. ":" .. tostring(mode) end,
}
local Repaint = require("kindleos.repaint")
local fails, total = 0, 0
local function check(name, got, want)
    total = total + 1
    if got ~= want then fails = fails + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end

Repaint.full()
check("one flash is waiting", #scheduled, 1)
check("it waits a moment so the new screen is drawn first", scheduled[1].delay > 0, true)
check("nothing is repainted yet", #dirty, 0)
Repaint.full(); Repaint.full(0.3)
check("asking again does not stack flashes", #scheduled, 1)
check("the last delay wins", scheduled[1].delay, 0.3)
scheduled[1].fn()
check("the flash repaints everything", dirty[1], "all:full")

scheduled, dirty = {}, {}
local ran = 0
local wrapped = Repaint.after(function(a) ran = ran + 1; return a * 2 end)
check("a wrapped action still returns its result", wrapped(21), 42)
check("it ran once", ran, 1)
check("and a flash is waiting", #scheduled, 1)
print(string.format("%d checks, %d failures", total, fails))
os.exit(fails == 0 and 0 or 1)
