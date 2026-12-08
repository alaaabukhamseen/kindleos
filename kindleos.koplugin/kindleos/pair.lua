-- Pairing with a shared KindleOS website that has no password: the Kindle asks for a code and shows it, you type the
-- code on the website, and the Kindle then receives its own secret key (used like a password from then on).
local JSON = require("json")
local Net = require("kindleos.net")

local Pair = {}

--- "ABCD2345" -> "ABCD-2345" (what the screen shows)
function Pair.pretty(code)
    code = tostring(code or "")
    return #code == 8 and (code:sub(1, 4) .. "-" .. code:sub(5)) or code
end

local function post(server, path, body)
    local code, __, chunks = Net.request({}, "POST", server .. path, { anonymous = true, body = JSON.encode(body or {}), block = 15, total = 30 })
    if type(code) ~= "number" then return nil, Net.describe(code) end
    local ok, data = pcall(JSON.decode, table.concat(chunks))
    if not ok or type(data) ~= "table" then data = {} end
    return code, data
end

--- Ask the website for a code. Returns { code =, token = } or nil and a message.
function Pair.start(server)
    local code, data = post(server, "/api/pair/start")
    if not code then return nil, data end
    if code == 404 then return nil, "This website does not do pairing. Use the website address and password instead." end
    if code == 429 then return nil, "Too many tries. Wait a few minutes." end
    if code ~= 200 or type(data.code) ~= "string" or type(data.pollToken) ~= "string" then
        return nil, Net.describe(code)
    end
    return { code = data.code, token = data.pollToken }
end

--- Has the code been typed on the website yet? Returns "pending", or the new key, or nil and a message
--- (third result "expired" when the code ran out and a new one is needed).
function Pair.poll(server, session)
    local code, data = post(server, "/api/pair/poll", { code = session.code, pollToken = session.token })
    if not code then return nil, data end
    if code == 200 and data.pending then return "pending" end
    if code == 200 and type(data.key) == "string" and data.key:match("^%x+$") and #data.key == 64 then return data.key end
    if code == 410 then return nil, "The code ran out. Start again to get a new one.", "expired" end
    if code == 429 then return "pending" end -- too many questions for a moment: just ask again later
    return nil, Net.describe(code)
end

return Pair
