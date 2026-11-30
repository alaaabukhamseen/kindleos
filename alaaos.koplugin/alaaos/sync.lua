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
local Apply = require("alaaos.settings_apply")
local U = require("alaaos.syncutil")
local Wallpapers = require("alaaos.wallpapers")
local http = require("socket.http")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local ltn12 = require("ltn12")
local socket = require("socket")
local socketutil = require("socketutil")
local util = require("util")

local Sync = {}

local function store()
    return LuaSettings:open(DataStorage:getSettingsDir() .. "/alaaos_sync.lua")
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

--- Save the address and password. Returns true, or false + message.
function Sync.set_credentials(address, password)
    local server, err = U.normalize_server(address)
    if not server then return false, err end
    if type(password) ~= "string" or password == "" then return false, "Type the Kindle password." end
    local s = store()
    local changed = s:readSetting("server") ~= server
    s:saveSetting("server", server)
    s:saveSetting("password", password)
    if changed then s:delSetting("revision") end -- a different website: apply its settings from scratch
    s:flush()
    return true
end

--- Where books and manga go: <KOReader home folder>/Alaa Library/<Books|Manga>
function Sync.library_dir()
    local home = G_reader_settings:readSetting("home_dir") or Device.home_dir or DataStorage:getDataDir()
    return home .. "/Alaa Library"
end

local FOLDERS = { books = "Books", manga = "Manga" }

local function folder_for(shelf)
    if shelf == "wallpapers" then return Wallpapers.dir() end
    return Sync.library_dir() .. "/" .. FOLDERS[shelf]
end

-- ---------------------------------------------------------------------------------------------
-- network
-- ---------------------------------------------------------------------------------------------
local function request(cfg, method, url, opts)
    opts = opts or {}
    local chunks = {}
    local headers = { ["Accept-Encoding"] = "identity" }
    local req = {
        url = url,
        method = method,
        headers = headers,
        user = U.USER,
        password = cfg.password,
        sink = opts.sink or ltn12.sink.table(chunks),
    }
    if opts.body then
        headers["Content-Type"] = "application/json"
        headers["Content-Length"] = tostring(#opts.body)
        req.source = ltn12.source.string(opts.body)
    end
    socketutil:set_timeout(opts.block or 30, opts.total or 60)
    local code, resp_headers = socket.skip(1, http.request(req))
    socketutil:reset_timeout()
    return code, resp_headers, chunks
end

local function describe(code)
    if type(code) ~= "number" then return "Could not reach the website (" .. tostring(code) .. ")." end
    if code == 401 then return "Wrong password (or the website has no password set)." end
    if code == 403 then return "The website refused this password." end
    if code == 503 then return "The website is not set up yet (no password on the server)." end
    return "The website answered with error " .. code .. "."
end

-- ---------------------------------------------------------------------------------------------
-- one file
-- ---------------------------------------------------------------------------------------------
local function download(cfg, f, dest)
    local dir = dest:match("^(.*)/[^/]*$")
    util.makePath(dir)
    local usage = util.diskUsage(dir)
    if usage.available and usage.available < f.size + 20 * 1024 * 1024 then return false, "not enough free space" end
    local part = dest .. ".part"
    local handle, err = io.open(part, "wb")
    if not handle then return false, "cannot write here: " .. tostring(err) end
    local code = request(cfg, "GET", U.file_url(cfg.server, f.shelf, f.name), { sink = ltn12.sink.file(handle), block = 30, total = 3600 })
    pcall(handle.close, handle)
    if code ~= 200 then
        os.remove(part)
        return false, type(code) == "number" and ("website answered " .. code) or tostring(code)
    end
    if lfs.attributes(part, "size") ~= f.size then
        os.remove(part)
        return false, "download was incomplete"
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
        revision = r.revision,
        downloaded = r.downloaded,
        skipped = r.skipped,
        failed = r.failed,
        applied = r.applied,
        restart_needed = r.restart_needed,
    }
    pcall(function() body.koreader = require("version"):getShortVersion() end)
    pcall(function() body.battery = Device:getPowerDevice():getCapacity() end)
    pcall(function()
        local u = util.diskUsage(Sync.library_dir():match("^(.*)/[^/]*$") or "/")
        if u.available then body.free_mb = u.available / 1048576 end
    end)
    local ok, text = pcall(JSON.encode, body)
    if not ok then return end
    local code = request(cfg, "POST", cfg.server .. "/api/sync/report", { body = text, block = 15, total = 30 })
    if code ~= 200 then logger.warn("Alaa OS: could not send the sync report:", code) end
end

-- ---------------------------------------------------------------------------------------------
-- the sync
-- ---------------------------------------------------------------------------------------------
--- progress(info) is called with { stage = "manifest" } or { stage = "file", i =, n =, name = }.
--- Returns a result table; result.error is set when nothing could be done.
function Sync.run(progress)
    progress = progress or function() end
    local cfg = Sync.config()
    local r = { ok = false, downloaded = {}, skipped = {}, failed = {}, applied = {}, later = {}, restart_needed = {}, notes = {} }
    if not Sync.is_configured() then
        r.error = "Not set up yet. Tap Set up first."
        return r
    end

    progress({ stage = "manifest" })
    local code, _, chunks = request(cfg, "GET", cfg.server .. "/api/sync/manifest", { block = 20, total = 60 })
    if code ~= 200 then
        r.error = describe(code)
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
                else -- something else is already there: leave it alone
                    r.skipped[#r.skipped + 1] = f.name
                    r.notes[#r.notes + 1] = f.name .. ": a different file with this name is already on the Kindle, left untouched"
                end
            else
                progress({ stage = "file", i = i, n = #files, name = f.name })
                local done, err = download(cfg, f, dest)
                if done then r.downloaded[#r.downloaded + 1] = f.name
                else r.failed[#r.failed + 1] = { name = f.name, error = err } end
            end
        end
    end

    -- 2. settings and sleep screen, only when the website's choice changed since last time
    local s = store()
    if manifest.revision ~= cfg.revision then
        local a = Apply.apply_all(manifest.settings)
        r.applied, r.later, r.restart_needed = a.applied, a.later, a.restart
        for _, rej in ipairs(a.rejected) do r.failed[#r.failed + 1] = { name = rej.key, error = rej.error } end
        local text, werr = apply_wallpaper(manifest.wallpaper)
        r.wallpaper = text
        if werr then r.failed[#r.failed + 1] = { name = "sleep screen", error = werr } end
        if #r.failed == 0 then -- remember it only when everything worked; otherwise try again next time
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
