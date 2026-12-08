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

--- Add the file `from` to the end of the file `to`. Returns true or false.
local function append_file(to, from)
    local src = io.open(from, "rb")
    if not src then return false end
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

--- A big file is fetched in as many pieces as it takes: when the connection drops, the next try asks only for the
--- rest (the website understands Range). The unfinished `.part` file is kept for the next sync if Wi-Fi stays bad.
local function download(cfg, f, dest)
    local dir = dest:match("^(.*)/[^/]*$")
    util.makePath(dir)
    local part, chunk = dest .. ".part", dest .. ".chunk"
    os.remove(chunk)
    local have = lfs.attributes(part, "size") or 0
    if have >= f.size then os.remove(part); have = 0 end
    local usage = util.diskUsage(dir)
    if usage.available and usage.available < (f.size - have) + 20 * 1024 * 1024 then return false, "not enough free space" end
    local tries, stalls = 0, 0
    while have < f.size do
        tries = tries + 1
        if tries > 40 then return false, "download was incomplete (too many tries); it will continue next sync" end
        local handle, err = io.open(chunk, "wb")
        if not handle then return false, "cannot write here: " .. tostring(err) end
        local opts = { sink = ltn12.sink.file(handle), block = 30, total = 3600 }
        if have > 0 then opts.headers = { Range = "bytes=" .. have .. "-" } end
        local code = request(cfg, "GET", U.file_url(cfg.server, f.shelf, f.name), opts)
        pcall(handle.close, handle)
        local got = lfs.attributes(chunk, "size") or 0
        if (code == 200 and have == 0) or code == 206 then
            if have == 0 then
                os.remove(part)
                if got > 0 and not os.rename(chunk, part) then os.remove(chunk); return false, "could not save the download" end
            elseif not append_file(part, chunk) then
                os.remove(chunk)
                return false, "could not save the download"
            end
            os.remove(chunk)
            local now = lfs.attributes(part, "size") or 0
            stalls = now > have and 0 or stalls + 1
            have = now
            if stalls >= 3 then return false, "download was incomplete (the connection keeps dropping); it will continue next sync" end
        elseif code == 200 or code == 416 then
            -- the website sent the whole file again (ignored the range), or our unfinished part does not fit: start over
            os.remove(chunk); os.remove(part); have = 0
            stalls = stalls + 1
            if stalls >= 3 then return false, "download was incomplete" end
        elseif type(code) == "number" then
            -- the website's own explanation was written into the temporary file: show it
            local detail = ""
            local pf = io.open(chunk, "rb")
            if pf then detail = (pf:read(160) or ""):gsub("%c+", " "); pf:close() end
            os.remove(chunk)
            return false, "the website answered " .. code .. (detail ~= "" and (": " .. detail) or "")
        else
            -- a dropped connection: keep what arrived and ask for the rest
            if got > 0 then
                if have == 0 then os.remove(part) end
                if append_file(part, chunk) then
                    stalls = 0
                    have = lfs.attributes(part, "size") or have
                end
            else
                stalls = stalls + 1
            end
            os.remove(chunk)
            if stalls >= 3 then return false, "download was incomplete (" .. tostring(code) .. "); it will continue next sync" end
        end
    end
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
local function send_report(cfg, r)
    local body = {
        ok = r.ok,
        device = Device.model,
        kindleos = require("kindleos.version"),
        revision = r.revision,
        downloaded = r.downloaded,
        skipped = r.skipped,
        received = r.received,
        failed = r.failed,
        applied = r.applied,
        restart_needed = r.restart_needed,
    }
    pcall(function() body.library = require("kindleos.library").report(300) end)
    pcall(function() body.wordpacks = require("kindleos.wordpacks").revision() end)
    pcall(function() body.koreader = require("version"):getShortVersion() end)
    local battery = require("kindleos.power").read()
    if battery then body.battery = battery.percent end
    pcall(function()
        local u = util.diskUsage(Sync.library_dir():match("^(.*)/[^/]*$") or "/")
        if u.available then body.free_mb = u.available / 1048576 end
    end)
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
function Sync.run(progress)
    progress = progress or function() end
    local cfg = Sync.config()
    local r = { ok = false, downloaded = {}, skipped = {}, received = {}, failed = {}, applied = {}, later = {}, restart_needed = {}, notes = {} }
    if not Sync.is_configured() then
        r.error = "Not set up yet. Tap Set up first."
        return r
    end

    progress({ stage = "manifest" })
    local code, _, chunks = request(cfg, "GET", cfg.server .. "/api/sync/manifest", { block = 20, total = 60 })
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
            else
                progress({ stage = "file", i = i, n = #files, name = f.name })
                local done, err = download(cfg, f, dest)
                if done then
                    r.downloaded[#r.downloaded + 1] = f.name
                    r.received[#r.received + 1] = f.shelf .. "/" .. f.name
                else r.failed[#r.failed + 1] = { name = f.name, error = err } end
            end
        end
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
