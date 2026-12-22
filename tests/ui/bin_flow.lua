-- The bin, the storage cleaner and the connection check.
local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local DocSettings = require("docsettings")
local Sync = require("kindleos.sync")
local BookFile = require("kindleos.bookfile")
local Bin = require("kindleos.bin")
local Storage = require("kindleos.storage_ui")
local Net = require("kindleos.netcheck")

local home_dir = os.getenv("KO_HOME") .. "/kindle_home"
lfs.mkdir(home_dir)
G_reader_settings:saveSetting("home_dir", home_dir)
local books = Sync.library_dir() .. "/Books"
os.execute("mkdir -p '" .. books .. "'")
local function write(p, t) local f = assert(io.open(p, "wb")); f:write(t); f:close() end
local function there(p) return lfs.attributes(p, "mode") == "file" end
local function removed()
    return require("luasettings"):open(require("datastorage"):getSettingsDir() .. "/kindleos_sync.lua"):readSetting("removed") or {}
end

H.step(0.3, function()
    H.dismiss_popups()
    local a = books .. "/Alpha.txt"
    write(a, "alpha book text")
    local ds = DocSettings:open(a)
    ds:saveSetting("percent_finished", 0.4)
    ds:flush()
    H.check("delete works", BookFile.delete(a), true)
    H.check("it left the library", there(a), false)
    H.check("and waits in the bin", #Bin.items(), 1)
    H.check("Restore puts it back", Bin.restore(Bin.items()[1]), a)
    H.check("with its reading position", DocSettings:open(a):readSetting("percent_finished"), 0.4)
    H.check("and a sync may send it again", removed()["books/Alpha.txt"], nil)

    BookFile.delete(a)
    Bin.purge(false, os.time() + 6 * 86400)
    H.check("still there after 6 days", #Bin.items(), 1)
    Bin.purge(false, os.time() + 8 * 86400)
    H.check("gone after 8 days", #Bin.items(), 0)

    write(books .. "/Big.txt", string.rep("x", 5000))
    write(books .. "/Big (1).txt", string.rep("x", 5000))
    write(books .. "/Other.txt", string.rep("y", 5000))
    write(books .. "/Done.txt", "done")
    local d = DocSettings:open(books .. "/Done.txt")
    d:saveSetting("percent_finished", 1)
    d:flush()
    local c = Storage.candidates()
    H.check("one copy and one finished book", #c, 2)
    H.check("the copy is named as one", c[1] and c[1].why:find("copy of", 1, true) ~= nil, true)
    H.check("the finished one too", c[2] and c[2].why, "finished")
    local w = Storage.open_cleaner()
    UIManager:close(w)
    w = Storage.open_bin()
    UIManager:close(w)

    local tcp = "  sl  local_address rem_address   st\n   0: 00000000:0016 00000000:0000 0A 00000000\n"
    H.check("sees SSH listening", Net.listening(tcp, { [22] = true }), 22)
    H.check("a connection that is not listening does not count", Net.listening(tcp:gsub(" 0A ", " 01 "), { [22] = true }), nil)
    local text = Net.report{ wifi = true, address = "192.168.1.18", ssh_port = nil, site = true }
    H.check("says what to switch on", text:find("Jobman", 1, true) ~= nil, true)
    UIManager:close(Net.open())
end)
H.run()
