-- Tools > Screen refresh: pick a screen, then say when it should flash to clear ghosting.
local ButtonDialog = require("ui/widget/buttondialog")
local Refresh = require("kindleos.refresh")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local UI = {}

local function screen_dialog(screen)
    local dialog
    local function reopen()
        UIManager:close(dialog)
        screen_dialog(screen)
    end
    local cfg = Refresh.get(screen.id)
    local rows = {
        { { text = (cfg.open and "✓  " or "    ") .. _("Flash the whole screen when it opens"), callback = function()
            Refresh.set(screen.id, "open", not cfg.open)
            reopen()
        end } },
    }
    if not screen.no_every then
        local row = {}
        for __, n in ipairs(Refresh.EVERY) do
            row[#row + 1] = { text = (cfg.every == n and "✓ " or "") .. (n == 0 and _("Never") or tostring(n)), callback = function()
                Refresh.set(screen.id, "every", n)
                reopen()
            end }
        end
        rows[#rows + 1] = { { text = _("Flash after this many updates while in use:"), enabled = false } }
        rows[#rows + 1] = row
    end
    rows[#rows + 1] = { { text = _("Back"), callback = function() UIManager:close(dialog); UI.open() end } }
    dialog = ButtonDialog:new{ title = screen.name, buttons = rows }
    UIManager:show(dialog)
    return dialog
end

function UI.open()
    local dialog
    local rows = {}
    for __, s in ipairs(Refresh.SCREENS) do
        rows[#rows + 1] = { { text = s.name .. "\n" .. Refresh.summary(s.id), align = "left", callback = function()
            UIManager:close(dialog)
            screen_dialog(s)
        end } }
    end
    dialog = ButtonDialog:new{ title = _("Screen refresh (less ghosting)"), buttons = rows }
    UIManager:show(dialog)
    return dialog
end

UI.screen_dialog = screen_dialog
return UI
