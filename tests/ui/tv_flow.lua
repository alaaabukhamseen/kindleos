-- Runs inside headless KOReader. The TV remote protocol against a pretend TV (tests/fake_tv.py, written separately from
-- the Kindle code): pairing with the code, then buttons, pings, and a TV that refuses an unpaired Kindle.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local Atv = require("kindleos.tv.atv")

local dir = os.getenv("KINDLEOS_TV_DIR")
if os.getenv("KINDLEOS_TV_SKIP") == "1" then
    H.step(0.2, function() H.log("skipped: needs openssl and python3 with the cryptography package") end)
    H.run()
    return
end
local pair_port, api_port = tonumber(os.getenv("KINDLEOS_TV_PAIR_PORT")), tonumber(os.getenv("KINDLEOS_TV_API_PORT"))
local cert, key = dir .. "/cli.pem", dir .. "/cli.key"
local opts = { pair_port = pair_port, api_port = api_port, timeout = 5 }

local function log_text()
    local f = io.open(dir .. "/tv.log", "r")
    if not f then return "" end
    local t = f:read("*a"); f:close(); return t
end
local function has(part) return log_text():find(part, 1, true) ~= nil end

local session, remote

H.step(0.3, function()
    local r, err = Atv.open_remote("127.0.0.1", cert, key, opts)
    H.check("an unpaired Kindle gets no remote", r, nil)
    H.check("and is told what to do", type(err) == "string" and err:find("pair") ~= nil, true)
    H.check("the TV refused it", has("REFUSED"), true)
end)
H.step(0.5, function()
    local err
    session, err = Atv.pair_start("127.0.0.1", cert, key, opts)
    H.check("pairing starts (" .. tostring(err) .. ")", session ~= nil, true)
end)
H.step(0.4, function()
    H.check("the TV saw the client name", has("PAIRING client=KindleOS"), true)
    H.check("the TV is showing a code", log_text():match("CODE=(%x%x%x%x%x%x)") ~= nil, true)
    local code = log_text():match("CODE=(%x%x%x%x%x%x)")
    -- a code with the right shape but the wrong first byte is caught on the Kindle, before anything is sent
    local wrong = string.format("%02X", (tonumber(code:sub(1, 2), 16) + 1) % 256) .. code:sub(3)
    local ok, why, kind = Atv.pair_finish(session, wrong, cert, Atv.sha256, opts)
    H.check("a wrong code is refused", ok, nil)
    H.check("with a clear message", why and why:find("does not match") ~= nil, true)
    H.check("and the same session can try again", kind, "code")
    H.check("nothing was sent to the TV for it", has("BAD_SECRET"), false)
    local done, err = Atv.pair_finish(session, code:lower(), cert, Atv.sha256, opts)
    H.check("the right code pairs (" .. tostring(err) .. ")", done, true)
end)
H.step(0.4, function()
    H.check("the TV says paired", has("PAIRED"), true)
    local err
    remote, err = Atv.open_remote("127.0.0.1", cert, key, opts)
    H.check("the remote opens after pairing (" .. tostring(err) .. ")", remote ~= nil, true)
    H.check("it is ready", remote and remote.ready, true)
    H.check("it agreed on the features both sides have", remote and remote.features, 611)
end)
H.step(0.4, function()
    H.check("the TV got our configuration", has("CONFIGURE features=611"), true)
    H.check("and our set-active", has("ACTIVE 611"), true)
    H.check("then started", has("STARTED"), true)
    H.check("the volume message did not upset us", remote:alive(), true)
    H.check("send up", remote:send_key(Atv.KEY.UP), true)
    H.check("send volume up", remote:send_key(Atv.KEY.VOLUME_UP), true)
    H.check("send mute (key above 127)", remote:send_key(Atv.KEY.MUTE), true)
    H.check("polling answers the TV's ping", remote:poll(), true)
end)
H.step(0.5, function()
    H.check("the TV got UP as a short press", has("KEY 19 3"), true)
    H.check("the TV got VOLUME_UP", has("KEY 24 3"), true)
    H.check("the TV got MUTE", has("KEY 164 3"), true)
    H.check("the TV got our ping answer", has("PONG 7"), true)
    H.check("nothing unexpected reached the TV", has("OTHER"), false)
    H.check("no errors on the TV side", has("ERROR"), false)
    remote:close()
    H.check("closed means not alive", remote:alive(), false)
    H.check("sending after closing fails cleanly", remote:send_key(Atv.KEY.UP), nil)
end)
H.step(0.4, function()
    H.check("the TV saw us leave", has("CLOSED remote"), true)
    -- a TV that is not there
    local r, err = Atv.open_remote("127.0.0.1", cert, key, { api_port = 1, pair_port = 1, timeout = 2 })
    H.check("a TV that is off gives a plain message", r == nil and err:find("Could not reach the TV") ~= nil, true)
end)
-- the screen itself, with the same pretend TV (this Kindle is already paired with it)
local Config = require("kindleos.tv.config")
local UIManager = require("ui/uimanager")
local screen, before_up, held_up, held_n, kb
H.step(0.4, function()
    H.check("the clean address rule accepts a home address", Config.clean_host(" 192.168.1.50 "), "192.168.1.50")
    H.check("and rejects an outside one", Config.clean_host("8.8.8.8"), nil)
    local function copy(from, to) local i = io.open(from, "rb"); local d = i:read("*a"); i:close(); local o = io.open(to, "wb"); o:write(d); o:close() end
    copy(cert, Config.cert_path()); copy(key, Config.key_path())
    H.check("the certificate is found", Config.have_certificate(), true)
    Config.forget()
    local RS = require("kindleos.tv.remote_screen")
    screen = RS.open()
    screen.opts = opts
    H.check("not set up: only Set up TV and Close", Config.paired(), false)
    Config.save("127.0.0.1", true)
    screen:build()
    UIManager:setDirty(screen, "ui")
end)
H.step(0.4, function()
    H.dismiss_popups()
    H.shot("tv_remote")
    screen:press(Atv.KEY.DOWN)
    H.check("the screen is connected", screen.remote ~= nil and screen.remote:alive(), true)
end)
H.step(1.6, function()
    H.check("the TV got DOWN from the screen", has("KEY 20 3"), true)
    H.check("the screen answers pings by itself", has("PONG"), true)
    -- hold to repeat: a held arrow keeps sending, and stops when released
    local up
    for __, b in ipairs(screen.buttons) do if b.label == "▲" then up = b end end
    H.check("the up arrow is a repeating button", up and up.repeatable, true)
    local function count(code) local n = 0; for _ in log_text():gmatch("KEY " .. code .. " 3") do n = n + 1 end; return n end
    before_up = count(19)
    up:onHold()
end)
H.step(1.0, function()
    local up
    for __, b in ipairs(screen.buttons) do if b.label == "▲" then up = b end end
    up:onHoldRelease()
    held_up = count_after or nil
    local n = 0; for _ in log_text():gmatch("KEY 19 3") do n = n + 1 end
    H.check("holding sent it several times", n - before_up >= 3, true)
    held_n = n
end)
H.step(0.8, function()
    local n = 0; for _ in log_text():gmatch("KEY 19 3") do n = n + 1 end
    H.check("and it stopped after release", n, held_n)
    -- the live keyboard sends each key at once
    -- the keyboard fills the whole screen with one full flash (it used to show only the corner around the button)
    local fulls = 0
    local real_dirty = UIManager.setDirty
    UIManager.setDirty = function(self, w, mode, ...) if w == "all" and mode == "full" then fulls = fulls + 1 end return real_dirty(self, w, mode, ...) end
    local Repaint = require("kindleos.repaint")
    local real_full = Repaint.full
    Repaint.full = function(delay) fulls = fulls + 1 end
    local KB = require("kindleos.tv.keyboard_screen").open(screen)
    Repaint.full = real_full
    UIManager.setDirty = real_dirty
    H.check("opening the TV keyboard asks for a full-screen flash", fulls >= 1, true)
    kb = KB
    KB:type("q"); KB:type(" "); KB:delete(); KB:enter()
end)
H.step(0.6, function()
    H.check("keyboard q", has("KEY 45 3"), true)
    H.check("keyboard space", has("KEY 62 3"), true)
    H.check("keyboard delete", has("KEY 67 3"), true)
    H.check("keyboard enter", has("KEY 66 3"), true)
    H.check("the echo cleared after enter", kb.typed, "")
    H.dismiss_popups()
    H.shot("tv_keyboard")
    kb:onClose()
    screen:onClose()
    screen:onClose()
    H.check("closing leaves the TV", screen.remote, nil)
    Config.forget()
end)
H.run()
