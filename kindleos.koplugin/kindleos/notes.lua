-- Notes: written on the Kindle or on the website, merged by id (the newest edit wins). A deleted note stays
-- as a "tombstone" for 60 days so the other side learns about the deletion. The rules are the same as the website's
-- (lib/notes.js there): everything that arrives from the website is checked here before it is kept.
local DataStorage = require("datastorage")
local JSON = require("json")
local LuaSettings = require("luasettings")
local Net = require("kindleos.net")

local Notes = {}

Notes.MAX_NOTES, Notes.MAX_TEXT, Notes.MAX_TITLE = 300, 20000, 120
local KEEP_DELETED = 60 * 24 * 3600

local function store() return LuaSettings:open(DataStorage:getSettingsDir() .. "/kindleos_notes.lua") end

--- Cut to at most n bytes without leaving half of a letter at the end (Arabic and other letters use several bytes).
local function cut(s, n)
    if #s <= n then return s end
    s = s:sub(1, n)
    while #s > 0 do
        local last = s:byte(#s)
        if last < 0x80 then break end -- plain letter: complete
        if last >= 0xC0 then s = s:sub(1, #s - 1); break end -- the first byte of a letter whose rest was cut off
        -- a continuation byte: look back for the first byte, drop the letter if it is incomplete
        local i = #s
        while i > 1 and s:byte(i) >= 0x80 and s:byte(i) < 0xC0 do i = i - 1 end
        local first = s:byte(i)
        local need = first >= 0xF0 and 4 or first >= 0xE0 and 3 or first >= 0xC0 and 2 or 1
        if #s - i + 1 < need then s = s:sub(1, i - 1) end
        break
    end
    return s
end

local function strip_controls(s) return (s:gsub("[%z\1-\8\11\12\14-\31\127]", "")) end

--- A note from outside, checked: { id, title, text, updated, deleted } or nil.
function Notes.clean(n)
    if type(n) ~= "table" then return nil end
    if type(n.id) ~= "string" or #n.id < 6 or #n.id > 40 or n.id:find("[^%w_%-]") then return nil end
    local u = n.updated
    if type(u) ~= "number" or u ~= math.floor(u) or u < 0 or u > 4102444800 then return nil end
    local deleted = n.deleted == true
    local title = type(n.title) == "string" and cut(strip_controls(n.title), Notes.MAX_TITLE) or ""
    local text = type(n.text) == "string" and cut(strip_controls(n.text), Notes.MAX_TEXT) or ""
    return { id = n.id, title = title, text = deleted and "" or text, updated = u, deleted = deleted }
end

--- Merge two lists. Same id: the larger `updated` wins; on a tie a deletion wins.
function Notes.merge(a, b, now)
    now = now or os.time()
    local by_id = {}
    for __, list in ipairs({ a or {}, b or {} }) do
        for __, raw in ipairs(list) do
            local n = Notes.clean(raw)
            if n then
                -- a date far in the future must not make a note impossible to ever change again (same rule as the website)
                n.updated = math.min(n.updated, now + 24 * 3600)
                local old = by_id[n.id]
                if not old or n.updated > old.updated or (n.updated == old.updated and n.deleted and not old.deleted) then by_id[n.id] = n end
            end
        end
    end
    local live, dead = {}, {}
    for __, n in pairs(by_id) do
        if not n.deleted then live[#live + 1] = n
        elseif now - n.updated < KEEP_DELETED then dead[#dead + 1] = n end
    end
    local function newest(x, y) if x.updated ~= y.updated then return x.updated > y.updated end return x.id < y.id end
    table.sort(live, newest)
    table.sort(dead, newest)
    local out = {}
    for i = 1, math.min(#live, Notes.MAX_NOTES) do out[#out + 1] = live[i] end
    for i = 1, math.min(#dead, 200) do out[#out + 1] = dead[i] end
    return out, #live > Notes.MAX_NOTES
end

function Notes.all()
    local list = store():readSetting("notes")
    return type(list) == "table" and list or {}
end

local function save(list)
    local s = store()
    s:saveSetting("notes", list)
    s:flush()
end

--- Notes you can see, newest first.
function Notes.list()
    local out = {}
    for __, n in ipairs(Notes.all()) do if not n.deleted then out[#out + 1] = n end end
    table.sort(out, function(x, y) if x.updated ~= y.updated then return x.updated > y.updated end return x.id < y.id end)
    return out
end

local counter = 0
local function new_id()
    counter = counter + 1
    math.randomseed(os.time() + counter * 7919 + math.floor((os.clock() * 1e6) % 1e6))
    local chars, id = "abcdefghijklmnopqrstuvwxyz0123456789", "k"
    for __ = 1, 11 do local i = math.random(#chars); id = id .. chars:sub(i, i) end
    return id
end

--- The first line of the text, shortened: used as the title of a note that has none.
function Notes.title_from(text)
    local line = (text:match("^%s*([^\n]*)") or ""):gsub("%s+$", "")
    return cut(line, 60)
end

--- Save a note (id = nil for a new one). Returns the saved note, or nil when it was empty.
function Notes.put(id, text, title)
    text = strip_controls(text or "")
    if text:match("^%s*$") and (title or "") == "" then return nil, "Enter some text before saving." end
    if #text > Notes.MAX_TEXT then return nil, "This note exceeds 20,000 bytes. Split it into shorter notes." end
    local list = Notes.all()
    local note
    for __, n in ipairs(list) do if n.id == id then note = n end end
    local t = (title and title ~= "") and title or (note and note.title ~= "" and note.title) or Notes.title_from(text)
    local updated = math.max(os.time(), note and note.updated + 1 or 0)
    local fresh = Notes.clean({ id = id or new_id(), title = t, text = text, updated = updated, deleted = false })
    if not fresh then return nil end
    local merged, full = Notes.merge(list, { fresh })
    if full then return nil, "Your notebook is full. Free space before adding another note." end
    if fresh.updated > os.time() + 24 * 3600 then return nil, "Check the date and time before saving this edit." end
    save(merged)
    return fresh
end

function Notes.remove(id)
    local list = Notes.all()
    for __, n in ipairs(list) do
        if n.id == id then
            save(Notes.merge(list, { { id = id, title = n.title, text = "", updated = math.max(os.time(), n.updated), deleted = true } }))
            return true
        end
    end
    return false
end

--- Fetch the website's notes, merge them with ours, send back what is newer here. Returns counts, or nil + a message.
function Notes.sync(cfg)
    local code, __, chunks = Net.request(cfg, "GET", cfg.server .. "/api/notes", { block = 20, total = 60 })
    if code == 404 then return nil, "this website has no notes yet (update the website)" end
    if code ~= 200 then return nil, Net.describe(code) end
    local ok, doc = pcall(JSON.decode, table.concat(chunks))
    if not ok or type(doc) ~= "table" or type(doc.notes) ~= "table" then return nil, "the website's notes could not be read" end
    local remote = {}
    for __, raw in ipairs(doc.notes) do
        local n = Notes.clean(raw)
        if n then remote[#remote + 1] = n end
    end
    local before = Notes.all()
    local merged, full = Notes.merge(before, remote)
    if full then return nil, "The combined notebook exceeds 300 notes. Free space before syncing." end
    -- what the website does not have yet, or has an older version of
    local remote_by_id = {}
    for __, n in ipairs(remote) do remote_by_id[n.id] = n end
    local to_send, new_here = {}, 0
    for __, n in ipairs(merged) do
        local r = remote_by_id[n.id]
        if not r or r.updated < n.updated or (r.updated == n.updated and n.deleted and not r.deleted) then to_send[#to_send + 1] = n end
    end
    local local_by_id = {}
    for __, n in ipairs(before) do local_by_id[n.id] = n end
    for __, n in ipairs(merged) do
        local l = local_by_id[n.id]
        if not n.deleted and (not l or l.updated < n.updated) then new_here = new_here + 1 end
    end
    save(merged)
    if #to_send > 0 then
        local body = JSON.encode({ notes = to_send })
        local pc = Net.request(cfg, "POST", cfg.server .. "/api/notes", { body = body, block = 20, total = 60 })
        if pc ~= 200 then return nil, "could not send your notes (" .. Net.describe(pc) .. ")" end
    end
    return { received = new_here, sent = #to_send }
end

return Notes
