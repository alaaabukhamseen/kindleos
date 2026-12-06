-- TEST ONLY (never copied to the Kindle). Runs the Lua script named by KINDLEOS_DEVTEST inside KOReader.
local script = os.getenv("KINDLEOS_DEVTEST")
if not script then return { disabled = true } end
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local Dev = WidgetContainer:extend{ name = "kindleosdev", is_doc_only = false }
local ran = false -- the file browser is rebuilt after a book is closed: run the script only once
function Dev:init()
    if self.ui.document or ran then return end
    ran = true
    UIManager:scheduleIn(2, function()
        local ok, err = xpcall(function() dofile(script) end, debug.traceback)
        if not ok then
            local f = io.open(os.getenv("KINDLEOS_SHOTS") .. "/report.txt", "a")
            f:write("SCRIPT ERROR: " .. tostring(err) .. "\n"); f:close()
            UIManager:quit(1)
        end
    end)
end
return Dev
