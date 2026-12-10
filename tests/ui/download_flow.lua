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
    -- the website lists direct addresses at its storage (one per stored piece): fetched from there, without the login
    local base = "http://127.0.0.1:18203"
    local function pieces(list) local f = item(); f.direct = list; return f end
    local three = { { url = base .. "/piece/0?t=1", size = 1000000 }, { url = base .. "/piece/1?t=1", size = 1000000 },
                    { url = base .. "/piece/2?t=1", size = 1000000 } }
    local dest5 = dir .. "/e.epub"
    ok, err = Sync.download(cfg(18203), pieces(three), dest5)
    H.check("a file in three stored pieces, one cut short, arrives whole (" .. tostring(err) .. ")", ok, true)
    H.check("its size is right", size(dest5), 3000000)
    H.check("no temporary files are left", lfs.attributes(dest5 .. ".part") == nil and lfs.attributes(dest5 .. ".chunk") == nil, true)
    -- an address that stopped working: the rest comes through the website
    local dest6 = dir .. "/f.epub"
    ok, err = Sync.download(cfg(18203), pieces({ three[1], { url = base .. "/bad", size = 1000000 }, three[3] }), dest6)
    H.check("an expired address falls back to the website (" .. tostring(err) .. ")", ok, true)
    H.check("and the file is whole", size(dest6), 3000000)
    -- a list that does not add up, or that points at a plain-http address for an https website, is not used at all
    local dest7 = dir .. "/g.epub"
    ok, err = Sync.download(cfg(18203), pieces({ three[1], three[2] }), dest7)
    H.check("a list that does not add up is ignored (" .. tostring(err) .. ")", ok, true)
    local log = io.open(os.getenv("KINDLEOS_PIECES_LOG"), "rb"); local said = log and log:read("*a") or ""; if log then log:close() end
    H.check("the login was never sent to a direct address", said:match("LOGIN SENT TO /piece") or said:match("LOGIN SENT TO /bad"), nil)
    H.check("but the website's own address still gets it", said:match("LOGIN SENT TO /api/files") ~= nil, true)
    -- the same where shortening a file does not work (the older, slower way: a temporary file and a copy)
    Sync._force_copy_mode(true)
    local dest8 = dir .. "/h.epub"
    ok, err = Sync.download(cfg(18203), pieces(three), dest8)
    H.check("copy mode: pieces arrive whole (" .. tostring(err) .. ")", ok, true)
    local dest9 = dir .. "/i.epub"
    ok, err = Sync.download(cfg(18202), item(), dest9)
    H.check("copy mode: a website without ranges works (" .. tostring(err) .. ")", ok, true)
    Sync._force_copy_mode(false)
    H.check("the step size is put back after downloading", require("socket").BLOCKSIZE, 2048)
end)
H.run()
