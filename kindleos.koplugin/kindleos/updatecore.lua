-- The rules for installing an update. Pure Lua (no KOReader needed) so they can be tested hard.
-- An update is only installed when ALL of this holds: it is signed with the secret key stored on this Kindle,
-- it is newer than what is installed, the download matches its hash, every path inside the zip stays inside
-- the plugin folder, and the new code loads. Anything else is refused and nothing on the Kindle changes.
local C = {}

C.MAX_ZIP = 5 * 1024 * 1024
C.MAX_FILES = 300
C.MAX_FILE_BYTES = 2 * 1024 * 1024
C.MAX_TOTAL_BYTES = 8 * 1024 * 1024
C.REQUIRED = {
    "main.lua", "_meta.lua", "kindleos/version.lua", "kindleos/home.lua", "kindleos/update.lua", "kindleos/update_ui.lua",
    "kindleos/settings_schema.json",
}

local function is_int(v) return type(v) == "number" and v == math.floor(v) and v == v end

--- "1.2.3" -> {1, 2, 3}, anything else -> nil
function C.parse_version(s)
    if type(s) ~= "string" then return nil end
    local a, b, c = s:match("^(%d+)%.(%d+)%.(%d+)$")
    if not a or #a > 6 or #b > 6 or #c > 6 then return nil end
    return { tonumber(a), tonumber(b), tonumber(c) }
end

--- <0 when a is older than b, 0 when equal, >0 when newer. Both must be valid.
function C.compare(a, b)
    local x, y = C.parse_version(a), C.parse_version(b)
    if not x or not y then error("compare needs two valid versions") end
    for i = 1, 3 do
        if x[i] ~= y[i] then return x[i] - y[i] end
    end
    return 0
end

--- The text that is signed. Must stay identical to mac() in tools/sign_update.py.
function C.mac_message(version, sha256, size)
    return "kindleos-update-v1\n" .. version .. "\n" .. sha256 .. "\n" .. string.format("%d", size)
end

--- Compare two strings without stopping at the first difference.
function C.same_text(a, b)
    if type(a) ~= "string" or type(b) ~= "string" or #a ~= #b then return false end
    local diff = 0
    for i = 1, #a do diff = diff + (a:byte(i) == b:byte(i) and 0 or 1) end
    return diff == 0
end

--- The update description from the website. Returns true, cleaned table | false, reason.
function C.check_info(info)
    if type(info) ~= "table" then return false, "not an update description" end
    if not C.parse_version(info.version) then return false, "bad version" end
    if info.file ~= "kindleos-" .. info.version .. ".zip" then return false, "bad file name" end
    if type(info.sha256) ~= "string" or not info.sha256:match("^[0-9a-f]+$") or #info.sha256 ~= 64 then return false, "bad hash" end
    if type(info.mac) ~= "string" or not info.mac:match("^[0-9a-f]+$") or #info.mac ~= 64 then return false, "bad signature" end
    if not is_int(info.size) or info.size < 1 or info.size > C.MAX_ZIP then return false, "bad size" end
    local notes = type(info.notes) == "string" and info.notes:sub(1, 500) or ""
    return true, { version = info.version, file = info.file, sha256 = info.sha256, mac = info.mac, size = info.size, notes = notes }
end

--- Where does one zip entry go? Returns:
---   rel, kind   path inside the plugin folder ("" for the folder itself) and "file" or "directory"
---   "skip"      a part of the release that is not the plugin (INSTALL.txt, launcher/, tools/): ignored
---   nil, reason the zip is hostile or malformed: refuse the whole update
function C.entry_target(version, path, mode)
    if type(path) ~= "string" or #path == 0 or #path > 300 then return nil, "bad path" end
    if path:find("[%c\\]") or path:find("\127", 1, true) then return nil, "bad characters in a path" end
    if path:sub(1, 1) == "/" then return nil, "absolute path" end
    if mode ~= "file" and mode ~= "directory" then return nil, "only plain files and folders are allowed" end
    local trimmed = path:gsub("/$", "")
    for seg in (trimmed .. "/"):gmatch("([^/]*)/") do
        if seg == "" or seg == "." or seg == ".." then return nil, "path trick" end
        if #seg > 120 then return nil, "name too long" end
    end
    local top = "kindleos-" .. version
    if trimmed ~= top and trimmed:sub(1, #top + 1) ~= top .. "/" then return nil, "outside the release folder" end
    local rest = trimmed:sub(#top + 2)
    if rest == "" then return "skip" end
    if rest == "kindleos.koplugin" then return "", "directory" end
    local plugin = "kindleos.koplugin/"
    if rest:sub(1, #plugin) == plugin then return rest:sub(#plugin + 1), mode end
    return "skip"
end

--- Check the whole zip listing. entries = { {path=, mode=, size=}, ... }.
--- Returns plan { files = { {path=, rel=, size=}, ... }, dirs = { rel, ... } } or nil, reason.
function C.plan(entries, version)
    if type(entries) ~= "table" or #entries == 0 then return nil, "the zip is empty" end
    if #entries > C.MAX_FILES + 100 then return nil, "too many entries" end
    local plan, seen, total = { files = {}, dirs = {} }, {}, 0
    for _, e in ipairs(entries) do
        local rel, kind = C.entry_target(version, e.path, e.mode)
        if rel == nil then return nil, kind end
        if rel ~= "skip" and rel ~= "" then
            if seen[rel] then return nil, "the same path twice" end
            seen[rel] = kind
            if kind == "directory" then
                plan.dirs[#plan.dirs + 1] = rel
            else
                if not is_int(e.size) or e.size < 0 or e.size > C.MAX_FILE_BYTES then return nil, "a file is too big" end
                total = total + e.size
                plan.files[#plan.files + 1] = { path = e.path, rel = rel, size = e.size }
            end
        end
    end
    if #plan.files > C.MAX_FILES then return nil, "too many files" end
    if total > C.MAX_TOTAL_BYTES then return nil, "too much data" end
    for _, need in ipairs(C.REQUIRED) do
        if seen[need] ~= "file" then return nil, "the update is missing " .. need end
    end
    -- a file may not also be needed as a folder (a/b and a/b/c)
    for rel in pairs(seen) do
        local dir = rel:match("^(.*)/[^/]*$")
        while dir do
            if seen[dir] == "file" then return nil, "a file and a folder share a name" end
            dir = dir:match("^(.*)/[^/]*$")
        end
    end
    return plan
end

return C
