-- Checks the Kindle makes on everything that comes from the website. Pure Lua (no KOReader needed),
-- so it can be tested on its own. The Kindle never trusts the website blindly: a wrong or hacked
-- website must not be able to write outside the library folders, replace files, or change settings
-- that are not in the list the plugin ships with.
local U = {}

U.USER = "kindle"
U.MAX_FILE_BYTES = 3.5 * 1024 * 1024 * 1024 -- the Kindle's storage cannot hold bigger files
U.SYNC_SHELVES = { books = true, manga = true, wallpapers = true }

local function is_int(v)
    return type(v) == "number" and v == math.floor(v) and v == v
end

--- A file name that is safe to create inside a folder of ours: no folders, no tricks.
function U.safe_name(name)
    if type(name) ~= "string" then return false, "name is not text" end
    if #name == 0 or #name > 200 then return false, "name has a bad length" end
    if name:find("[%c/\\]") or name:find("\127", 1, true) then return false, "name has forbidden characters" end
    if name:sub(1, 1) == "." then return false, "name starts with a dot" end
    if name:sub(-5) == ".part" then return false, "name ends with .part" end
    return true
end

--- "my-site.vercel.app" -> "https://my-site.vercel.app"; refuses anything that is not a plain web address.
function U.normalize_server(input)
    if type(input) ~= "string" then return nil, "Type the website address." end
    local s = input:gsub("^%s+", ""):gsub("%s+$", "")
    if s == "" then return nil, "Type the website address." end
    s = s:gsub("^(%a+)(://)", function(scheme, colon) return scheme:lower() .. colon end)
    if not s:find("^https?://") then s = "https://" .. s end
    s = s:gsub("/+$", "")
    local scheme, rest = s:match("^(https?)://(.+)$")
    if not rest or rest:find("[@%s?#]") then return nil, "That does not look like a website address." end
    if rest:find("/") then return nil, "Use just the address, for example https://your-site.vercel.app" end
    if not rest:find("^[%w][%w%.%-]*[%w]?:?%d*$") then return nil, "That does not look like a website address." end
    return scheme .. "://" .. rest
end

--- Percent-encode one path segment (file names can contain spaces and non-English letters).
function U.escape_segment(s)
    return (s:gsub("[^%w%-%._~]", function(c) return string.format("%%%02X", c:byte()) end))
end

--- The download address is built here from the address the user typed; the address inside the manifest is ignored.
function U.file_url(server, shelf, name)
    return server .. "/api/files/" .. shelf .. "/" .. U.escape_segment(name)
end

--- One entry of the manifest's file list. Returns true, or false + reason.
function U.check_file(f)
    if type(f) ~= "table" then return false, "not an entry" end
    if type(f.shelf) ~= "string" or not U.SYNC_SHELVES[f.shelf] then return false, "unknown shelf" end
    local ok, why = U.safe_name(f.name)
    if not ok then return false, why end
    if not is_int(f.size) or f.size < 0 or f.size > U.MAX_FILE_BYTES then return false, "bad size" end
    -- optional: a SHA-256 of the file, so a damaged download is noticed (older websites send none)
    if f.sha256 ~= nil then
        if type(f.sha256) ~= "string" or #f.sha256 ~= 64 or not f.sha256:match("^[0-9a-f]+$") then
            return false, "bad checksum"
        end
    end
    return true
end

local MODES = { keep = true, random = true, order = true, single = true, normal = true }

--- The overall shape of the manifest. Returns true, or false + reason.
function U.check_manifest(m)
    if type(m) ~= "table" then return false, "the website sent something unexpected" end
    if type(m.revision) ~= "string" or #m.revision == 0 or #m.revision > 64 then return false, "no revision" end
    if type(m.settings) ~= "table" then return false, "no settings" end
    if type(m.wallpaper) ~= "table" or not MODES[m.wallpaper.mode] then return false, "bad wallpaper setting" end
    if m.wallpaper.mode == "single" and type(m.wallpaper.single) ~= "string" then return false, "bad wallpaper setting" end
    if type(m.files) ~= "table" then return false, "no file list" end
    if #m.files > 5000 then return false, "too many files" end
    -- optional: the fingerprint of the games' words (the words themselves are checked separately when downloaded)
    if m.wordpacks ~= nil then
        if type(m.wordpacks) ~= "table" or type(m.wordpacks.revision) ~= "string"
            or #m.wordpacks.revision == 0 or #m.wordpacks.revision > 64 then
            return false, "bad word packs"
        end
    end
    -- optional: the weather for the status panel (the website fetches it; the Kindle only stores it)
    if m.weather ~= nil then
        local is_none = type(m.weather) == "table" and m.weather.none == true
        if not is_none and not require("kindleos.weather").clean(m.weather) then
            return false, "bad weather"
        end
    end
    return true
