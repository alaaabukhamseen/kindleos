-- The last KindleOS error, for the website: so it can be fixed without SSH. KOReader writes its errors to crash.log.
-- Only an error whose lines name KindleOS is sent, only those lines, and book names are cut out.
local DataStorage = require("datastorage")

local Crash = {}
Crash.MAX = 3000

local function scrub(s)
    s = s:gsub("(KindleOS Library/)[^\n'\"]*", "%1...")
    s = s:gsub("(/mnt/us/documents/)[^\n'\"]*", "%1...")
    return s
end

--- The newest traceback in `log` that mentions KindleOS, or nil.
function Crash.find(log)
    local lines, found = {}, nil
    for line in (log .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
    for i, line in ipairs(lines) do
        if line:find("stack traceback:", 1, true) then
            local block = { lines[i - 1] or "", line }
            local j = i + 1
            while lines[j] and lines[j]:match("^%s") do block[#block + 1] = lines[j]; j = j + 1 end
            local text = table.concat(block, "\n")
            if text:find("kindleos", 1, true) then found = text end
        end
    end
    return found and scrub(found):sub(1, Crash.MAX) or nil
end

function Crash.latest(path)
    local h = io.open(path or (DataStorage:getDataDir() .. "/crash.log"), "rb")
    if not h then return nil end
    local size = h:seek("end") or 0
    h:seek("set", math.max(0, size - 200 * 1024))
    local log = h:read("*a") or ""
    h:close()
    return Crash.find(log)
end

return Crash
