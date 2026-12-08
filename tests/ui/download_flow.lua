-- Runs inside headless KOReader: a big download that gets cut short is finished from where it stopped,
-- an unfinished .part from an earlier sync is continued, and a website that ignores ranges still works.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local Sync = require("kindleos.sync")
local lfs = require("libs/libkoreader-lfs")
local sha = os.getenv("KINDLEOS_FLAKY_SHA")
local dir = os.getenv("KO_HOME") .. "/dl"
os.execute("mkdir -p '" .. dir .. "'")
local function size(p) return lfs.attributes(p, "size") end
local function cfg(port) return { server = "http://127.0.0.1:" .. port, password = "x" } end
local function item() return { shelf = "books", name = "big.epub", size = 3000000, sha256 = sha } end

H.step(0.3, function()
    H.dismiss_popups()
    local dest = dir .. "/a.epub"
    local ok, err = Sync.download(cfg(18201), item(), dest)
    H.check("a download cut twice still finishes (" .. tostring(err) .. ")", ok, true)
    H.check("the file is whole", size(dest), 3000000)
    H.check("no temporary files are left", lfs.attributes(dest .. ".part") == nil and lfs.attributes(dest .. ".chunk") == nil, true)
    -- a website that sends the whole file whatever is asked
    local dest2 = dir .. "/b.epub"
    ok, err = Sync.download(cfg(18202), item(), dest2)
    H.check("a website without ranges works (" .. tostring(err) .. ")", ok, true)
    H.check("and the file is whole", size(dest2), 3000000)
    -- an unfinished part from an earlier sync is continued (the fake server's 'cut' budget is used up, so it sends the rest)
    local dest3 = dir .. "/c.epub"
    local src = io.open(dest2, "rb"); local first = src:read(1000000); src:close()
    local part = io.open(dest3 .. ".part", "wb"); part:write(first); part:close()
    ok, err = Sync.download(cfg(18201), item(), dest3)
    H.check("an old .part is continued (" .. tostring(err) .. ")", ok, true)
    H.check("and the result is whole", size(dest3), 3000000)
    -- a damaged old .part is caught by the fingerprint and removed
    local dest4 = dir .. "/d.epub"
    local bad = io.open(dest4 .. ".part", "wb"); bad:write(string.rep("x", 500000)); bad:close()
    ok, err = Sync.download(cfg(18201), item(), dest4)
    H.check("a damaged .part is refused", ok, false)
    H.check("and removed", lfs.attributes(dest4 .. ".part") == nil and lfs.attributes(dest4) == nil, true)
end)
H.run()
