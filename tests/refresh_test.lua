-- kindleos/refresh.lua: per-screen flash settings.
package.path = "kindleos.koplugin/?.lua;" .. package.path
package.preload["gettext"] = function() return function(s) return s end end
local flashes = 0
local redraws = 0
package.preload["kindleos.repaint"] = function() return { full = function() flashes = flashes + 1 end, redraw = function() redraws = redraws + 1 end } end
local store = {}
G_reader_settings = {
    readSetting = function(_, k) return store[k] end,
    saveSetting = function(_, k, v) store[k] = v end,
}
local R = require("kindleos.refresh")
local fails, total = 0, 0
local function check(name, got, want)
    total = total + 1
    if got ~= want then fails = fails + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
check("flash on open is the default", R.get("home").open, true)
check("the terminal flashes every 40 updates by default", R.get("terminal").every, 40)
check("the calculator never flashes while in use by default", R.get("calculator").every, 0)
R.opened("home"); check("opening flashes", flashes, 1)
R.set("home", "open", false); R.opened("home"); check("no flash when switched off", flashes, 1)
check("but the whole screen is still redrawn (no half-drawn screens)", redraws, 1)
check("the setting is kept", R.get("home").open, false)
check("other screens are not affected", R.get("library").open, true)
flashes = 0
R.set("terminal", "every", 3)
check("update 1", R.tick("terminal"), false); check("update 2", R.tick("terminal"), false); check("update 3 flashes", R.tick("terminal"), true)
check("one flash", flashes, 1); check("the count starts over", R.tick("terminal"), false)
R.set("terminal", "every", 0)
for _ = 1, 200 do R.tick("terminal") end
check("never means never", flashes, 1)
check("a screen that does not exist", R.set("nope", "open", true), false); check("a setting that does not exist", R.set("home", "colour", 1), false)
store.kindleos_refresh = { home = { open = "junk", every = -5 }, terminal = "oops" }
check("junk in the settings file is ignored (open)", R.get("home").open, true); check("junk every", R.get("home").every, 0)
check("junk table", R.get("terminal").every, 40)
local called = 0
local wrapped = R.after("library", function(a) called = called + 1; return a end)
flashes = 0
check("a wrapped tile action returns its value", wrapped(7), 7); check("and flashes", flashes, 1)
check("summary for the terminal", R.summary("terminal"):find("every 40 updates") ~= nil, true)
check("summary for books has no 'every' part", R.summary("books"):find("every") == nil, true)
print(string.format("%d checks, %d failures", total, fails))
os.exit(fails == 0 and 0 or 1)
