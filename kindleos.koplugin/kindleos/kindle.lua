-- The Kindle itself (outside KOReader): go back to the Kindle home screen, open the Kindle's own apps
-- (its Settings, Jobman...), and facts about the device.
--
-- KindleOS runs inside KOReader, so "going back to the Kindle" means closing KOReader the normal way (KOReader's
-- own Exit, which saves everything). Opening a Kindle app is asked of the Kindle's app manager a moment after
-- KOReader has closed, from a small helper that keeps running after KOReader is gone.
local Device = require("device")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local Kindle = {}

-- The Kindle's own Settings app (every setting a normal Kindle has).
Kindle.SETTINGS_APP = "app://com.lab126.booklet.settings"
local KPM = "/var/local/kmc/bin/kpm" -- the package manager that installed KOReader and Jobman

local function sh_quote(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
Kindle._sh_quote = sh_quote

--- Is this a real Kindle (not the computer the tests run on)?
function Kindle.is_kindle()
    return Device:isKindle() and lfs.attributes("/usr/bin/lipc-set-prop", "mode") == "file"
end

--- Run a shell command a few seconds from now, in a helper that outlives KOReader (KOReader is closing meanwhile).
function Kindle._later(command, seconds)
    local line = string.format("sleep %d; %s", seconds or 2, command)
    local helper = lfs.attributes("/usr/bin/setsid", "mode") and "setsid " or ""
    local full = helper .. "sh -c " .. sh_quote(line) .. " >/dev/null 2>&1 &"
    Kindle.last_command = full -- (for the tests)
    if Kindle.is_kindle() then os.execute(full) end
    return full
end

--- Close KOReader the normal way: the Kindle's home screen comes back. then_command: a shell command to run
--- a moment later (to open a Kindle app).
function Kindle.exit_to_kindle(then_command)
    pcall(function() require("kindleos.safe").fine() end) -- closing normally is not a crash
    if then_command then Kindle._later(then_command, 3) end
    Kindle.exiting = true
    if Kindle.on_exit_for_tests then return Kindle.on_exit_for_tests(then_command) end
    UIManager:broadcastEvent(require("ui/event"):new("Exit"))
    -- if KOReader is somehow still running two seconds later, quit directly
    UIManager:scheduleIn(2, function() UIManager:quit() end)
end

--- Open one of the Kindle's own apps (app://...): KOReader closes and the app opens.
function Kindle.open_app(app)
    if type(app) ~= "string" or not app:match("^app://[%w%._%-/]+$") then return false end
    Kindle.exit_to_kindle("lipc-set-prop com.lab126.appmgrd start " .. app)
    return true
end

--- How to open Jobman on this Kindle: { app = "app://..." } or { kpm = "name" }, or nil when it is not found.
--- Looks in the Kindle's app list and in KPM's package list (read only).
function Kindle.find_jobman(read, attributes)
    local launcher = "/mnt/us/documents/jobman.sh"
    if (attributes or lfs.attributes)(launcher, "mode") == "file" then
        return { script = launcher }
    end
    read = read or function(cmd)
        local p = io.popen(cmd .. " 2>/dev/null")
        if not p then return "" end
        local out = p:read("*a") or ""
        p:close()
        return out
    end
    local apps = read("grep -a -o -i 'app://[A-Za-z0-9._/-]*' /var/local/appreg.db | sort -u")
    for app in apps:gmatch("[^\n]+") do
        if app:lower():find("jobman", 1, true) then return { app = app } end
    end
    local list = read(KPM .. " list") -- (nothing when KPM is not there)
    for line in list:gmatch("[^\n]+") do
        local name = line:match("([%w%._%-]*[Jj][Oo][Bb][Mm][Aa][Nn][%w%._%-]*)")
        if name then return { kpm = name } end
    end
    return nil
end

--- Open Jobman (KOReader closes first). Returns false when Jobman was not found.
function Kindle.open_jobman()
    local how = Kindle.find_jobman()
    if not how then return false end
    if how.script then
        Kindle.exit_to_kindle("sh " .. sh_quote(how.script))
        return true
    end
    if how.app then return Kindle.open_app(how.app) end
    Kindle.exit_to_kindle(KPM .. " launch " .. sh_quote(how.kpm))
    return true
end

--- Restart the whole Kindle (after saving KOReader's settings).
function Kindle.reboot()
    pcall(function() G_reader_settings:flush() end)
    if Kindle.on_reboot_for_tests then return Kindle.on_reboot_for_tests() end
    if not Kindle.is_kindle() then return false end
    os.execute("sync; (sleep 1; reboot) >/dev/null 2>&1 &")
    return true
end

--- A few facts for the "About this Kindle" screen (anything unknown is left out).
function Kindle.info()
    local out = {}
    local function file_line(path)
        local f = io.open(path, "r")
        if not f then return nil end
        local s = f:read("*l")
        f:close()
        return s and s:gsub("%s+$", "")
    end
    out.kindleos = require("kindleos.version")
    pcall(function() out.koreader = require("version"):getShortVersion() end)
    out.firmware = file_line("/etc/prettyversion.txt")
    pcall(function() out.model = Device.model end)
    pcall(function()
        local powerd = Device:getPowerDevice()
        out.battery = powerd:getCapacity()
        out.charging = powerd:isCharging()
    end)
    pcall(function()
        local util = require("util")
        local home = G_reader_settings:readSetting("home_dir") or Device.home_dir or "/mnt/us"
        local u = util.diskUsage(home)
        out.free, out.total = u.available, u.total
    end)
    return out
end

function Kindle.log(...) logger.info("KindleOS kindle:", ...) end

return Kindle
