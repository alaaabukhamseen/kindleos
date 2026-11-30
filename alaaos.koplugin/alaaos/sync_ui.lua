-- Alaa OS > Sync with my website
local ButtonDialog = require("ui/widget/buttondialog")
local InfoMessage = require("ui/widget/infomessage")
local MultiInputDialog = require("ui/widget/multiinputdialog")
local NetworkMgr = require("ui/network/manager")
local Notification = require("ui/widget/notification")
local Sync = require("alaaos.sync")
local TextViewer = require("ui/widget/textviewer")
local U = require("alaaos.syncutil")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local UI = {}

function UI.status_text()
    local c = Sync.config()
    local lines = {}
    lines[#lines + 1] = c.server and (_("Website: ") .. c.server) or _("Not set up yet.")
    if c.last_time then lines[#lines + 1] = _("Last sync: ") .. os.date("%Y-%m-%d %H:%M", c.last_time) end
    return table.concat(lines, "\n")
end

function UI.setup()
    local c = Sync.config()
    local dialog
    dialog = MultiInputDialog:new{
        title = _("Connect to your website"),
        fields = {
            { text = c.server or "", hint = _("Website address, like my-site.vercel.app") },
            { text = c.password or "", hint = _("Kindle password"), text_type = "password" },
        },
        buttons = { {
            { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = _("Save"), callback = function()
                local f = dialog:getFields()
                local ok, err = Sync.set_credentials(f[1], f[2])
                if not ok then
                    UIManager:show(InfoMessage:new{ text = err })
                    return
                end
                UIManager:close(dialog)
                UI.open()
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

--- Run a sync with on-screen progress. opts.silent: no messages unless something needs attention.
function UI.run(opts)
    opts = opts or {}
    local shown
    local function say(text)
        if opts.silent then return end
        if shown then UIManager:close(shown) end
        shown = InfoMessage:new{ text = text }
        UIManager:show(shown)
        UIManager:forceRePaint()
    end
    say(_("Syncing with your website..."))
    local result = Sync.run(function(p)
        if p.stage == "file" then say(string.format(_("Downloading %d of %d:\n%s"), p.i, p.n, p.name)) end
    end)
    if shown then UIManager:close(shown) end

    local needs_attention = result.error or #result.failed > 0 or #result.restart_needed > 0
    if opts.silent and not needs_attention then
        if #result.downloaded > 0 then
            UIManager:show(Notification:new{ text = string.format(_("Alaa OS: %d new file(s) from your website"), #result.downloaded) })
        end
        return result
    end
    local lines = U.summary_lines(result)
    for _, n in ipairs(result.notes or {}) do lines[#lines + 1] = n end
    UIManager:show(TextViewer:new{
        title = result.error and _("Sync did not work") or (result.ok and _("Sync done") or _("Sync finished with problems")),
        text = table.concat(lines, "\n"),
        width = math.floor(require("device").screen:getWidth() * 0.9),
    })
    if #result.restart_needed > 0 then
        UIManager:askForRestart(_("Some settings need KOReader to restart. Restart now?"))
    end
    return result
end

function UI.sync_now()
    if not Sync.is_configured() then return UI.setup() end
    NetworkMgr:runWhenOnline(function() UI.run() end)
end

function UI.open()
    local dialog
    dialog = ButtonDialog:new{
        title = _("Sync with my website") .. "\n" .. UI.status_text(),
        title_align = "center",
        buttons = {
            { { text = _("Sync now"), callback = function() UIManager:close(dialog); UI.sync_now() end } },
            { { text = _("Set up (address and password)"), callback = function() UIManager:close(dialog); UI.setup() end } },
            { { text = _("What happened last time"), callback = function()
                UIManager:close(dialog)
                local c = Sync.config()
                UIManager:show(TextViewer:new{ title = _("Last sync"), text = c.last_text or _("Nothing yet.") })
            end } },
            { { text = _("Close"), callback = function() UIManager:close(dialog) end } },
        },
    }
    UIManager:show(dialog)
end

return UI
