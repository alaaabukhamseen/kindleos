-- "Copy and send to website": the copied terminal text becomes a note, and the notes sync takes it to the website's
-- Notes tab. The note is saved on the Kindle first, so nothing is lost if the Wi-Fi is off or the website is down.
local Notes = require("kindleos.notes")

local Share = {}

--- A note holds at most Notes.MAX_TEXT bytes. Long terminal text keeps its END (the newest output), cut at a letter.
--- Returns the text and whether it was shortened.
function Share.fit(text)
    local max = Notes.MAX_TEXT
    if #text <= max then return text, false end
    local start = #text - max + 1
    while start <= #text and text:byte(start) >= 0x80 and text:byte(start) < 0xC0 do start = start + 1 end
    return text:sub(start), true
end

function Share.title(now)
    return os.date("Terminal %d %b %H:%M", now or os.time())
end

--- Save the text as a new note. Returns the note (nil when the text was empty) and whether it was shortened.
function Share.save(text, now)
    text = tostring(text or "")
    local fit, trimmed = Share.fit(text)
    local note, reason = Notes.put(nil, fit, Share.title(now))
    return note, trimmed, reason
end

--- Send the notes to the website. Returns true, or false and the reason.
function Share.push()
    local Sync = require("kindleos.sync")
    if not Sync.is_configured() then return false, "not connected" end
    local ok, res, err = pcall(Notes.sync, Sync.config())
    if not ok then return false, tostring(res) end
    if not res then return false, tostring(err) end
    return true
end

return Share
