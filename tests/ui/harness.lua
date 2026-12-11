-- Shared helpers for UI test scripts that run inside headless KOReader.
local UIManager = require("ui/uimanager")
local Device = require("device")
local Rules = require("kindleos.chess.rules")

local H = { fails = 0 }

-- Bug catcher for every test: KindleOS code that writes a global variable (a missing "local") or reads one that does
-- not exist (a typo) is reported as a failure. KOReader's own globals are not touched.
do
    local function from_kindleos(level)
        local info = debug.getinfo(level, "S")
        return info and info.source and info.source:find("kindleos.koplugin/", 1, true) and info.source or nil
    end
    local KNOWN_READS = { G_reader_settings = true, G_defaults = true, jit = true, bit = true }
    H.global_problems = {}
    setmetatable(_G, {
        __newindex = function(t, k, v)
            local src = from_kindleos(2)
            if src then H.global_problems[#H.global_problems + 1] = "writes global '" .. tostring(k) .. "' in " .. src:match("kindleos.koplugin/(.*)") .. ":" .. (debug.getinfo(2, "l").currentline or "?") end
            rawset(t, k, v)
        end,
        __index = function(t, k)
            local src = from_kindleos(2)
            if src and not KNOWN_READS[k] then H.global_problems[#H.global_problems + 1] = "reads unknown global '" .. tostring(k) .. "' in " .. src:match("kindleos.koplugin/(.*)") .. ":" .. (debug.getinfo(2, "l").currentline or "?") end
            return nil
        end,
    })
end
local dir = os.getenv("KINDLEOS_SHOTS")
local report = io.open(dir .. "/report.txt", "a")

function H.log(s) report:write(s .. "\n"); report:flush() end
function H.check(name, got, want)
    if got == want then H.log("ok   " .. name)
    else H.fails = H.fails + 1; H.log(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
function H.shot(name) UIManager:forceRePaint(); Device.screen:shot(dir .. "/" .. name .. ".png") end
function H.find(widget_name)
    for i = #UIManager._window_stack, 1, -1 do
        local w = UIManager._window_stack[i].widget
        if w and w.name == widget_name then return w end
    end
end
--- Close KOReader's first-run info popups (only present in the fresh test profile).
function H.dismiss_popups()
    for i = #UIManager._window_stack, 1, -1 do
        local w = UIManager._window_stack[i].widget
        if w and w.text and w.modal and not w.buttons and not w.name then UIManager:close(w) end
    end
end
function H.tap_square(screen, name)
    local b = screen.board
    local r = b:rectOf(Rules.parse_square(name))
    return b:onTapBoard(nil, { pos = { x = b.dimen.x + r.x + r.w / 2, y = b.dimen.y + r.y + r.h / 2 } })
end
function H.move(screen, from, to) H.tap_square(screen, from); H.tap_square(screen, to) end

local steps = {}
function H.step(delay, fn) steps[#steps + 1] = { delay, fn } end
local function run(i)
    local st = steps[i]
    if not st then
        local seen = {}
        for __, p in ipairs(H.global_problems) do
            if not seen[p] then seen[p] = true; H.fails = H.fails + 1; H.log("FAIL global variable: " .. p) end
        end
        H.log(H.fails == 0 and "ALL OK" or (H.fails .. " FAILURES"))
        report:close()
        UIManager:quit(H.fails == 0 and 0 or 1)
        return
    end
    UIManager:scheduleIn(st[1], function()
        local ok, err = xpcall(st[2], debug.traceback)
        if not ok then H.fails = H.fails + 1; H.log("ERROR in step " .. i .. ": " .. tostring(err)) end
        run(i + 1)
    end)
end
function H.run() run(1) end
return H
