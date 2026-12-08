-- Smart home (Home Assistant) for the Kindle: list your lights, switches, scenes and sensors, and tap to switch them.
-- The Kindle talks straight to Home Assistant on your home network with a "long-lived access token". Use the token of a
-- NON-admin Home Assistant user: the token is kept on the Kindle in plain text, so it must not be able to change settings.
local DataStorage = require("datastorage")
local JSON = require("json")
local LuaSettings = require("luasettings")
local socket = require("socket")

local HA = {}

local function store() return LuaSettings:open(DataStorage:getSettingsDir() .. "/kindleos_ha.lua") end

-- what is shown, in this order. kind: toggle (tap to switch), press (tap to run), read (just shows a value)
HA.DOMAINS = {
    { domain = "light", kind = "toggle", title = "Lights" },
    { domain = "switch", kind = "toggle", title = "Switches" },
    { domain = "fan", kind = "toggle", title = "Fans" },
    { domain = "cover", kind = "toggle", title = "Blinds and doors" },
    { domain = "lock", kind = "toggle", title = "Locks" },
    { domain = "input_boolean", kind = "toggle", title = "Helpers" },
    { domain = "scene", kind = "press", title = "Scenes" },
    { domain = "script", kind = "press", title = "Scripts" },
    { domain = "climate", kind = "read", title = "Climate" },
    { domain = "sensor", kind = "read", title = "Sensors" },
    { domain = "binary_sensor", kind = "read", title = "Sensors" },
}
local BY_DOMAIN = {}
for i, d in ipairs(HA.DOMAINS) do BY_DOMAIN[d.domain] = { kind = d.kind, order = i } end

local function is_private_v4(host)
    local a, b, c, d = host:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
    if not a then return false end
    a, b, c, d = tonumber(a), tonumber(b), tonumber(c), tonumber(d)
    if a > 255 or b > 255 or c > 255 or d > 255 then return false end
    return a == 127 or a == 10 or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168)
end

--- "192.168.1.5", "homeassistant.local:8123" or "http://192.168.1.5:8123" -> "http://host:port", or nil and a message.
--- Only home-network addresses are accepted: the token must never be sent over the internet in plain text.
function HA.clean_url(text)
    local s = tostring(text or ""):gsub("%s", ""):gsub("/+$", "")
    if s == "" then return nil, "Type your Home Assistant address, like 192.168.1.5." end
    s = s:gsub("^[Hh][Tt][Tt][Pp]://", "")
    if s:find("^[Hh][Tt][Tt][Pp][Ss]://") then return nil, "Use the plain home-network address (http), like 192.168.1.5:8123." end
    local host, port = s:match("^([%w%.%-]+):?(%d*)$")
    if not host then return nil, "That does not look like an address. Example: 192.168.1.5 or homeassistant.local" end
    local ok = is_private_v4(host) or host:lower():match("%.local$") ~= nil or host:lower() == "homeassistant"
    if not ok then return nil, "Only addresses on your home network work (like 192.168.1.5 or homeassistant.local)." end
    port = port ~= "" and tonumber(port) or 8123
    if port < 1 or port > 65535 then return nil, "The port must be between 1 and 65535." end
    return "http://" .. host:lower() .. ":" .. port
end

function HA.config()
    local s = store()
    local shown = s:readSetting("shown")
    return { url = s:readSetting("url"), token = s:readSetting("token"), shown = type(shown) == "table" and shown or {} }
end

function HA.is_configured()
    local c = HA.config()
    return type(c.url) == "string" and type(c.token) == "string" and #c.token >= 20
end

function HA.save_login(url_text, token)
    local url, err = HA.clean_url(url_text)
    if not url then return false, err end
    token = tostring(token or ""):gsub("%s", "")
    if #token < 20 or token:find("[^%w%-%._~]") then return false, "That does not look like a token. Create a long-lived access token in your Home Assistant profile." end
    local s = store()
    s:saveSetting("url", url)
    s:saveSetting("token", token)
    s:flush()
    pcall(function() os.execute("chmod 600 '" .. DataStorage:getSettingsDir() .. "/kindleos_ha.lua'") end)
    local back = store()
    if back:readSetting("url") ~= url or back:readSetting("token") ~= token then return false, "I could not save this on the Kindle." end
    return true
end

function HA.forget()
    local s = store()
    s:delSetting("url"); s:delSetting("token"); s:delSetting("shown")
    s:flush()
end

