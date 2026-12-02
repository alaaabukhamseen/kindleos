-- Alaa OS > Tools: a short list of small tools. To add one: a module with open(), and a line here.
local ButtonDialog = require("ui/widget/buttondialog")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local Tools = {}

Tools.list = {
    { id = "calculator", name = _("Calculator"), open = function() require("alaaos.tools.calc_screen").open() end },
    { id = "units", name = _("Unit converter"), open = function() require("alaaos.tools.units_screen").choose() end },
    { id = "dates", name = _("Days between dates"), open = function() require("alaaos.tools.dates_screen").open() end },
    { id = "wheel", name = _("Spin the wheel"), open = function() require("alaaos.tools.wheel_screen").open() end },
    { id = "refresh", name = _("Screen refresh (less ghosting)"), open = function() require("alaaos.refresh_ui").open() end },
}

function Tools.open()
    local dialog
    local rows = {}
    for __, tool in ipairs(Tools.list) do
        rows[#rows + 1] = { { text = tool.name, callback = function() UIManager:close(dialog); tool.open() end } }
    end
    dialog = ButtonDialog:new{ title = _("Tools"), buttons = rows }
    UIManager:show(dialog)
    return dialog
end

return Tools
