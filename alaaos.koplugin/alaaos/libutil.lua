-- Pure helpers for My library (no screen code, so they can be tested without KOReader):
-- grouping files into series, sorting, searching and paging.
local U = {}

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

--- "One Piece ch 12" -> "One Piece", "Dune (2)" -> "Dune", "Dune" -> nil (no number, not part of a series).
function U.series_name(title)
    local t = trim(title)
    local before = t
    -- a trailing number, with its separators: " 12", " #12", "_12", "-12", " (12)"
    t = t:gsub("%s*%(%d+%)$", "")
    if t == before then t = t:gsub("%s*[#_%-%.:,]*%s*%d+[%a]?$", "") end
    if t == before then return nil end
    -- the word in front of the number: "ch", "chapter", "vol", "volume", "part", "ep", "episode", "v", "c"
    local lower = t:lower()
    for _, w in ipairs({ "chapter", "volume", "episode", "part", "vol", "ch", "ep", "v", "c" }) do
        if lower:sub(-#w) == w and (#t == #w or t:sub(-#w - 1, -#w - 1):match("[%s_%-%.]")) then
            t = t:sub(1, #t - #w)
            break
        end
    end
    t = trim((t:gsub("[%s_%-:,%.]+$", "")))
    if #t < 2 then return nil end
    return t
end

local function natural_key(s)
    return (s:lower():gsub("%d+", function(d) return string.format("%012d", tonumber(d)) end))
end
function U.natural(a, b) return natural_key(a) < natural_key(b) end

--- Turn a list of files {title=, path=, ...} into entries:
---   { kind = "book", title =, file = f }   or   { kind = "series", title = "One Piece", files = {...}, count = n }
--- Files that share a series name (two or more) become one "series" entry.
function U.group(files)
    local by_key, order = {}, {}
    for _, f in ipairs(files) do
        local name = U.series_name(f.title)
        local key = name and name:lower()
        if key then
            if not by_key[key] then by_key[key] = { name = name, files = {} }; order[#order + 1] = key end
            local list = by_key[key].files
            list[#list + 1] = f
        end
    end
    local entries, in_series = {}, {}
    for _, key in ipairs(order) do
        local g = by_key[key]
        if #g.files >= 2 then
            table.sort(g.files, function(a, b) return U.natural(a.title, b.title) end)
            entries[#entries + 1] = { kind = "series", title = g.name, files = g.files, count = #g.files }
            for _, f in ipairs(g.files) do in_series[f] = true end
        end
    end
    for _, f in ipairs(files) do
        if not in_series[f] then entries[#entries + 1] = { kind = "book", title = f.title, file = f } end
    end
    return entries
end

U.SORTS = { "title", "newest", "read" }
U.SORT_LABELS = { title = "A-Z", newest = "Newest", read = "Last read" }

--- Sort entries. info(file) -> { mtime =, last_read = } (numbers, may be nil). A series uses its most recent file.
function U.sort(entries, mode, info)
    info = info or function() return {} end
    local function stamp(e, field)
        local best = 0
        for _, f in ipairs(e.files or { e.file }) do
            best = math.max(best, (info(f) or {})[field] or 0)
        end
        return best
    end
    local function by_title(a, b) return U.natural(a.title, b.title) end
    local keyed = {}
    for _, e in ipairs(entries) do keyed[#keyed + 1] = e end
    if mode == "newest" or mode == "read" then
        local field = mode == "newest" and "mtime" or "last_read"
        local cache = {}
        for _, e in ipairs(keyed) do cache[e] = stamp(e, field) end
        table.sort(keyed, function(a, b)
            if cache[a] ~= cache[b] then return cache[a] > cache[b] end
            return by_title(a, b)
        end)
    else
        table.sort(keyed, by_title)
    end
    return keyed
end

--- Keep what matches the search words (every word must appear in the title; case does not matter).
--- A series stays when its name or any of its books match, and then shows only the matching books.
function U.filter(entries, query)
    query = trim(query or ""):lower()
    if query == "" then return entries end
    local words = {}
    for w in query:gmatch("%S+") do words[#words + 1] = w end
    local function matches(text)
        text = text:lower()
        for _, w in ipairs(words) do
            if not text:find(w, 1, true) then return false end
        end
        return true
    end
    local out = {}
    for _, e in ipairs(entries) do
        if e.kind == "book" then
            if matches(e.title) then out[#out + 1] = e end
        else
            local hit = {}
            for _, f in ipairs(e.files) do if matches(f.title) or matches(e.title) then hit[#hit + 1] = f end end
            if #hit > 0 then out[#out + 1] = { kind = "series", title = e.title, files = hit, count = #hit } end
        end
    end
    return out
end

--- { items = {...this page...}, page =, pages = } (page is clamped into range).
function U.page(list, per_page, page)
    local pages = math.max(1, math.ceil(#list / per_page))
    page = math.max(1, math.min(pages, page or 1))
    local items = {}
    for i = (page - 1) * per_page + 1, math.min(#list, page * per_page) do items[#items + 1] = list[i] end
    return { items = items, page = page, pages = pages }
end

--- Two letters for the placeholder cover: "One Piece" -> "OP", "dune" -> "D".
function U.initials(title)
    local out = ""
    for word in title:gmatch("%S+") do
        local ch = word:match("^[%z\1-\127\194-\244][\128-\191]*")
        if ch and ch:match("[%w\128-\255]") then out = out .. ch end
        if #out >= 6 then break end
    end
    -- at most two letters (a multi-byte letter counts as one)
    local letters = {}
    for ch in out:gmatch("[%z\1-\127\194-\244][\128-\191]*") do letters[#letters + 1] = ch end
    return (table.concat({ letters[1] or "?", letters[2] or "" })):upper()
end

return U