function HA.set_shown(list)
    local s = store()
    s:saveSetting("shown", list)
    s:flush()
end

-- ---- talking to Home Assistant ----
--- opts.timeout (seconds). Returns the decoded JSON (or true for an empty answer), or nil and a plain message.
function HA.request(method, path, body, opts)
    opts = opts or {}
    local cfg = HA.config()
    if not HA.is_configured() then return nil, "Not set up yet." end
    local http, ltn12, socketutil = require("socket.http"), require("ltn12"), require("socketutil")
    local chunks = {}
    local text = body and JSON.encode(body) or nil
    local req = {
        url = cfg.url .. path, method = method,
        headers = { Authorization = "Bearer " .. cfg.token, ["Accept-Encoding"] = "identity" },
        sink = ltn12.sink.table(chunks),
    }
    if text then
        req.headers["Content-Type"] = "application/json"
        req.headers["Content-Length"] = tostring(#text)
        req.source = ltn12.source.string(text)
    end
    socketutil:set_timeout(opts.timeout or 8, opts.timeout or 15)
    local ok, code = pcall(function() return socket.skip(1, http.request(req)) end)
    socketutil:reset_timeout()
    if not ok then code = "network error" end
    if code == 401 then return nil, "Home Assistant refused the token. Create a new long-lived access token and set it up again." end
    if type(code) ~= "number" then return nil, "Could not reach Home Assistant. Is Wi-Fi on, and is the address right?" end
    if code < 200 or code >= 300 then return nil, "Home Assistant answered with error " .. code .. "." end
    local data = table.concat(chunks)
    if data == "" then return true end
    local decoded_ok, decoded = pcall(JSON.decode, data)
    if not decoded_ok then return true end
    return decoded
end

--- One entity from Home Assistant's answer -> { id, name, domain, state, text, kind, order } or nil (not a kind we show).
function HA.entity(raw)
    if type(raw) ~= "table" or type(raw.entity_id) ~= "string" then return nil end
    local domain = raw.entity_id:match("^([%a_]+)%.")
    local def = domain and BY_DOMAIN[domain]
    if not def then return nil end
    local attrs = type(raw.attributes) == "table" and raw.attributes or {}
    local name = type(attrs.friendly_name) == "string" and attrs.friendly_name or raw.entity_id:gsub("^.-%.", ""):gsub("_", " ")
    local state = tostring(raw.state or "unknown")
    local text = state
    if def.kind == "read" then
        local unit = type(attrs.unit_of_measurement) == "string" and (" " .. attrs.unit_of_measurement) or ""
        text = state .. unit
        if domain == "climate" and tonumber(attrs.current_temperature) then text = string.format("%s, now %s°", state, tostring(attrs.current_temperature)) end
    elseif def.kind == "press" then
        text = domain == "scene" and "tap to start" or "tap to run"
    else
        text = state == "on" and "ON" or state == "off" and "off" or state
    end
    local on = state == "on" or state == "open" or state == "unlocked" or state == "opening"
    return { id = raw.entity_id, name = name, domain = domain, state = state, text = text, kind = def.kind, order = def.order, on = on }
end

--- All entities of the kinds above, sorted by kind then name. Returns a list, or nil and a message.
function HA.list()
    local data, err = HA.request("GET", "/api/states", nil, { timeout = 15 })
    if not data then return nil, err end
    if type(data) ~= "table" then return nil, "Home Assistant sent something unexpected." end
    local out = {}
    for _, raw in ipairs(data) do
        local e = HA.entity(raw)
        if e then out[#out + 1] = e end
        if #out >= 1500 then break end
    end
    table.sort(out, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.name:lower() < b.name:lower()
    end)
    return out
end

--- Switch or run one entity. Returns true, or nil and a message.
function HA.activate(e)
    if e.kind == "read" then return true end
    local service
    if e.kind == "press" then service = e.domain .. "/turn_on"
    elseif e.domain == "lock" then service = e.state == "locked" and "lock/unlock" or "lock/lock"
    elseif e.domain == "cover" then service = "cover/toggle"
    else service = "homeassistant/toggle" end
    local ok, err = HA.request("POST", "/api/services/" .. service, { entity_id = e.id })
    if not ok then return nil, err end
    return true
end

--- Fresh state of one entity (after a tap). Returns the new entity or nil.
function HA.refresh(e)
    local data = HA.request("GET", "/api/states/" .. e.id)
    return type(data) == "table" and HA.entity(data) or nil
end

return HA
