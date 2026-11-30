-- TEST ONLY (never copied to the Kindle). Runs the Lua script named by ALAAOS_DEVTEST inside KOReader.
local script = os.getenv("ALAAOS_DEVTEST")
if not script then return { disabled = true } end
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local Dev = WidgetContainer:extend{ name = "alaaosdev", is_doc_only = false }
function Dev:init()
    if self.ui.document then return end
    UIManager:scheduleIn(2, function()
        local ok, err = xpcall(function() dofile(script) end, debug.traceback)
        if not ok then
            local f = io.open(os.getenv("ALAAOS_SHOTS") .. "/report.txt", "a")
            f:write("SCRIPT ERROR: " .. tostring(err) .. "\n"); f:close()
            UIManager:quit(1)
        end
    end)
end
return Dev
