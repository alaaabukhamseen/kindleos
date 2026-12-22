-- Sync with the website: download new books and wallpapers, apply the settings, report back.
--
-- Rules this file keeps:
--   * nothing on the Kindle is ever deleted or overwritten (an existing file with the same name is left alone)
--   * downloads go to "<name>.part" first and are renamed only when complete and the right size
--   * the website's list is checked (syncutil.lua) before anything is touched
--   * settings are applied only when the website's settings changed since the last sync, so a change
--     you make on the Kindle is not undone every time you sync
local DataStorage = require("datastorage")
local Device = require("device")
local JSON = require("json")
local LuaSettings = require("luasettings")
local Apply = require("kindleos.settings_apply")
local Net = require("kindleos.net")
local U = require("kindleos.syncutil")
local Wallpapers = require("kindleos.wallpapers")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local ltn12 = require("ltn12")
local util = require("util")

local Sync = {}

local function store()
    return LuaSettings:open(DataStorage:getSettingsDir() .. "/kindleos_sync.lua")
end

--- { server =, password =, revision =, last_time =, last_text = }
function Sync.config()
    local s = store()
    return {
        server = s:readSetting("server"),
        password = s:readSetting("password"),
        revision = s:readSetting("revision"),
        last_time = s:readSetting("last_time"),
        last_text = s:readSetting("last_text"),
    }
end

function Sync.is_configured()
    local c = Sync.config()
    return type(c.server) == "string" and type(c.password) == "string" and c.password ~= ""
end

--- Save the address and password, then read them back from disk (like the next start will) to be sure they stuck.
--- Returns true, or false + message.
function Sync.set_credentials(address, password)
    local server, err = U.normalize_server(address)
    if not server then return false, err end
    if type(password) ~= "string" or password == "" then return false, "Type the Kindle password." end
    local s = store()
    local changed = s:readSetting("server") ~= server
    s:saveSetting("server", server)
    s:saveSetting("password", password)
    if changed then s:delSetting("revision") end -- a different website: apply its settings from scratch
    local flushed = pcall(s.flush, s)
    local back = store()
    if not flushed or back:readSetting("server") ~= server or back:readSetting("password") ~= password then
        return false, "I could not save your login on this Kindle (" .. DataStorage:getSettingsDir() .. "). Is the Kindle's storage full?"
    end
    -- once connected, syncing when KindleOS opens is on unless you switch it off (website > Settings)
    if G_reader_settings:hasNot("kindleos_auto_sync") then
        G_reader_settings:saveSetting("kindleos_auto_sync", true)
        G_reader_settings:flush()
    end
    return true
end

--- Where books and manga go: <KOReader home folder>/KindleOS Library/<Books|Manga>
function Sync.library_dir()
    local home = G_reader_settings:readSetting("home_dir") or Device.home_dir or DataStorage:getDataDir()
    return home .. "/KindleOS Library"
end

local FOLDERS = { books = "Books", manga = "Manga" }

local function folder_for(shelf)
    if shelf == "wallpapers" then return Wallpapers.dir() end
    return Sync.library_dir() .. "/" .. FOLDERS[shelf]
end

-- ---------------------------------------------------------------------------------------------
-- network
-- ---------------------------------------------------------------------------------------------
local request, describe = Net.request, Net.describe

-- ---------------------------------------------------------------------------------------------
-- one file
-- ---------------------------------------------------------------------------------------------
--- Does this file hash to `expected` (lower-case hex SHA-256)? Returns true, or false + the reason.
function Sync.file_has_sha256(path, expected)
    local h = io.open(path, "rb")
    if not h then return false, "could not check the download" end
    local add = require("ffi/sha2").sha256()
    while true do
        local chunk = h:read(65536)
        if not chunk then break end
        add(chunk)
    end
    h:close()
    if add() ~= expected then return false, "the download was damaged (checksum differs); it will be tried again next sync" end
    return true
end

