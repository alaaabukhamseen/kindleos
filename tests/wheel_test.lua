-- kindleos/tools/wheel.lua: option parsing and where the wheel stops.
package.path = "kindleos.koplugin/?.lua;" .. package.path
local W = require("kindleos.tools.wheel")
local fails, total = 0, 0
local function check(name, got, want)
    total = total + 1
    if got ~= want then fails = fails + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
local o = W.parse("  pizza \n\n burger\r\nsushi  \n   \n")
check("three options", #o, 3); check("trimmed", o[1], "pizza"); check("windows line ends", o[2], "burger"); check("last", o[3], "sushi")
check("nothing gives an empty list", #W.parse(""), 0); check("nil is fine", #W.parse(nil), 0)
local many = {}; for i = 1, 30 do many[i] = "o" .. i end
check("at most 12", #W.parse(table.concat(many, "\n")), 12)
check("long options are cut", #W.parse(("x"):rep(100))[1], 24)
local ar = W.parse(("ك"):rep(30))[1]
check("a cut never splits an Arabic letter", #ar % 2, 0); check("and is whole letters", ar:match("^[\216-\219][\128-\191]") ~= nil, true)
check("no turn: the first option is at the pointer", W.segment_at(0, 4), 1)
local seg = W.TWO_PI / 4
check("a little turn clockwise brings the LAST option to the pointer", W.segment_at(seg * 0.5, 4), 4)
check("1.5 segments", W.segment_at(seg * 1.5, 4), 3); check("2.5 segments", W.segment_at(seg * 2.5, 4), 2)
check("a full turn is the same", W.segment_at(W.TWO_PI + 0.1, 4), 4)
check("negative rotation works", W.segment_at(-seg * 0.5, 4), 1 + 0)
for n = 2, 12 do
    for target = 1, n do
        for _, inside in ipairs({ 0.15, 0.5, 0.85 }) do
            local r = W.rotation_for(target, n, inside, 4)
            if W.segment_at(r, n) ~= target then check("lands on " .. target .. " of " .. n, W.segment_at(r, n), target) end
        end
    end
end
total = total + 1 -- the loop above only reports failures
local seed = 12345
local function rnd() seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648 end
local counts = {}
for _ = 1, 6000 do
    local target, final = W.spin(6, rnd)
    check("the spin ends on its pick", W.segment_at(final, 6), target)
    counts[target] = (counts[target] or 0) + 1
    if final < W.TWO_PI * 2 then check("it turns several times", final > W.TWO_PI * 2, true) end
end
for i = 1, 6 do check("option " .. i .. " is picked about a sixth of the time", counts[i] > 850 and counts[i] < 1150, true) end
local frames = W.frames(100, 10)
check("ten frames", #frames, 10); check("the last frame is the end", frames[10], 100)
check("always moving forward", frames[2] > frames[1] and frames[10] > frames[9], true)
check("slowing down: big steps first", (frames[2] - frames[1]) > (frames[10] - frames[9]), true)
print(string.format("%d checks, %d failures", total, fails))
os.exit(fails == 0 and 0 or 1)
