-- The bin: a deleted book waits here for 7 days, with its reading position, before it is gone for good.
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")

local Bin = {}
Bin.DAYS = 7

local function dir() return DataStorage:getDataDir() .. "/kindleos_bin" end
local function store() return LuaSettings:open(DataStorage:getSettingsDir() .. "/kindleos_bin.lua") end
local function save(items)
    local s = store()
    s:saveSetting("items", items)
    s:flush()
end

--- { { name, from, at_path, size, at }, ... }, newest first.
function Bin.items()
    local out = {}
    for __, it in ipairs(store():readSetting("items") or {}) do
        if lfs.attributes(it.at_path, "mode") == "file" then out[#out + 1] = it end
    end
    table.sort(out, function(a, b) return a.at > b.at end)
    return out
end

--- Move a book into the bin. Returns true or nil + reason.
function Bin.put(path, size, now)
    now = now or os.time()
    local name = path:match("([^/]+)$")
    local n, box = 0, nil
    repeat n = n + 1; box = dir() .. "/" .. now .. "-" .. n until not lfs.attributes(box, "mode")
    util.makePath(box)
    local dest = box .. "/" .. name
    local ok, err = os.rename(path, dest)
    if not ok then lfs.rmdir(box); return nil, "Could not delete: " .. tostring(err) end
    pcall(function() require("docsettings").updateLocation(path, dest) end)
    local items = Bin.items()
    items[#items + 1] = { name = name, from = path, at_path = dest, size = size, at = now }
    save(items)
    return true
end

local function drop(it)
    local items = {}
    for __, other in ipairs(Bin.items()) do
        if other.at_path ~= it.at_path then items[#items + 1] = other end
    end
    save(items)
end

--- Put a book back where it was. Returns its path or nil + reason. Never replaces a file.
function Bin.restore(it)
    if lfs.attributes(it.from, "mode") then return nil, "A file with this name is already there." end
    util.makePath(it.from:match("^(.*)/[^/]*$"))
    local ok, err = os.rename(it.at_path, it.from)
    if not ok then return nil, "Could not restore: " .. tostring(err) end
    pcall(function() require("docsettings").updateLocation(it.at_path, it.from) end)
    pcall(function() require("kindleos.sync").remember_book(it.from) end)
    lfs.rmdir(it.at_path:match("^(.*)/[^/]*$"))
    drop(it)
    return it.from
end

--- Gone for good.
function Bin.remove(it)
    os.remove(it.at_path)
    pcall(function() require("docsettings").updateLocation(it.at_path) end) -- its reading position
    lfs.rmdir(it.at_path:match("^(.*)/[^/]*$"))
    drop(it)
end

--- Throw out what has waited long enough (all = everything).
function Bin.purge(all, now)
    now = now or os.time()
    for __, it in ipairs(Bin.items()) do
        if all or now - it.at >= Bin.DAYS * 86400 then Bin.remove(it) end
    end
end

return Bin