--- Add the file `from` (without its first `skip` bytes) to the end of the file `to`. Returns true or false.
local function append_file(to, from, skip)
    local src = io.open(from, "rb")
    if not src then return false end
    if skip and skip > 0 then src:seek("set", skip) end
    local dst = io.open(to, "ab")
    if not dst then src:close(); return false end
    local ok = true
    while true do
        local chunk = src:read(65536)
        if not chunk then break end
        if not dst:write(chunk) then ok = false; break end
    end
    src:close()
    dst:close()
    return ok
end

--- The website may list, for a file, short-lived addresses straight at its storage ("direct": one per stored piece,
--- in order). Fetching from there is much faster for big books: the website's own download stops after 60 seconds
--- each time. Returns the list when it is usable, else nil (then the file comes through the website as before).
local function direct_pieces(cfg, f)
    local d = f.direct
    if type(d) ~= "table" or #d == 0 or #d > 2000 then return nil end
    local allow_http = tostring(cfg.server):match("^http://") ~= nil -- only a test website on plain http
    local total = 0
    for i = 1, #d do
        local p = d[i]
        if type(p) ~= "table" or type(p.url) ~= "string" or type(p.size) ~= "number" then return nil end
        if p.size < 0 or p.size ~= math.floor(p.size) or #p.url > 4096 or p.url:find("[%s%c]") then return nil end
        if not (p.url:match("^https://[^/]") or (allow_http and p.url:match("^http://[^/]"))) then return nil end
        total = total + p.size
    end
    if total ~= f.size then return nil end
    return d
end

--- What download() and Sync.run() say when the person pressed Cancel.
Sync.CANCELLED = "cancelled"

-- Shortening a file back to a size (after a failed request wrote into it). Through the C library; checked once with a
-- small test file, and when it does not work the download falls back to the slower way (temporary file + copy).
local truncate_ok = nil
local function truncate(path, size)
    local ok, done = pcall(function()
        local ffi = require("ffi")
        require("ffi/posix_h")
        local fd = ffi.C.open(path, ffi.C.O_WRONLY)
        if fd < 0 then return false end
        local r = ffi.C.ftruncate(fd, size)
        ffi.C.close(fd)
        return r == 0
    end)
    return ok and done == true and (lfs.attributes(path, "size") or -1) == size
end
local function can_truncate(dir)
    if truncate_ok == nil then
        local t = dir .. "/.kindleos_truncate_test"
        local h = io.open(t, "wb")
        if h then
            h:write("0123456789"); h:close()
            truncate_ok = truncate(t, 4)
            os.remove(t)
        else
            truncate_ok = false
        end
    end
    return truncate_ok
end
Sync._force_copy_mode = function(on) truncate_ok = not on end -- for the tests

-- LuaSocket reads a response in 2 KB steps; for a big book that is hundreds of thousands of trips through Lua, which
-- costs real time on the Kindle's processor. Bigger steps while a file downloads, put back afterwards.
local socket = require("socket")
Sync.read_step = 65536 -- (the tests change it to compare)

