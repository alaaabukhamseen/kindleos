-- PIN lock for KindleOS: asked when KindleOS opens and again after the Kindle wakes from sleep.
--
-- Only a salted SHA-256 of the PIN is kept, in its own file: <KOReader settings>/kindleos_pin.lua.
-- Forgot the PIN? Connect the Kindle to a computer by USB and delete koreader/settings/kindleos_pin.lua.
-- (This locks KindleOS. For a lock on the whole Kindle, use the Kindle's own Settings > Device Options > Passcode.)
local DataStorage = require("datastorage")
local ButtonDialog = require("ui/widget/buttondialog")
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

-- Keep PIN entry separate from the system keyboard, including paste and text prediction.
local function keypad(prompt, action, submit, cancel)
    local digits = ""
    local dialog
    local function title()
        return prompt .. "\n" .. (#digits == 0 and "—" or ("●"):rep(#digits))
    end
    local function key(digit)
        return { text = digit, callback = function()
            if #digits < 8 then
                digits = digits .. digit
                dialog:setTitle(title())
            end
        end }
    end
    dialog = ButtonDialog:new{
        name = "kindleos_pin", title = title(), title_align = "center",
        dismissable = false, modal = true,
        buttons = {
            { key("1"), key("2"), key("3") },
            { key("4"), key("5"), key("6") },
            { key("7"), key("8"), key("9") },
            { { text = _("Cancel"), callback = function()
                UIManager:close(dialog)
                if cancel then cancel() end
            end }, key("0"), { text = "⌫", callback = function()
                digits = digits:sub(1, -2)
                dialog:setTitle(title())
            end } },
            { { text = action, callback = function()
                if not Pin.valid(digits) then
                    UIManager:show(InfoMessage:new{ text = _("Enter 4 to 8 digits."), timeout = 2 })
                    return
                end
                UIManager:close(dialog)
                submit(digits)
            end } },
        },
    }
    UIManager:show(dialog)
end

function Pin.ask(on_ok, on_cancel, message)
    if not Pin.needed() then return on_ok() end
    keypad(message or _("Enter your KindleOS PIN"), _("Unlock"), function(entered)
        if Pin.check(entered) then return on_ok() end
        local left = Pin.wait_left()
        Pin.ask(on_ok, on_cancel, left > 0
            and string.format(_("Too many tries. Wait %d seconds."), left)
            or _("Wrong PIN. Try again."))
    end, on_cancel)
end

function Pin.choose(on_done)
    keypad(_("New PIN (4 to 8 digits)"), _("Next"), function(first)
        keypad(_("Enter the new PIN again"), _("Save"), function(second)
            if first ~= second then
                UIManager:show(InfoMessage:new{ text = _("The two PINs were different. Nothing was changed."), timeout = 3 })
                return
            end
            Pin.set(first)
            UIManager:show(InfoMessage:new{ text = _("PIN saved. KindleOS asks for it when it opens and after sleep."), timeout = 4 })
            if on_done then on_done() end
        end)
    end)
end

return Pin
