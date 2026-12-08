-- KindleOS > Tools: a short list of small tools. To add one: a module with open(), and a line here.
local ButtonDialog = require("ui/widget/buttondialog")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local Tools = {}

Tools.list = {
    { id = "calculator", name = _("Calculator"), open = function() require("kindleos.tools.calc_screen").open() end },
    { id = "units", name = _("Unit converter"), open = function() require("kindleos.tools.units_screen").choose() end },
    { id = "dates", name = _("Days between dates"), open = function() require("kindleos.tools.dates_screen").open() end },
    { id = "wheel", name = _("Spin the wheel"), open = function() require("kindleos.tools.wheel_screen").open() end },
    { id = "dashboard", name = _("Dashboard"), open = function() require("kindleos.tools.dashboard_screen").open() end },
    { id = "stats", name = _("Reading stats"), open = function() require("kindleos.tools.stats_screen").open() end },
    { id = "ha", name = _("Smart home (Home Assistant)"), open = function() require("kindleos.tools.ha_screen").open() end },
    { id = "battery", name = _("Battery saver"), open = function() require("kindleos.battery_ui").open() end },
    { id = "refresh", name = _("Screen refresh (less ghosting)"), open = function() require("kindleos.refresh_ui").open() end },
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
