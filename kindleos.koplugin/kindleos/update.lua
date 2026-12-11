-- Update KindleOS from your website, only when you press Update. Nothing here runs by itself.
--
-- Steps, each of which can stop the update with nothing changed on the Kindle:
--   1. the website's description must be signed with the secret key stored on this Kindle
--   2. the version must be newer than the one installed
--   3. the zip is downloaded to a temporary file and must match the signed size and SHA-256
--   4. every path inside the zip is checked (updatecore.lua); the files are written to "kindleos.koplugin.new"
--   5. all Lua files of the new version must load, and it must really be the version it claims to be
--   6. only then the folders are swapped; the old one is kept as "kindleos.koplugin.old" (Go back)
local Archiver = require("ffi/archiver")
local DataStorage = require("datastorage")
local JSON = require("json")
local Net = require("kindleos.net")
local Sync = require("kindleos.sync")
local core = require("kindleos.updatecore")
local ffiUtil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local ltn12 = require("ltn12")
local sha2 = require("ffi/sha2")
local util = require("util")

local Update = {}

function Update.version() return require("kindleos.version") end

--- The folder this plugin is running from, for example /mnt/us/koreader/plugins/kindleos.koplugin
function Update.plugin_dir()
    local p = package.searchpath("kindleos.version", package.path)
    return p and p:match("^(.*)/kindleos/version%.lua$")
end

function Update.key_path() return DataStorage:getSettingsDir() .. "/kindleos_update.key" end

--- The secret update key (64 hex characters) or nil.
function Update.key()
    local f = io.open(Update.key_path(), "rb")
    if not f then return nil end
    local text = f:read("*a") or ""
    f:close()
    text = text:gsub("%s+", "")
    return text:match("^[0-9a-f]+$") and #text == 64 and text or nil
end

local function exists(path) return lfs.attributes(path, "mode") ~= nil end

local function read_version(dir)
    local f = loadfile(dir .. "/kindleos/version.lua")
    if not f then return nil end
    setfenv(f, {})
    local ok, v = pcall(f)
    return ok and core.parse_version(v) and v or nil
end

--- Version of the saved previous copy, or nil when there is none.
function Update.backup_version()
    local dir = Update.plugin_dir()
    return dir and read_version(dir .. ".old") or nil
end

-- ---------------------------------------------------------------------------------------------
-- 1. look for an update: GitHub first (nothing to set up), your website as a backup
-- ---------------------------------------------------------------------------------------------
Update.REPO = "alaaabukhamseen/kindleos"

-- (only the tests point these somewhere else, with the KINDLEOS_UPDATE_API environment variable)
local function api_base() return (os.getenv("KINDLEOS_UPDATE_API") or "https://api.github.com"):gsub("/+$", "") end
local function download_prefix()
    local override = os.getenv("KINDLEOS_UPDATE_API")
    if override then return override:gsub("/+$", "") .. "/dl/" end
    return "https://github.com/" .. Update.REPO .. "/releases/download/"
end
local GITHUB_HEADERS = { ["User-Agent"] = "KindleOS-Kindle", ["Accept"] = "application/vnd.github+json" }

local function fetch_json(url, opts)
    opts.block, opts.total = opts.block or 20, opts.total or 60
    opts.poll = opts.poll or Update._poll
    local code, _, chunks = Net.request(Sync.config(), "GET", url, opts)
    if code ~= 200 then return nil, code end
    local ok, doc = pcall(JSON.decode, table.concat(chunks))
    if not ok or type(doc) ~= "table" then return nil, "unreadable" end
    return doc
end

