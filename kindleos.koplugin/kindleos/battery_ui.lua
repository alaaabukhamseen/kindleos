-- Tools > Battery saver
local Battery = require("kindleos.battery")
local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local UI = {}

function UI.open()
    local dialog
    local current = Battery.mode()
    local function choose(mode)
        UIManager:close(dialog)
        Battery.set(mode)
        UIManager:show(ConfirmBox:new{
            text = _("Saved. The sleep timers start working after KOReader restarts. Restart now?"),
            ok_text = _("Restart now"), cancel_text = _("Later"),
            ok_callback = function() UIManager:restartKOReader() end,
        })
    end
    local rows = {
        { { text = (current == "normal" and "✓  " or "    ") .. _("Normal (KOReader's own settings)"), callback = function() choose("normal") end } },
    }
    for __, id in ipairs(Battery.ORDER) do
        local p = Battery.PROFILES[id]
        rows[#rows + 1] = { { text = (current == id and "✓  " or "    ") .. _(p.name), callback = function() choose(id) end } }
    end
    rows[#rows + 1] = { { text = _("Close"), callback = function() UIManager:close(dialog) end } }
    local lines = {}
    for __, id in ipairs(Battery.ORDER) do lines[#lines + 1] = _(Battery.PROFILES[id].name) .. ": " .. _(Battery.PROFILES[id].info) end
    dialog = ButtonDialog:new{ title = _("Battery saver") .. "\n" .. table.concat(lines, "\n"), buttons = rows }
    UIManager:show(dialog)
    return dialog
end

return UI
