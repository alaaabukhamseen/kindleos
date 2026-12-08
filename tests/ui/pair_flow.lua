-- Runs inside headless KOReader against a real open (no password) website: show a code, claim it on the website
-- like a browser would, get the key, sync a file, and see the website delete its copy.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local Sync = require("kindleos.sync")
local Pair = require("kindleos.pair")
local UI = require("kindleos.sync_ui")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")

local site = os.getenv("KINDLEOS_OPEN_SITE")
local data = os.getenv("KINDLEOS_OPEN_DATA")
local function sh(cmd) local p = io.popen(cmd); local t = p:read("*a"); p:close(); return t end
local function exists(path) return lfs.attributes(path, "mode") ~= nil end
local home = os.getenv("KO_HOME") .. "/kindle_home"
lfs.mkdir(home)
G_reader_settings:saveSetting("home_dir", home)

local cookie, session, linked

H.step(0.5, function()
    H.dismiss_popups()
    H.check("not connected yet", Sync.is_configured(), false)
    -- a website that does not do pairing (nothing listens there) gives a plain message
    local s, err = Pair.start("http://127.0.0.1:1")
    H.check("an unreachable website is explained", s == nil and err ~= nil, true)
    -- the visitor opens the website in a browser and gets a private space
    local headers = sh("curl -s -D - -o /dev/null " .. site .. "/")
    cookie = headers:match("[Ss]et%-[Cc]ookie: (kos_space=[^;]+)")
    H.check("the visitor got a space cookie", cookie ~= nil, true)
    session = UI.pair_with(site, { interval = 0.5, after = function() linked = true end })
    H.check("the Kindle shows a code", session ~= nil and #session.code == 8, true)
end)
H.step(0.3, function()
    H.shot("pair_code")
    -- a wrong code on the website is refused
    local bad = sh(string.format("curl -s -o /dev/null -w '%%{http_code}' -X POST -H 'Cookie: %s' -H 'Content-Type: application/json' %s/api/pair/claim -d '{\"code\":\"ZZZZ2222\"}'", cookie, site))
    H.check("a wrong code is refused", bad, "404")
    local ok = sh(string.format("curl -s -o /dev/null -w '%%{http_code}' -X POST -H 'Cookie: %s' -H 'Content-Type: application/json' %s/api/pair/claim -d '{\"code\":\"%s\"}'", cookie, site, session.code))
    H.check("the right code is accepted", ok, "200")
end)
H.step(2.0, function()
    H.check("the Kindle picked up its key and is linked", linked, true)
    H.check("connected", Sync.is_configured(), true)
    H.check("the key is 64 hex letters", #Sync.config().password, 64)
    -- the website owner adds a book and a wallpaper (needs a linked Kindle, which now exists)
    local function up(shelf, name, text)
        local tmp = os.tmpname(); local f = io.open(tmp, "wb"); f:write(text); f:close()
        local code = sh(string.format("curl -s -o /dev/null -w '%%{http_code}' -X POST -H 'Cookie: %s' --data-binary @%s '%s/api/upload?dev=1&path=%s%%2F%s'", cookie, tmp, site, shelf, name))
        os.remove(tmp)
        return code
    end
    H.check("a book is added on the website", up("books", "Dune.epub", "epub-bytes"), "200")
    H.check("a wallpaper is added", up("wallpapers", "night.png", "png-bytes"), "200")
    local r = Sync.run()
    H.check("sync works with the key", r.error, nil)
    H.check("the book arrived", #r.downloaded >= 1, true)
    H.check("the Kindle reports what it has", #r.received >= 1, true)
end)
H.step(0.8, function()
    local space = cookie:match("kos_space=(s%x+)%.")
    H.check("the website deleted its copy of the book", exists(data .. "/spaces/" .. space .. "/books/Dune.epub"), false)
    H.check("and of the wallpaper", exists(data .. "/spaces/" .. space .. "/wallpapers/night.png"), false)
    H.check("the Kindle still has the book", exists(Sync.library_dir() .. "/Books/Dune.epub"), true)
    H.check("a second sync has nothing to do", #Sync.run().downloaded, 0)
    H.check("a wrong key is refused", (function() Sync.set_credentials(site, string.rep("0", 64)); return Sync.run().error ~= nil end)(), true)
end)
-- The website was switched to the no-password mode while the Kindle still holds an old password: pressing Sync must
-- offer the code by itself, and linking again must make syncing work.
H.step(0.3, function()
    Sync.set_credentials(site, "old-password-from-before")
    H.check("the old password is refused and marked as refused", Sync.run().refused, true)
    UI._pair_session = nil
    UI.run({})
end)
H.step(1.0, function()
    H.shot("pair_repair")
    H.check("a code is shown without the user asking", UI._pair_session ~= nil and #UI._pair_session.code == 8, true)
    local ok = sh(string.format("curl -s -o /dev/null -w '%%{http_code}' -X POST -H 'Cookie: %s' -H 'Content-Type: application/json' %s/api/pair/claim -d '{\"code\":\"%s\"}'", cookie, site, UI._pair_session.code))
    H.check("typing it on the website works", ok, "200")
end)
H.step(5.0, function()
    H.check("the Kindle has a new key", #Sync.config().password, 64)
    H.check("and syncing works again", Sync.run().error, nil)
end)
H.run()