end

--- Check one setting against its entry in the schema. Returns true, cleaned value | false, reason.
function U.validate_setting(def, v)
    if def.type == "toggle" then
        if type(v) ~= "boolean" then return false, "must be on or off" end
        return true, v
    elseif def.type == "number" then
        if not is_int(v) or v < def.min or v > def.max then return false, "out of range" end
        return true, v
    elseif def.type == "choice" then
        for _, c in ipairs(def.choices) do
            if c.value == v then return true, v end
        end
        return false, "not an allowed choice"
    end
    return false, "unknown kind of setting"
end

--- "5 min ago", "2 h ago" ... from a number of seconds.
function U.ago(seconds)
    if type(seconds) ~= "number" or seconds < 0 then return "just now" end
    if seconds < 60 then return "just now" end
    if seconds < 3600 then return string.format("%d min ago", math.floor(seconds / 60)) end
    if seconds < 86400 then return string.format("%d h ago", math.floor(seconds / 3600)) end
    local days = math.floor(seconds / 86400)
    return string.format("%d day%s ago", days, days == 1 and "" or "s")
end

--- "https://my-site.vercel.app" -> "my-site.vercel.app"
function U.host_of(server)
    if type(server) ~= "string" then return nil end
    return (server:gsub("^https?://", ""))
end

--- Plain-language summary of a sync result, one line per item.
--- "35 of 125 MB  -  1.8 MB/s  -  about 50 s left" (got_now: bytes in this sync so far, secs: time it took)
function U.progress_line(done, size, got_now, secs)
    local MB = 1048576
    local line = string.format("%.0f of %.0f MB", done / MB, size / MB)
    if size < 10 * MB then line = string.format("%.1f of %.1f MB", done / MB, size / MB) end
    if secs and secs >= 2 and got_now and got_now > 0 then
        local speed = got_now / secs
        local left = (size - done) / speed
        line = line .. string.format("  -  %.1f MB/s", speed / MB)
        if left >= 90 then line = line .. string.format("  -  about %d min left", math.floor(left / 60 + 0.5))
        else line = line .. string.format("  -  about %d s left", math.max(1, math.floor(left + 0.5))) end
    end
    return line
end

function U.summary_lines(r)
    local lines = {}
    local function add(s) lines[#lines + 1] = s end
    if r.error then
        add(r.error)
        return lines
    end
    if r.cancelled then
        add("Stopped: you pressed Cancel. Finished files are kept; an unfinished download continues at the next sync.")
    end
    local n = #r.downloaded
    add(n == 0 and "No new files." or string.format("%d new file%s: %s%s", n, n == 1 and "" or "s",
        table.concat(r.downloaded, ", ", 1, math.min(n, 5)), n > 5 and ", ..." or ""))
    if #r.skipped > 0 then add(string.format("%d already on the Kindle.", #r.skipped)) end
    if #r.applied > 0 then add("Settings changed now: " .. table.concat(r.applied, ", ")) end
    if #r.later > 0 then add("Used from next time: " .. table.concat(r.later, ", ")) end
    if #r.restart_needed > 0 then add("Needs a KOReader restart: " .. table.concat(r.restart_needed, ", ")) end
    if r.wallpaper then add("Sleep screen: " .. r.wallpaper) end
    if r.notes_line then add(r.notes_line) end
    for _, f in ipairs(r.failed) do add("Problem: " .. f.name .. ": " .. f.error) end
    return lines
end

return U
