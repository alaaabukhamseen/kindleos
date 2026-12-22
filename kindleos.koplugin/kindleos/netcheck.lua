-- "Why can't I connect?": Wi-Fi, this Kindle's address, SSH and your website, each marked working or not.
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local C = {}

--- Is something listening on one of these ports? `text` is the contents of /proc/net/tcp (and tcp6).
function C.listening(text, ports)
    for port, state in text:gmatch(":(%x%x%x%x)%s+%x+:%x%x%x%x%s+(%x%x)") do
        if state == "0A" and ports[tonumber(port, 16)] then return tonumber(port, 16) end
    end
end

local function read(path)
    local h = io.open(path, "r")
    if not h then return "" end
    local t = h:read("*a") or ""
    h:close()
    return t
end

--- This Kindle's address on the local network, or nil. (Asking a UDP socket sends nothing.)
function C.address()
    local ip
    pcall(function()
        local udp = require("socket").udp()
        udp:setpeername("192.0.2.1", 9)
        ip = udp:getsockname()
        udp:close()
    end)
    if ip and ip ~= "0.0.0.0" then return ip end
end

local function line(ok, text) return (ok and "✓  " or "✗  ") .. text end

--- The report as text. `facts` = { wifi, address, ssh_port, site } where site is nil (not set up), true or a message.
function C.report(f)
    local out = {
        line(f.wifi, f.wifi and _("Wi-Fi is on") or _("Wi-Fi is off. Turn it on in the panel at the top.")),
        line(f.address, f.address and string.format(_("This Kindle's address: %s"), f.address) or _("No address: not connected to a network.")),
        line(f.ssh_port, f.ssh_port and string.format(_("SSH is running (port %d)"), f.ssh_port) or _("SSH is not running. Turn on Wi-Fi SSH in Jobman.")),
    }
    if f.site == nil then out[#out + 1] = "–  " .. _("No website is set up.")
    else out[#out + 1] = line(f.site == true, f.site == true and _("Your website answers") or string.format(_("Website: %s"), f.site)) end
    if f.ssh_port and f.address then
        out[#out + 1] = "\n" .. _("From your computer, on the same Wi-Fi:") .. "\nssh" .. (f.ssh_port ~= 22 and (" -p " .. f.ssh_port) or "") .. " root@" .. f.address
        out[#out + 1] = _("If that gets no answer, wake the Kindle and check both are on the same network.")
    end
    return table.concat(out, "\n")
end

function C.gather()
    local f = {}
    pcall(function() f.wifi = require("ui/network/manager"):isWifiOn() and true or false end)
    f.address = C.address()
    f.ssh_port = C.listening(read("/proc/net/tcp") .. read("/proc/net/tcp6"), { [22] = true, [2222] = true })
    local Sync = require("kindleos.sync")
    if Sync.is_configured() then
        f.site = _("not checked (no network)")
        if f.address then
            local Net = require("kindleos.net")
            local cfg = Sync.config()
            local ok, code = pcall(Net.request, cfg, "GET", cfg.server .. "/api/sync/ping", { block = 8, total = 10 })
            f.site = ok and code == 200 and true or Net.describe(code)
        end
    end
    return f
end

function C.open()
    local v = require("ui/widget/textviewer"):new{ name = "kindleos_netcheck", title = _("Why can't I connect?"), text = C.report(C.gather()) }
    UIManager:show(v)
    return v
end

return C
