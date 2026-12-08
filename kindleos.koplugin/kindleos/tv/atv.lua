-- The "Android TV Remote" protocol (version 2), as used by the Google TV remote app: pair once with a 6 character code
-- shown on the TV, then send buttons. It works on Android TV, Google TV and the Sony, TCL, Xiaomi and similar TVs built on them.
--
-- Written from the open-source references listed in README.md (androidtvremote2 and Google's pairing protocol code).
-- The message builders and readers at the top are plain Lua and tested without a network. The part below the line
-- needs KOReader's socket and ssl modules.
local Pb = require("kindleos.tv.pb")
local Der = require("kindleos.tv.der")

local Atv = {}

Atv.PAIR_PORT = 6467 -- where the TV listens for pairing
Atv.API_PORT = 6466 -- where it listens for buttons
Atv.CLIENT_NAME = "KindleOS" -- what the TV shows while pairing

-- RemoteKeyCode values from the protocol (Android's key codes). Only the ones the remote screen uses.
Atv.KEY = {
    HOME = 3, BACK = 4, UP = 19, DOWN = 20, LEFT = 21, RIGHT = 22, OK = 23,
    VOLUME_UP = 24, VOLUME_DOWN = 25, POWER = 26, MENU = 82, PLAY_PAUSE = 85, STOP = 86, NEXT = 87, PREVIOUS = 88,
    REWIND = 89, FAST_FORWARD = 90, MUTE = 164, INFO = 165, CHANNEL_UP = 166, CHANNEL_DOWN = 167, GUIDE = 172,
    SETTINGS = 176, TV_INPUT = 178, ENTER = 66, DELETE = 67, SPACE = 62,
}
--- The Android key for one typed character (letters, digits, space and a few marks), or nil when the TV has no key for it.
local PUNCT = { ["."] = 56, [","] = 55, ["-"] = 69, ["@"] = 77, ["/"] = 76, ["'"] = 75, [";"] = 74, ["="] = 70, ["+"] = 81, ["*"] = 17 }
function Atv.char_key(ch)
    if ch == " " then return 62 end
    local b = ch:lower():byte()
    if #ch ~= 1 or not b then return nil end
    if b >= 97 and b <= 122 then return 29 + (b - 97) end -- a..z
    if b >= 48 and b <= 57 then return 7 + (b - 48) end -- 0..9
    return PUNCT[ch]
end

Atv.DIRECTION_SHORT = 3 -- a normal press

-- features this client uses (bits of the "code1" number in the configuration messages): ping, key, power, volume, app link
Atv.FEATURES = 1 + 2 + 32 + 64 + 512

local ENCODING_HEX_6 = Pb.field_varint(1, 3) .. Pb.field_varint(2, 6) -- 6 hexadecimal characters
local ROLE_INPUT = 1

-- ---------------------------------------------------------------------------------------------
-- pairing messages ("OuterMessage")
-- ---------------------------------------------------------------------------------------------
local function outer(body)
    return Pb.field_varint(1, 2) .. Pb.field_varint(2, 200) .. body -- protocol version 2, status OK
end

function Atv.pairing_request(client_name)
    return outer(Pb.field_bytes(10, Pb.field_bytes(1, "atvremote") .. Pb.field_bytes(2, client_name or Atv.CLIENT_NAME)))
end

function Atv.pairing_options()
    return outer(Pb.field_bytes(20, Pb.field_bytes(1, ENCODING_HEX_6) .. Pb.field_varint(3, ROLE_INPUT)))
end

function Atv.pairing_configuration()
    return outer(Pb.field_bytes(30, Pb.field_bytes(1, ENCODING_HEX_6) .. Pb.field_varint(2, ROLE_INPUT)))
end

function Atv.pairing_secret(secret)
    return outer(Pb.field_bytes(40, Pb.field_bytes(1, secret)))
end

--- What a pairing message from the TV is: "request_ack", "options", "configuration_ack", "secret_ack", or "unknown";
--- nil and a reason when it is not understood; the second result is the TV's status (200 means fine).
function Atv.read_pairing(bytes)
    local fields, err = Pb.decode(bytes)
    if not fields then return nil, err end
    local status = Pb.get(fields, 2)
    if status ~= 200 then return "error", status end
    if Pb.get(fields, 11) then return "request_ack", status end
    if Pb.get(fields, 20) then return "options", status end
    if Pb.get(fields, 31) then return "configuration_ack", status end
    if Pb.get(fields, 41) then return "secret_ack", status end
    return "unknown", status
end

--- The six characters on the TV: two hex digits that are the first byte of the secret, and four that are part of it.
--- Returns the 32 byte secret, or nil and a message when the characters are not a valid code.
function Atv.pairing_secret_for(code, client_cert_pem, server_cert_der, sha256)
    if type(code) ~= "string" then return nil, "Type the 6 characters shown on the TV." end
    code = code:gsub("%s+", ""):upper()
    if not code:match("^%x%x%x%x%x%x$") then return nil, "The code has 6 characters: the digits 0-9 and the letters A-F." end
    local cn, ce = Der.rsa_public_from_pem(client_cert_pem or "")
    if not cn then return nil, "This Kindle's TV certificate is not usable: " .. tostring(ce) end
    local sn, se = Der.rsa_public(server_cert_der or "")
    if not sn then return nil, "The TV sent a certificate I cannot read: " .. tostring(se) end
    local tail = code:sub(3):gsub("%x%x", function(x) return string.char(tonumber(x, 16)) end)
    local secret = sha256(cn .. ce .. sn .. se .. tail)
    if secret:byte(1) ~= tonumber(code:sub(1, 2), 16) then
        return nil, "That code does not match. Check the characters on the TV and try again."
    end
    return secret
end

-- ---------------------------------------------------------------------------------------------
-- remote messages ("RemoteMessage")
-- ---------------------------------------------------------------------------------------------
function Atv.key_message(key_code, direction)
    return Pb.field_bytes(10, Pb.field_varint(1, key_code) .. Pb.field_varint(2, direction or Atv.DIRECTION_SHORT))
end

function Atv.configure_reply(features)
    local info = Pb.field_varint(3, 1) .. Pb.field_bytes(4, "1") .. Pb.field_bytes(5, "atvremote") .. Pb.field_bytes(6, "1.0.0")
    return Pb.field_bytes(1, Pb.field_varint(1, features) .. Pb.field_bytes(2, info))
end

function Atv.set_active_reply(features)
    return Pb.field_bytes(2, Pb.field_varint(1, features))
end

function Atv.ping_reply(value)
    return Pb.field_bytes(9, value and value ~= 0 and Pb.field_varint(1, value) or "")
end

--- What a message from the TV is: a table { kind = "configure" | "set_active" | "ping" | "start" | "error" | "volume" | "other", ... }.
--- configure has .features; ping has .value; start has .started. nil and a reason when it is not a well formed message.
function Atv.read_remote(bytes)
    local fields, err = Pb.decode(bytes)
    if not fields then return nil, err end
    local function inner(num)
        local v, wire = Pb.get(fields, num)
        if v == nil or wire ~= 2 then return nil end
        return Pb.decode(v) or {}
    end
    local conf = inner(1)
    if conf then return { kind = "configure", features = Pb.get(conf, 1) or 0 } end
    if inner(2) then return { kind = "set_active" } end
    if inner(3) then return { kind = "error" } end
    local ping = inner(8)
    if ping then return { kind = "ping", value = Pb.get(ping, 1) or 0 } end
    local start = inner(40)
    if start then return { kind = "start", started = (Pb.get(start, 1) or 0) ~= 0 } end
    if inner(50) then return { kind = "volume" } end
    return { kind = "other" }
end

--- Is this a plain private-network address ("192.168.1.50", "10.0.0.7", "172.16.4.2")? Only those are accepted for the TV.
function Atv.is_home_address(text)
    if type(text) ~= "string" then return false end
    local a, b, c, d = text:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
    if not a then return false end
    a, b, c, d = tonumber(a), tonumber(b), tonumber(c), tonumber(d)
    if a > 255 or b > 255 or c > 255 or d > 255 then return false end
    if text:find("%f[%d]0%d") then return false end -- no leading zeros: "192.168.01.5" is ambiguous
    return a == 10 or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168)
end

-- ---------------------------------------------------------------------------------------------
-- the network (needs KOReader's socket and ssl)
-- ---------------------------------------------------------------------------------------------
local Conn = {}
Conn.__index = Conn

local function now()
    return require("socket").gettime()
end

--- Open a secure connection that presents our certificate. The TV's own certificate is self made, so it cannot be
--- checked against anything; what protects us is that this only ever talks to the address you typed, on your home network.
function Atv.connect(host, port, certfile, keyfile, timeout)
    local socket, ssl = require("socket"), require("ssl")
    local tcp = socket.tcp()
    tcp:settimeout(timeout or 5)
    local ok, err = tcp:connect(host, port)
    if not ok then tcp:close(); return nil, "Could not reach the TV (" .. tostring(err) .. "). Is it on, on the same Wi-Fi, and is the address right?" end
    local c, werr = ssl.wrap(tcp, { mode = "client", protocol = "any", verify = "none", options = "all", key = keyfile, certificate = certfile })
    if not c then tcp:close(); return nil, "Secure connection failed (" .. tostring(werr) .. ")" end
    c:settimeout(timeout or 5)
    local hok, herr = c:dohandshake()
    if not hok then c:close(); return nil, "The TV refused the secure connection (" .. tostring(herr) .. ")" end
    return setmetatable({ c = c, buffer = "", open = true }, Conn)
end

--- SHA-256 as 32 raw bytes (KOReader's own hash code returns hex text).
function Atv.sha256(data)
    local hexed = require("ffi/sha2").sha256(data)
    return (hexed:gsub("%x%x", function(x) return string.char(tonumber(x, 16)) end))
end

--- The TV's certificate as DER bytes (needed for the pairing code check).
function Conn:server_certificate_der()
    local cert = self.c:getpeercertificate()
    return cert and Der.pem_to_der(cert:pem()) or nil
end

--- Wait up to `timeout` seconds (0 = just look) for one whole message. Returns the bytes, or nil and "timeout" / "closed" / a reason.
function Conn:read(timeout)
    local deadline = now() + (timeout or 0)
    while true do
        local msg, rest, why = Pb.take_frame(self.buffer)
        if why then self:close(); return nil, why end
        if msg then self.buffer = rest; return msg end
        -- receive(n) waits for n bytes, so read in short slices and take whatever has arrived
        local left = deadline - now()
        self.c:settimeout(math.min(0.05, left > 0 and left or 0))
        local chunk, err, partial = self.c:receive(4096)
        chunk = chunk or partial
        if chunk and #chunk > 0 then
            self.buffer = self.buffer .. chunk
        elseif err == "closed" then
            self.open = false
            return nil, "closed"
        elseif err ~= "timeout" and err ~= "wantread" and err ~= "wantwrite" then
            self.open = false
            return nil, tostring(err)
        end
        if (not chunk or #chunk == 0) and deadline - now() <= 0 then return nil, "timeout" end
    end
end

--- Send one message (it gets its length put in front).
function Conn:write(message)
    self.c:settimeout(5)
    local sent, err = self.c:send(Pb.frame(message))
    if not sent then self.open = false; return nil, tostring(err) end
    return true
end

function Conn:close()
    self.open = false
    pcall(function() self.c:close() end)
end

-- ---- pairing ----
--- Step one: connect and get the TV to show its code. Returns a pairing session, or nil and a message.
function Atv.pair_start(host, certfile, keyfile, opts)
    opts = opts or {}
    local conn, err = Atv.connect(host, opts.pair_port or Atv.PAIR_PORT, certfile, keyfile, opts.timeout)
    if not conn then return nil, err end
    local function fail(msg) conn:close(); return nil, msg end
    local ok, werr = conn:write(Atv.pairing_request(opts.client_name))
    if not ok then return fail("Lost the TV while pairing (" .. tostring(werr) .. ")") end
    local deadline = now() + (opts.timeout or 8)
    while true do
        local bytes, rerr = conn:read(math.max(0, deadline - now()))
        if not bytes then
            return fail(rerr == "timeout" and "The TV did not answer while pairing." or "Lost the TV while pairing (" .. tostring(rerr) .. ")")
        end
        local kind, status = Atv.read_pairing(bytes)
        if kind == "request_ack" then
            conn:write(Atv.pairing_options())
        elseif kind == "options" then
            conn:write(Atv.pairing_configuration())
        elseif kind == "configuration_ack" then
            local der = conn:server_certificate_der()
            if not der then return fail("The TV did not show a certificate.") end
            return { conn = conn, server_der = der }
        elseif kind == "error" then
            return fail("The TV refused to pair (status " .. tostring(status) .. ").")
        elseif not kind then
            return fail("The TV sent something I did not understand while pairing.")
        end
    end
end

--- Step two: give it the code from the TV. Returns true, or nil and a message. The session is closed afterwards, except
--- when the code itself was wrong (third result "code"): then the same session can be tried again with another code.
function Atv.pair_finish(session, code, certfile, sha256, opts)
    opts = opts or {}
    local f = io.open(certfile, "rb")
    local pem = f and f:read("*a")
    if f then f:close() end
    local secret, why = Atv.pairing_secret_for(code, pem, session.server_der, sha256)
    if not secret then return nil, why, "code" end -- the session stays open so the code can be typed again
    local conn = session.conn
    local ok, werr = conn:write(Atv.pairing_secret(secret))
    if not ok then conn:close(); return nil, "Lost the TV while pairing (" .. tostring(werr) .. ")" end
    local deadline = now() + (opts.timeout or 8)
    while true do
        local bytes, rerr = conn:read(math.max(0, deadline - now()))
        if not bytes then
            conn:close()
            return nil, rerr == "timeout" and "The TV did not confirm the pairing." or "Lost the TV while pairing (" .. tostring(rerr) .. ")"
        end
        local kind = Atv.read_pairing(bytes)
        if kind == "secret_ack" then conn:close(); return true end
        if kind == "error" or not kind then conn:close(); return nil, "The TV did not accept the code." end
    end
end

--- Give up on a pairing session.
function Atv.pair_cancel(session) if session and session.conn then session.conn:close() end end

-- ---- the remote ----
local Remote = {}
Remote.__index = Remote

--- Connect and wait until the TV says it is ready for buttons. Returns a remote, or nil and a message.
function Atv.open_remote(host, certfile, keyfile, opts)
    opts = opts or {}
    local conn, err = Atv.connect(host, opts.api_port or Atv.API_PORT, certfile, keyfile, opts.timeout)
    if not conn then return nil, err end
    local remote = setmetatable({ conn = conn, features = 0 }, Remote)
    local deadline = now() + (opts.timeout or 8)
    while not remote.ready do
        local ok, rerr = remote:pump(math.max(0, deadline - now()))
        if not ok then
            conn:close()
            if rerr == "timeout" then return nil, "The TV did not get ready. Is it switched on?" end
            if rerr == "error" then return nil, "The TV turned this Kindle down. Pair it again (Change TV)." end
            return nil, "The TV closed the connection. If you never paired this Kindle, pair it first."
        end
    end
    return remote
end

--- Handle messages from the TV for up to `timeout` seconds (0 = only what is waiting). Returns true, or nil and
--- "timeout" (nothing came, fine) / "closed" / "error".
function Remote:pump(timeout)
    local bytes, err = self.conn:read(timeout)
    if not bytes then return nil, err end
    local m = Atv.read_remote(bytes)
    if not m then return true end
    if m.kind == "configure" then
        local bit = require("bit")
        self.features = bit.band(Atv.FEATURES, m.features)
        self.conn:write(Atv.configure_reply(self.features))
    elseif m.kind == "set_active" then
        self.conn:write(Atv.set_active_reply(self.features))
    elseif m.kind == "ping" then
        self.conn:write(Atv.ping_reply(m.value))
    elseif m.kind == "start" then
        self.ready = true
        self.is_on = m.started
    elseif m.kind == "error" then
        return nil, "error"
    end
    return true
end

--- Answer anything the TV has sent (pings, mostly). Call it about once a second while the remote is open.
--- Returns true, or nil when the connection is gone.
function Remote:poll()
    for __ = 1, 20 do
        local ok, err = self:pump(0)
        if not ok then
            if err == "timeout" then return true end
            return nil, err
        end
    end
    return true
end

function Remote:send_key(code, direction)
    if not self.conn.open then return nil, "closed" end
    local ok, err = self.conn:write(Atv.key_message(code, direction))
    if not ok then return nil, err end
    return true
end

--- Type text on the TV by pressing the keys one after another (a search box on the TV must be selected).
--- Returns the number sent and the number of characters skipped (letters the TV has no key for, like Arabic), or nil and a reason.
function Remote:send_text(text)
    local sent, skipped = 0, 0
    for ch in tostring(text):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local code = Atv.char_key(ch)
        if code then
            local ok, err = self:send_key(code)
            if not ok then return nil, err end
            sent = sent + 1
        else
            skipped = skipped + 1
        end
    end
    return sent, skipped
end

function Remote:alive() return self.conn.open end
function Remote:close() self.conn:close() end

return Atv
