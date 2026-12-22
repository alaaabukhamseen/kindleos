local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local Pin = require("kindleos.pin")
local UIManager = require("ui/uimanager")
local function press(key)
    local dialog = assert(H.find("kindleos_pin"))
    for _, row in ipairs(dialog.buttons) do
        for _, b in ipairs(row) do
            if b.text == key then return b.callback() end
        end
    end
    error("missing keypad button")
end
H.step(0.5, function()
    H.dismiss_popups()
    Pin.choose()
    for _,key in ipairs({"0","1","2","9","⌫","3","Next","0","1","2","3","Save"}) do press(key) end
    H.check("new PIN saved", Pin.is_set(), true)
    UIManager:close(UIManager:getTopmostVisibleWidget())
    Pin.lock()
    local open = false
    Pin.ask(function() open = true end)
    for _,key in ipairs({"9","9","9","9","Unlock"}) do press(key) end
    H.check("wrong PIN keeps lock", Pin.needed(), true)
    press("0")
    H.check("digit is masked", H.find("kindleos_pin").title:find("●", 1, true) ~= nil, true)
    for _,key in ipairs({"1","2","3","Unlock"}) do press(key) end
    H.check("correct PIN opens", open, true)
    H.check("keypad closed", H.find("kindleos_pin") == nil, true)
end)
H.run()