--- A big file is fetched in as many pieces as it takes: when the connection drops, the next try asks only for the
--- rest (Range). The unfinished `.part` file is kept for the next sync if Wi-Fi stays bad.
--- What arrives is written straight into the `.part` file (a refused answer is cut off again), so the Kindle writes
--- each byte once; only where shortening a file does not work, it goes through a temporary `.chunk` file.
local function download(cfg, f, dest, poll, on_bytes)
    local dir = dest:match("^(.*)/[^/]*$")
    util.makePath(dir)
    local part, chunk = dest .. ".part", dest .. ".chunk"
    os.remove(chunk)
    local have = lfs.attributes(part, "size") or 0
    if have >= f.size then os.remove(part); have = 0 end
    local usage = util.diskUsage(dir)
    if usage.available and usage.available < (f.size - have) + 20 * 1024 * 1024 then return false, "not enough free space" end
    local straight = can_truncate(dir)
    local direct = direct_pieces(cfg, f)
    local site = { { url = U.file_url(cfg.server, f.shelf, f.name), size = f.size } }
    local tries, stalls = 0, 0
    local max_tries = 40 + 3 * (direct and #direct or 0)
    local old_step = socket.BLOCKSIZE
    local function finish(...)
        socket.BLOCKSIZE = old_step
        os.remove(chunk)
        if have == 0 then os.remove(part) end -- never leave an empty .part behind
        return ...
    end
    if f.size == 0 then
        local h = io.open(part, "wb")
        if h then h:close() end
    end
    while have < f.size do
        -- Cancel pressed: stop here; what arrived stays in the .part file and continues next sync
        if poll and poll() then return finish(false, Sync.CANCELLED) end
        tries = tries + 1
        if tries > max_tries then return finish(false, "download was incomplete (too many tries); it will continue next sync") end
        -- which stored piece holds byte `have`, and where in it
        local list = direct or site
        local piece, from, at = nil, 0, 0
        for _, p in ipairs(list) do
            if have < at + p.size then piece, from = p, have - at; break end
            at = at + p.size
        end
        if not piece then return finish(false, "download was incomplete") end
        local remaining = piece.size - from
        local target = straight and part or chunk
        if straight and have == 0 then os.remove(part) end
        local handle, err = io.open(target, straight and "ab" or "wb")
        if not handle then return finish(false, "cannot write here: " .. tostring(err)) end
        local sink = ltn12.sink.file(handle)
        if on_bytes then -- how far along: what was there before this request plus what arrived in it
            local arrived = 0
            local base = have
            local file_sink = sink
            sink = function(chunk, err)
                if chunk then arrived = arrived + #chunk; on_bytes(base + arrived, f.size) end
                return file_sink(chunk, err)
            end
        end
        local opts = { sink = sink, block = 30, total = 3600, anonymous = direct ~= nil, poll = poll }
        if from > 0 then opts.headers = { Range = "bytes=" .. from .. "-" } end
        socket.BLOCKSIZE = Sync.read_step
        local code = request(cfg, "GET", piece.url, opts)
        socket.BLOCKSIZE = old_step
        pcall(handle.close, handle)
        local got = (lfs.attributes(target, "size") or 0) - (straight and have or 0)
        if got < 0 then got = 0 end
        -- the first bytes of what arrived (an error answer explains itself there), then forget what arrived
        local function drop()
            local detail = ""
            local pf = io.open(target, "rb")
            if pf then
                if straight then pf:seek("set", have) end
                detail = (pf:read(160) or ""):gsub("%c+", " ")
                pf:close()
            end
            if straight then
                if have == 0 or not truncate(part, have) then os.remove(part); have = 0 end
            else
                os.remove(chunk)
            end
            return detail
        end
        -- keep what arrived (it continues the .part file exactly)
        local function keep(skip)
            if not straight then
                if have == 0 and not skip then
                    os.remove(part)
                    if got > 0 and not os.rename(chunk, part) then os.remove(chunk); return false end
                elseif not append_file(part, chunk, skip) then
                    os.remove(chunk)
                    return false
                end
                os.remove(chunk)
            end
            local now = lfs.attributes(part, "size") or 0
            stalls = now > have and 0 or stalls + 1
            have = now
            return true
        end
        local accepted = (code == 200 and from == 0) or code == 206
        if accepted and got <= remaining then
            if not keep() then return finish(false, "could not save the download") end
            if stalls >= 3 then
                if direct then direct = nil; stalls = 0
                else return finish(false, "download was incomplete (the connection keeps dropping); it will continue next sync") end
            end
        elseif direct and code == 200 and not straight and got > from and got - from <= remaining then
            -- the storage sent the whole piece again: keep only the part we did not have
            if not keep(from) then return finish(false, "could not save the download") end
        elseif direct and type(code) == "number" then
            -- the storage's address stopped working (expired, refused, no ranges...): the rest comes through the website
            drop()
            direct = nil
        elseif code == 200 or code == 416 then
            -- the website sent the whole file again (ignored the range), or our unfinished part does not fit: start over
            drop()
            os.remove(part); have = 0
            stalls = stalls + 1
            if stalls >= 3 then return finish(false, "download was incomplete") end
        elseif type(code) == "number" then
            local detail = drop()
            return finish(false, "the website answered " .. code .. (detail ~= "" and (": " .. detail) or ""))
        else
            -- a dropped connection: keep what arrived and ask for the rest
            if got > 0 and got <= remaining then
                if not keep() then return finish(false, "could not save the download") end
                stalls = 0
            else
                if got > 0 then drop() end
                stalls = stalls + 1
            end
            if stalls >= 3 then
                if direct then direct = nil; stalls = 0
                else return finish(false, "download was incomplete (" .. tostring(code) .. "); it will continue next sync") end
            end
        end
    end
    socket.BLOCKSIZE = old_step
    if have ~= f.size then
        os.remove(part)
        return false, "download was incomplete"
    end
    if f.sha256 then -- the website sent a fingerprint: a damaged download must never be kept
        local same, why = Sync.file_has_sha256(part, f.sha256)
        if not same then
            os.remove(part)
            return false, why
        end
    end
    if lfs.attributes(dest, "mode") then -- appeared meanwhile: never replace
        os.remove(part)
        return false, "a file with this name appeared meanwhile"
    end
    local ok, rename_err = os.rename(part, dest)
    if not ok then
        os.remove(part)
        return false, "could not finish the file: " .. tostring(rename_err)
    end
    return true
end

Sync.download = download -- for the tests

--- Is a download waiting to be finished (an unfinished .part file in the library)?
function Sync.has_unfinished()
    for _, shelf in ipairs({ "books", "manga" }) do
        local dir = folder_for(shelf)
        if lfs.attributes(dir, "mode") == "directory" then
            for name in lfs.dir(dir) do
                if name:match("%.part$") then return true end
            end
        end
    end
    return false
end

local SHELF_OF = { Books = "books", Manga = "manga" }

--- A book was deleted, renamed or moved on the Kindle: do not download it again (unless it is uploaded again later).
function Sync.forget_book(path, size)
    local folder, name = path:match("/KindleOS Library/([^/]+)/([^/]+)$")
    local shelf = folder and SHELF_OF[folder]
    if not shelf then return end
    local s = store()
    local removed = s:readSetting("removed") or {}
    removed[shelf .. "/" .. name] = { size = size, at = os.time() }
    s:saveSetting("removed", removed)
    s:flush()
end

--- A book came back out of the bin: it is wanted again.
function Sync.remember_book(path)
    local folder, name = path:match("/KindleOS Library/([^/]+)/([^/]+)$")
    if not (folder and SHELF_OF[folder]) then return end
    local s = store()
    local removed = s:readSetting("removed") or {}
    removed[SHELF_OF[folder] .. "/" .. name] = nil
    s:saveSetting("removed", removed)
    s:flush()
end

--- Was this website file removed here? f.added (when it was uploaded) later than the removal means: send it again.
--- offset = website clock minus Kindle clock, so a Kindle with a wrong date still compares correctly.
local function was_removed(removed, f, offset)
    local r = removed[f.shelf .. "/" .. f.name]
    if not r or r.size ~= f.size then return false end
    return not (type(f.added) == "number" and f.added > r.at + offset)
end

--- Did the person press Cancel in the last sync?
function Sync.last_cancelled() return store():readSetting("last_cancelled") == true end

-- ---------------------------------------------------------------------------------------------
-- settings and sleep screen
-- ---------------------------------------------------------------------------------------------
local function apply_wallpaper(w)
    if w.mode == "keep" then return nil end
    if w.mode == "normal" then
        Wallpapers.restore()
        return "KOReader's normal sleep screen"
    end
    if w.mode == "single" then
        local ok, why = Wallpapers.use_single(w.single)
        if not ok then return nil, "the chosen wallpaper is not on the Kindle (" .. tostring(why) .. ")" end
        return "only " .. w.single
    end
    local ok, why = Wallpapers.use_all(w.mode == "random")
    if not ok then return nil, "no wallpapers on the Kindle yet (" .. tostring(why) .. ")" end
    return w.mode == "random" and "a random wallpaper each time" or "your wallpapers one after the other"
end

-- ---------------------------------------------------------------------------------------------
-- the report the website shows
-- ---------------------------------------------------------------------------------------------
-- the website keeps at most 200 names of each list and refuses a report over 70 kB
local function first(list, n)
    local out = {}
    for i = 1, math.min(#list, n) do out[i] = list[i] end
    return out
end

local function send_report(cfg, r)
    local body = {
        ok = r.ok,
        device = Device.model,
        kindleos = require("kindleos.version"),
        revision = r.revision,
        downloaded = first(r.downloaded, 200),
        skipped = first(r.skipped, 100),
        received = first(r.received, 200),
        failed = r.failed,
        applied = r.applied,
        restart_needed = r.restart_needed,
    }
    pcall(function() body.library = require("kindleos.library").report(200) end)
    pcall(function() body.wordpacks = require("kindleos.wordpacks").revision() end)
    pcall(function() body.koreader = require("version"):getShortVersion() end)
    local battery = require("kindleos.power").read()
    if battery then body.battery = battery.percent end
    pcall(function()
        local u = util.diskUsage(Sync.library_dir():match("^(.*)/[^/]*$") or "/")
        if u.available then body.free_mb = u.available / 1048576 end
    end)
    pcall(function() body.crash = require("kindleos.crash").latest() end)
    local ok, text = pcall(JSON.encode, body)
    if not ok then return end
    local code = request(cfg, "POST", cfg.server .. "/api/sync/report", { body = text, block = 15, total = 30 })
    if code ~= 200 then logger.warn("KindleOS: could not send the sync report:", code) end
end

-- ---------------------------------------------------------------------------------------------
-- the sync
-- ---------------------------------------------------------------------------------------------
--- progress(info) is called with { stage = "manifest" } or { stage = "file", i =, n =, name = }.
--- Returns a result table; result.error is set when nothing could be done.
--- progress(p): called at each stage. poll(): true when the person pressed Cancel (see busy.lua); the sync then stops
--- at the next safe point and r.cancelled is set (files already downloaded stay; settings are not applied).
function Sync.run(progress, poll)
    progress = progress or function() end
    local cfg = Sync.config()
    local r = { ok = false, downloaded = {}, skipped = {}, received = {}, failed = {}, applied = {}, later = {}, restart_needed = {}, notes = {} }
    if not Sync.is_configured() then
        r.error = "Not set up yet. Tap Set up first."
        return r
    end

    progress({ stage = "manifest" })
    local code, _, chunks = request(cfg, "GET", cfg.server .. "/api/sync/manifest", { block = 20, total = 60, poll = poll })
    if poll and poll() then
        r.cancelled = true
        return r
    end
    if code ~= 200 then
        r.error = describe(code)
        r.refused = (code == 401 or code == 403) or nil -- the saved password/key is no longer accepted
        return r
    end
    local decoded_ok, manifest = pcall(JSON.decode, table.concat(chunks))
    local valid, why = U.check_manifest(decoded_ok and manifest or nil)
    if not valid then
        r.error = "The website's answer could not be used (" .. tostring(why) .. ")."
        return r
    end
    r.revision = manifest.revision

    -- 1. files
    local files = manifest.files
    local removed = store():readSetting("removed") or {}
    local offset = type(manifest.now) == "number" and manifest.now - os.time() or 0
    for i, f in ipairs(files) do
        local ok, reason = U.check_file(f)
        if not ok then
            r.failed[#r.failed + 1] = { name = tostring(type(f) == "table" and f.name or "?"), error = "refused: " .. reason }
        else
            local dest = folder_for(f.shelf) .. "/" .. f.name
            local attr = lfs.attributes(dest)
            if attr then
                if attr.mode == "file" and attr.size == f.size then
                    r.skipped[#r.skipped + 1] = f.name
                    r.received[#r.received + 1] = f.shelf .. "/" .. f.name -- a shared website then deletes its copy
                else -- something else is already there: leave it alone
                    r.skipped[#r.skipped + 1] = f.name
                    r.notes[#r.notes + 1] = f.name .. ": a different file with this name is already on the Kindle, left untouched"
                end
            elseif was_removed(removed, f, offset) then
                r.received[#r.received + 1] = f.shelf .. "/" .. f.name -- you removed it here: the website may drop it
            else
                if poll and poll() then r.cancelled = true; break end
                progress({ stage = "file", i = i, n = #files, name = f.name, size = f.size })
                local done, err = download(cfg, f, dest, poll, function(got, size)
                    progress({ stage = "bytes", i = i, n = #files, name = f.name, done = got, size = size })
                end)
                if done then
                    r.downloaded[#r.downloaded + 1] = f.name
                    r.received[#r.received + 1] = f.shelf .. "/" .. f.name
                elseif err == Sync.CANCELLED then
                    r.cancelled = true
                    break
                else r.failed[#r.failed + 1] = { name = f.name, error = err } end
            end
        end
    end
    local s0 = store()
    s0:saveSetting("last_cancelled", r.cancelled == true)
    s0:flush()
    if r.cancelled then
        -- stopped by the person: keep what arrived, tell the website, and leave the rest for the next sync
        local s = store()
        s:saveSetting("last_text", table.concat(U.summary_lines(r), "\n"))
        s:saveSetting("last_time", os.time())
        s:flush()
        send_report(cfg, r)
        return r
    end

    -- 1b. the games' words, only when the website's copy changed (a problem is mentioned, never fatal)
    local packs_info = manifest.wordpacks
    if type(packs_info) == "table" and type(packs_info.revision) == "string" and packs_info.revision ~= "" then
        local W = require("kindleos.wordpacks")
        if W.revision() ~= packs_info.revision then
            local wcode, _, wchunks = request(cfg, "GET", cfg.server .. "/api/wordpacks", { block = 20, total = 40 })
            if wcode == 200 then
                local saved, why = W.save(table.concat(wchunks), packs_info.revision)
                if saved then
                    r.notes[#r.notes + 1] = "The games' words were updated from the website."
                else
                    r.notes[#r.notes + 1] = "The games' words were left as they were (" .. tostring(why) .. ")."
                end
            else
                r.notes[#r.notes + 1] = "The games' words were not updated: " .. describe(wcode)
            end
        end
    end

    -- 1b2. the weather for the status panel (the website fetched it; a missing field changes nothing)
    pcall(function()
        local Weather = require("kindleos.weather")
        if type(manifest.weather) == "table" and manifest.weather.none == true then
            Weather.clear()
        elseif manifest.weather ~= nil then
            Weather.save(manifest.weather)
        end
    end)

    -- 1c. notes (a problem here is only mentioned: it never makes the sync "fail")
    local notes_ok, notes_res, notes_err = pcall(function() return require("kindleos.notes").sync(cfg) end)
    if notes_ok and notes_res then
        if notes_res.received > 0 or notes_res.sent > 0 then
            r.notes_line = string.format("Notes: %d new or changed from the website, %d sent.", notes_res.received, notes_res.sent)
        end
    else
        r.notes_line = "Notes not synced: " .. tostring(notes_ok and notes_err or notes_res)
    end

    -- 2. settings and sleep screen, only when the website's choice changed since last time
    local s = store()
    if manifest.revision ~= cfg.revision then
        local failed_before = #r.failed -- (file problems are counted before this point)
        local a = Apply.apply_all(manifest.settings)
        r.applied, r.later, r.restart_needed = a.applied, a.later, a.restart
        for _, rej in ipairs(a.rejected) do r.failed[#r.failed + 1] = { name = rej.key, error = rej.error } end
        local text, werr = apply_wallpaper(manifest.wallpaper)
        r.wallpaper = text
        if werr then r.failed[#r.failed + 1] = { name = "sleep screen", error = werr } end
        -- remember it when the settings and sleep screen worked. A file that failed to download must not make the
        -- website's settings be applied again (and undo your changes) on every later sync.
        if #r.failed == failed_before then
            s:saveSetting("revision", manifest.revision)
        end
    end

    r.ok = #r.failed == 0
    local lines = U.summary_lines(r)
    s:saveSetting("last_time", os.time())
    s:saveSetting("last_text", table.concat(lines, "\n"))
    s:flush()

    send_report(cfg, r)
    return r
end

return Sync
