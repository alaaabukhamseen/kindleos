-- The book you were last reading, for the "Continue reading" row on the home screen.
-- KOReader keeps the path of the last opened book in its global settings; the position is in the book's sidecar.
local lfs = require("libs/libkoreader-lfs")

local Continue = {}

local function file_exists(path)
    return lfs.attributes(path, "mode") == "file"
end

--- { path =, title =, percent = 0..1 or nil, done = true/false } or nil when no book was started yet.
--- (KOReader's own quick-start guide is not a book: it must never fill this row.)
function Continue.current()
    local G = G_reader_settings
    local path = G and G:readSetting("lastfile")
    if type(path) ~= "string" or path == "" then return nil end
    if path:find("quickstart%-") then return nil end
    if not file_exists(path) then return nil end

    local name = path:match("([^/]+)$") or path
    local title = name:gsub("%.[^.]*$", "")
    local percent, done = nil, false
    pcall(function()
        local DocSettings = require("docsettings")
        if DocSettings:hasSidecarFile(path) then
            local ds = DocSettings:open(path)
            local p = ds:readSetting("percent_finished")
            if type(p) == "number" then percent = math.max(0, math.min(1, p)) end
            local summary = ds:readSetting("summary")
            done = type(summary) == "table" and summary.status == "complete"
        end
    end)
    return { path = path, title = title, percent = percent, done = done }
end

--- Open a book and remember that closing it should come back to the home screen (not the file browser).
function Continue.open(path)
    local Home = package.loaded["kindleos.home"]
    if Home then Home.return_after_reading = true end
    local ok = pcall(function() require("apps/reader/readerui"):showReader(path) end)
    -- it did not open: closing some other book later must not jump to KindleOS
    if not ok and Home then Home.return_after_reading = false end
end

return Continue
