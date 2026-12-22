-- Settings > Storage: the bin, and books you could remove (finished ones and second copies).
local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local util = require("util")
local _ = require("gettext")

local S = {}

local function mb(size) return string.format("%.1f MB", (size or 0) / 1048576) end

local function finished(path)
    local done = false
    pcall(function()
        local DocSettings = require("docsettings")
        if not DocSettings:hasSidecarFile(path) then return end
        local ds = DocSettings:open(path)
        local summary = ds:readSetting("summary")
        done = (ds:readSetting("percent_finished") or 0) >= 0.99 or (type(summary) == "table" and summary.status == "complete")
    end)
    return done
end

--- { { file, why }, ... } biggest first. A "copy" has the same size and content as a book listed before it.
function S.candidates()
    local files = {}
    for __, shelf in ipairs(require("kindleos.library").shelves()) do
        for __, f in ipairs(shelf.files) do files[#files + 1] = f end
    end
    local out, by_size = {}, {}
    for __, f in ipairs(files) do
        local why
        for __, other in ipairs(by_size[f.size] or {}) do
            if util.partialMD5(other.path) == util.partialMD5(f.path) then why = string.format(_("copy of %s"), other.title); break end
        end
        by_size[f.size] = by_size[f.size] or {}
        table.insert(by_size[f.size], f)
        if not why and finished(f.path) then why = _("finished") end
        if why then out[#out + 1] = { file = f, why = why } end
    end
    table.sort(out, function(a, b) return a.file.size > b.file.size end)
    return out
end

local function show(name, title, rows)
    local d
    for __, r in ipairs(rows) do
        local run = r[1].callback
        r[1].callback = function() UIManager:close(d); if run then run() end end
    end
    rows[#rows + 1] = { { text = _("Close"), callback = function() UIManager:close(d) end } }
    d = ButtonDialog:new{ name = name, title = title, title_align = "center", buttons = rows }
    UIManager:show(d)
    return d
end

function S.open_cleaner()
    local rows = {}
    for __, c in ipairs(S.candidates()) do
        if #rows == 10 then break end
        rows[#rows + 1] = { { text = string.format("%s  (%s, %s)", c.file.title, mb(c.file.size), c.why), callback = function()
            UIManager:show(ConfirmBox:new{
                text = string.format(_("Move \"%s\" to the bin?"), c.file.title),
                ok_text = _("Delete"),
                ok_callback = function()
                    local ok, why = require("kindleos.bookfile").delete(c.file.path)
                    if not ok then UIManager:show(InfoMessage:new{ text = why }) end
                    S.open_cleaner()
                end,
            })
        end } }
    end
    local title = #rows > 0 and _("Finished books and copies\nThe space is free once the bin is emptied.") or _("No finished books or copies.")
    return show("kindleos_cleaner", title, rows)
end

function S.open_bin()
    local Bin = require("kindleos.bin")
    Bin.purge()
    local rows, total = {}, 0
    local items = Bin.items()
    for i, it in ipairs(items) do
        total = total + (it.size or 0)
        if i <= 10 then
            rows[#rows + 1] = { { text = string.format(_("Restore: %s"), it.name), callback = function()
                local ok, why = Bin.restore(it)
                if not ok then UIManager:show(InfoMessage:new{ text = why }) end
                S.open_bin()
            end } }
        end
    end
    if #items > 0 then
        rows[#rows + 1] = { { text = string.format(_("Empty the bin now (%s)"), mb(total)), callback = function()
            UIManager:show(ConfirmBox:new{
                text = string.format(_("Delete %d books for good?\n\nThis cannot be undone."), #items),
                ok_text = _("Delete"),
                ok_callback = function() Bin.purge(true) end,
            })
        end } }
    end
    local title = #items > 0 and string.format(_("Bin\nBooks are removed for good after %d days."), Bin.DAYS) or _("The bin is empty.")
    return show("kindleos_bin", title, rows)
end

return S
