-- PIN lock for KindleOS: asked when KindleOS opens and again after the Kindle wakes from sleep.
--
-- Only a salted SHA-256 of the PIN is kept, in its own file: <KOReader settings>/kindleos_pin.lua.
-- Forgot the PIN? Connect the Kindle to a computer by USB and delete koreader/settings/kindleos_pin.lua.
-- (This locks KindleOS. For a lock on the whole Kindle, use the Kindle's own Settings > Device Options > Passcode.)
local DataStorage = require("datastorage")
local InputDialog = require("ui/widget/inputdialog")
local InfoMessage = require("ui/widget/infomessage")
local LuaSettings = require("luasettings")
local UIManager = require("ui/uimanager")
local sha2 = require("ffi/sha2")
local _ = require("gettext")

local Pin = { unlocked = false }
Pin.MAX_TRIES = 5
Pin.WAIT_SECONDS = 30

local function store() return LuaSettings:open(DataStorage:getSettingsDir() .. "/kindleos_pin.lua") end
local function hash(salt, pin) return sha2.sha256(salt .. ":" .. pin) end

--- A PIN is 4 to 8 digits.
function Pin.valid(pin) return type(pin) == "string" and pin:match("^%d%d%d%d%d?%d?%d?%d?$") ~= nil end

function Pin.is_set() return store():readSetting("hash") ~= nil end

function Pin.set(pin)
    if not Pin.valid(pin) then return false end
    local s = store()
    local salt = sha2.sha256(tostring(os.time()) .. tostring(math.random()) .. tostring({}))
    s:saveSetting("salt", salt)
    s:saveSetting("hash", hash(salt, pin))
    s:delSetting("fails"); s:delSetting("wait_until")
    s:flush()
    Pin.unlocked = true
    return true
end

function Pin.remove()
    local s = store()
    s:delSetting("salt"); s:delSetting("hash"); s:delSetting("fails"); s:delSetting("wait_until")
    s:flush()
    Pin.unlocked = true
end

--- Seconds to wait before the next try (after too many wrong PINs), or 0.
function Pin.wait_left()
    local w = store():readSetting("wait_until") or 0
    return math.max(0, w - os.time())
end

--- true when right. Too many wrong tries in a row: a short wait.
function Pin.check(pin)
    local s = store()
    local h = s:readSetting("hash")
    if not h then return true end
    if Pin.wait_left() > 0 then return false, "wait" end
    if type(pin) == "string" and hash(s:readSetting("salt") or "", pin) == h then
        s:delSetting("fails"); s:delSetting("wait_until"); s:flush()
        Pin.unlocked = true
        return true
    end
    local fails = (s:readSetting("fails") or 0) + 1
    if fails >= Pin.MAX_TRIES then
        s:saveSetting("wait_until", os.time() + Pin.WAIT_SECONDS)
        fails = 0
    end
    s:saveSetting("fails", fails)
    s:flush()
    return false
end

--- Needs asking now?
function Pin.needed() return Pin.is_set() and not Pin.unlocked end

--- The Kindle went to sleep: ask again next time.
function Pin.lock() if Pin.is_set() then Pin.unlocked = false end end

--- Ask for the PIN. on_ok() when right; on_cancel() when the person gives up (KindleOS then closes).
function Pin.ask(on_ok, on_cancel, message)
    if not Pin.needed() then return on_ok() end
    local dialog
    local function try()
        local entered = dialog:getInputText()
        local ok, why = Pin.check(entered)
        if ok then
            UIManager:close(dialog)
            return on_ok()
        end
        UIManager:close(dialog)
        local text = _("Wrong PIN. Try again.")
        if why == "wait" or Pin.wait_left() > 0 then
            text = string.format(_("Too many wrong PINs. Wait %d seconds."), Pin.wait_left())
        end
        Pin.ask(on_ok, on_cancel, text)
    end
    dialog = InputDialog:new{
        name = "kindleos_pin",
        title = _("KindleOS is locked"),
        description = message or _("Type your PIN."),
        input_type = "number",
        text_type = "password",
        buttons = { {
            { text = _("Cancel"), id = "close", callback = function()
                UIManager:close(dialog)
                if on_cancel then on_cancel() end
            end },
            { text = _("Unlock"), is_enter_default = true, callback = try },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

--- Set or change the PIN: type it twice.
function Pin.choose(on_done)
    local first
    local dialog
    dialog = InputDialog:new{
        title = first and _("Type the new PIN again") or _("New PIN (4 to 8 digits)"),
        input_type = "number",
        text_type = "password",
        buttons = { {
            { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = _("Next"), is_enter_default = true, callback = function()
                local a = dialog:getInputText()
                UIManager:close(dialog)
                if not Pin.valid(a) then
                    return UIManager:show(InfoMessage:new{ text = _("A PIN is 4 to 8 digits."), timeout = 3 })
                end
                local again
                again = InputDialog:new{
                    title = _("Type the new PIN again"),
                    input_type = "number",
                    text_type = "password",
                    buttons = { {
                        { text = _("Cancel"), id = "close", callback = function() UIManager:close(again) end },
                        { text = _("Save"), is_enter_default = true, callback = function()
                            local b = again:getInputText()
                            UIManager:close(again)
                            if a ~= b then
                                return UIManager:show(InfoMessage:new{ text = _("The two PINs were different. Nothing was changed."), timeout = 3 })
                            end
                            Pin.set(a)
                            UIManager:show(InfoMessage:new{ text = _("PIN saved. KindleOS asks for it when it opens and after sleep."), timeout = 4 })
                            if on_done then on_done() end
                        end },
                    } },
                }
                UIManager:show(again)
                again:onShowKeyboard()
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

return Pin
