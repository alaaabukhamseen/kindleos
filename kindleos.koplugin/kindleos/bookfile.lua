-- Delete or rename a book on the Kindle (My library: hold a book for about 3 seconds).
-- Does what KOReader's own file browser does: the book's reading position and notes (its ".sdr" folder) move
-- with a rename and go with a delete, and KOReader's history and collections are kept right.
local lfs = require("libs/libkoreader-lfs")

local B = {}

local function each(fn) pcall(fn) end

-- tell the sync that this book left its place on purpose
local function forget(path, size)
    each(function() require("kindleos.sync").forget_book(path, size) end)
end

--- The name a rename would give: the extension is kept when it is left out. Returns name or nil + reason.
function B.new_name(old_path, typed)
    if type(typed) ~= "string" then return nil, "no name" end
    local name = typed:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return nil, "The name is empty." end
    if name:find("[/\\%c]") then return nil, "A name cannot contain / or \\." end
    if name:sub(1, 1) == "." then return nil, "A name cannot start with a dot." end
    if #name > 200 then return nil, "The name is too long." end
    local ext = old_path:match("(%.[^./]+)$") or ""
    if ext ~= "" and name:sub(-#ext):lower() ~= ext:lower() then name = name .. ext end
    return name
end

--- Rename a book in its folder. Returns new_path or nil + reason. Never replaces another file.
function B.rename(path, typed)
    local name, why = B.new_name(path, typed)
    if not name then return nil, why end
    local dir = path:match("^(.*)/[^/]*$") or "."
    local dest = dir .. "/" .. name
    if dest == path then return path end
    if lfs.attributes(dest, "mode") then return nil, "A file with this name is already there." end
    local size = lfs.attributes(path, "size")
    local ok, err = os.rename(path, dest)
    if not ok then return nil, "Could not rename: " .. tostring(err) end
    forget(path, size)
    each(function() require("docsettings").updateLocation(path, dest) end)
    each(function() require("readhistory"):updateItem(path, dest) end)
    each(function() require("readcollection"):updateItem(path, dest) end)
    each(function() require("ui/widget/booklist").resetBookInfoCache(path) end)
    return dest
end

--- Move a book to another folder (the other shelf), with its reading position. Returns new_path or nil + reason.
function B.move(path, dir)
    local name = path:match("([^/]+)$")
    local dest = dir .. "/" .. name
    if dest == path then return path end
    if lfs.attributes(dest, "mode") then return nil, "A file with this name is already there." end
    require("util").makePath(dir)
    local size = lfs.attributes(path, "size")
    local ok, err = os.rename(path, dest)
    if not ok then return nil, "Could not move: " .. tostring(err) end
    forget(path, size)
    each(function() require("docsettings").updateLocation(path, dest) end)
    each(function() require("readhistory"):updateItem(path, dest) end)
    each(function() require("readcollection"):updateItem(path, dest) end)
    each(function() require("ui/widget/booklist").resetBookInfoCache(path) end)
    return dest
end

--- Delete a book for good (and its reading position). Returns true or nil + reason.
function B.delete(path)
    if lfs.attributes(path, "mode") ~= "file" then return nil, "The book is not there any more." end
    local size = lfs.attributes(path, "size")
    local ok, err = os.remove(path)
    if not ok then return nil, "Could not delete: " .. tostring(err) end
    forget(path, size)
    each(function() require("ui/widget/booklist").resetBookInfoCache(path) end)
    each(function() require("docsettings").updateLocation(path) end) -- removes the .sdr folder
    each(function() require("readhistory"):fileDeleted(path) end)
    each(function() require("readcollection"):removeItem(path) end)
    return true
end

return B