--- A download address from GitHub's list is trusted only when it points into our own releases.
local function release_url_ok(url, name)
    local prefix = download_prefix()
    return type(url) == "string" and url:sub(1, #prefix) == prefix and url:sub(-(#name + 1)) == "/" .. name
        and not url:find("[%c%s?#\\]")
end

local function state_of(info)
    local cmp = core.compare(info.version, Update.version())
    return cmp > 0 and "newer" or cmp == 0 and "same" or "older"
end

local function check_github()
    local release, code = fetch_json(api_base() .. "/repos/" .. Update.REPO .. "/releases/latest", { anonymous = true, headers = GITHUB_HEADERS })
    if not release then
        if code == 404 then return { state = "none" } end
        if code == 403 then return { error = "GitHub is asking me to wait a bit (too many requests). Try again in a few minutes." } end
        return { error = "Could not reach GitHub (" .. tostring(code) .. ")." }
    end
    local version = type(release.tag_name) == "string" and release.tag_name:match("^v(%d+%.%d+%.%d+)$")
    if not version or not core.parse_version(version) then return { state = "none" } end
    local zip_name, json_name = "kindleos-" .. version .. ".zip", "kindleos-" .. version .. ".json"
    local zip, desc
    for _, a in ipairs(type(release.assets) == "table" and release.assets or {}) do
        if type(a) == "table" and a.name == zip_name and release_url_ok(a.browser_download_url, zip_name) then zip = a end
        if type(a) == "table" and a.name == json_name and release_url_ok(a.browser_download_url, json_name) then desc = a end
    end
    if not zip or not desc then
        return { error = "The newest GitHub release (" .. version .. ") has no signed update files yet." }
    end
    local doc = fetch_json(desc.browser_download_url, { anonymous = true, headers = GITHUB_HEADERS })
    if not doc then return { error = "Could not read the signed update information from GitHub." } end
    local valid, info = core.check_info(doc)
    if not valid then return { error = "The update information on GitHub could not be used (" .. tostring(info) .. ")." } end
    if info.version ~= version or info.file ~= zip_name then return { error = "The update information on GitHub does not match its release." } end
    info.url, info.source = zip.browser_download_url, "github"
    return { state = state_of(info), info = info }
end

local function check_website()
    local cfg = Sync.config()
    local doc, code = fetch_json(cfg.server .. "/api/update/info", {})
    if not doc then return { error = Net.describe(code) } end
    if type(doc.version) ~= "string" then return { state = "none" } end -- (a JSON null arrives as a function)
    local valid, info = core.check_info(doc)
    if not valid then return { error = "The website's update information could not be used (" .. tostring(info) .. ")." } end
    info.url, info.source = cfg.server .. "/api/files/updates/" .. info.file, "website"
    return { state = state_of(info), info = info }
end

--- What Update.check() and Update.install() say when the person pressed Cancel.
Update.CANCELLED = "cancelled"

--- Returns { state = "newer"|"same"|"older"|"none", info = {...} } or { error = "..." } or { cancelled = true }.
--- poll(): true when the person pressed Cancel (see busy.lua).
function Update.check(poll)
    Update._poll = poll
    local ok, r = pcall(function()
        local r = check_github()
        if poll and poll() then return { cancelled = true } end
        if (r.error or r.state == "none") and Sync.is_configured() then
            local w = check_website() -- backup route
            if poll and poll() then return { cancelled = true } end
            if w.state and w.state ~= "none" then return w end
        end
        return r
    end)
    Update._poll = nil
    if not ok then error(r, 0) end
    return r
end

-- ---------------------------------------------------------------------------------------------
-- 2. install
-- ---------------------------------------------------------------------------------------------
local function purge(dir)
    if exists(dir) then ffiUtil.purgeDir(dir) end
end

local function write_file(path, content)
    local f, err = io.open(path, "wb")
    if not f then return false, err end
    local ok, werr = f:write(content)
    f:close()
    return ok and true or false, werr
end

--- Walk a folder and return every file path relative to it.
local function all_files(root, rel, out)
    rel, out = rel or "", out or {}
    for name in lfs.dir(root .. (rel ~= "" and "/" .. rel or "")) do
        if name ~= "." and name ~= ".." then
            local sub = rel ~= "" and (rel .. "/" .. name) or name
            local mode = lfs.symlinkattributes(root .. "/" .. sub, "mode")
            if mode == "directory" then all_files(root, sub, out) else out[#out + 1] = sub end
        end
    end
    return out
end

--- progress(text) is called with short messages. Returns true, or false + reason (nothing was changed).
--- progress(text, final): final = true from the point where the update must not be stopped any more.
--- poll(): true when the person pressed Cancel; only the download can be cancelled (nothing is changed then).
function Update.install(info, progress, poll)
    progress = progress or function() end
    local valid, clean = core.check_info(info)
    if not valid then return false, "The update description is not valid (" .. tostring(clean) .. ")." end
    clean.url, clean.source = info.url, info.source
    info = clean
    if type(info.url) ~= "string" or (info.source ~= "github" and info.source ~= "website") then
        return false, "The update has no download address."
    end
    if info.source == "github" and not release_url_ok(info.url, info.file) then
        return false, "The download address is not one of KindleOS's GitHub releases."
    end

    -- signature
    local key = Update.key()
    if not key then
        return false, "This Kindle has no update key. Run install_to_kindle.sh from your computer once; it copies your key here."
    end
    local expected = sha2.hmac(sha2.sha256, key, core.mac_message(info.version, info.sha256, info.size))
    if not core.same_text(expected, info.mac) then
        return false, "This update is not signed with your key, so I will not install it.\nTo update, download the newest zip from the GitHub Releases page and run install_to_kindle.sh again."
    end
    if core.compare(info.version, Update.version()) <= 0 then
        return false, "This is not newer than the version you have (" .. Update.version() .. ")."
    end

    local plugin = Update.plugin_dir()
    if not plugin or lfs.attributes(plugin, "mode") ~= "directory" then return false, "I cannot find where KindleOS is installed." end
    if lfs.symlinkattributes(plugin, "mode") == "link" then
        return false, "KindleOS is installed as a link (a development setup). I will not replace it."
    end
    local stage, backup = plugin .. ".new", plugin .. ".old"

    -- download
    progress("Downloading KindleOS " .. info.version .. "...")
    local work = DataStorage:getDataDir() .. "/kindleos/update"
    util.makePath(work)
    local zip_path = work .. "/" .. info.file
    local part = zip_path .. ".part"
    os.remove(zip_path)
    local handle, err = io.open(part, "wb")
    if not handle then return false, "I cannot write to " .. work .. " (" .. tostring(err) .. ")." end
    local cfg = Sync.config()
    local code = Net.request(cfg, "GET", info.url, { sink = ltn12.sink.file(handle), block = 30, total = 600,
        anonymous = info.source == "github", headers = info.source == "github" and GITHUB_HEADERS or nil, poll = poll })
    pcall(handle.close, handle)
    local function cleanup() os.remove(part); os.remove(zip_path); purge(stage) end
    if poll and poll() then cleanup(); return false, Update.CANCELLED end
    if code ~= 200 then
        cleanup()
        return false, "The download failed (" .. (type(code) == "number" and ("error " .. code) or tostring(code)) .. ")."
    end
    if lfs.attributes(part, "size") ~= info.size then cleanup(); return false, "The download is incomplete." end
    local f = io.open(part, "rb")
    local data = f:read("*a")
    f:close()
    if sha2.sha256(data) ~= info.sha256 then
        cleanup()
        return false, "The download does not match the signed update (it was changed or damaged). Nothing was installed."
    end
    os.rename(part, zip_path)

    -- look inside (from here on nothing may be stopped half way)
    progress("Checking the update...", true)
    local reader = Archiver.Reader:new()
    if not reader:open(zip_path) then cleanup(); return false, "The update is not a readable zip file." end
    local entries = {}
    -- (the zip library hands sizes over as 64-bit numbers of a special type: make them ordinary numbers)
    for entry in reader:iterate() do entries[#entries + 1] = { path = entry.path, mode = entry.mode, size = tonumber(entry.size) } end
    local plan, why = core.plan(entries, info.version)
    if not plan then reader:close(); cleanup(); return false, "The update was refused: " .. tostring(why) .. "." end

    -- write the new version next to the old one
    purge(stage)
    util.makePath(stage)
    local function abort(message) reader:close(); cleanup(); return false, message end
    for _, dir in ipairs(plan.dirs) do util.makePath(stage .. "/" .. dir) end
    for _, file in ipairs(plan.files) do
        local content = reader:extractToMemory(file.path)
        if not content or #content ~= file.size then return abort("Could not unpack " .. file.rel .. ".") end
        local parent = (stage .. "/" .. file.rel):match("^(.*)/[^/]*$")
        util.makePath(parent)
        local ok, werr = write_file(stage .. "/" .. file.rel, content)
        if not ok then return abort("Could not write " .. file.rel .. " (" .. tostring(werr) .. ").") end
    end
    reader:close()

    -- the new code must load and be the version it claims
    progress("Testing the new version...")
    for _, rel in ipairs(all_files(stage)) do
        if rel:match("%.lua$") then
            local chunk, lerr = loadfile(stage .. "/" .. rel)
            if not chunk then cleanup(); return false, "The new version has a broken file (" .. rel .. ": " .. tostring(lerr) .. "). Nothing was installed." end
        end
    end
    if read_version(stage) ~= info.version then
        cleanup()
        return false, "The new version says it is not " .. info.version .. ". Nothing was installed."
    end
    local schema = io.open(stage .. "/kindleos/settings_schema.json", "rb")
    local okj = schema and pcall(JSON.decode, schema:read("*a"))
    if schema then schema:close() end
    if not okj then cleanup(); return false, "The new version's settings list is broken. Nothing was installed." end

    -- swap, keeping the old version
    progress("Installing...")
    purge(backup)
    if not os.rename(plugin, backup) then cleanup(); return false, "Could not move the old version aside. Nothing was changed." end
    if not os.rename(stage, plugin) then
        os.rename(backup, plugin) -- put the old one back
        cleanup()
        return false, "Could not put the new version in place. The old version is back."
    end
    os.remove(zip_path)
    return true
end

--- Swap the current version with the saved previous one (works both ways). Returns true, or false + reason.
function Update.rollback()
    local plugin = Update.plugin_dir()
    if not plugin then return false, "I cannot find where KindleOS is installed." end
    if lfs.symlinkattributes(plugin, "mode") == "link" then return false, "KindleOS is installed as a link; not touching it." end
    local backup, tmp = plugin .. ".old", plugin .. ".new"
    if not exists(backup) or not read_version(backup) then return false, "There is no previous version to go back to." end
    purge(tmp)
    if not os.rename(plugin, tmp) then return false, "Could not move the current version aside. Nothing was changed." end
    if not os.rename(backup, plugin) then
        os.rename(tmp, plugin)
        return false, "Could not bring the previous version back. Nothing was changed."
    end
    os.rename(tmp, backup) -- the version we left becomes the saved one, so you can switch forward again
    return true
end

return Update
