-- Talking to the website: one request function that uses the Kindle login, and plain-language error texts.
local http = require("socket.http")
local ltn12 = require("ltn12")
local socket = require("socket")
local socketutil = require("socketutil")
local U = require("kindleos.syncutil")

local Net = {}

function Net.request(cfg, method, url, opts)
    opts = opts or {}
    local chunks = {}
    local headers = { ["Accept-Encoding"] = "identity" }
    local req = {
        url = url,
        method = method,
        headers = headers,
        sink = opts.sink or ltn12.sink.table(chunks),
    }
    -- The website login is only ever sent to the website. Requests to anyone else (GitHub) are anonymous.
    if not opts.anonymous then
        req.user = U.USER
        req.password = cfg.password
    end
    -- opts.poll(): true when the person pressed Cancel. Asked for every piece that arrives; stops the request.
    if opts.poll then
        local sink, poll = req.sink, opts.poll
        req.sink = function(chunk, err)
            if poll() then return nil, "cancelled" end
            return sink(chunk, err)
        end
    end
    for k, v in pairs(opts.headers or {}) do headers[k] = v end
    if opts.body then
        headers["Content-Type"] = "application/json"
        headers["Content-Length"] = tostring(#opts.body)
        req.source = ltn12.source.string(opts.body)
    end
    socketutil:set_timeout(opts.block or 30, opts.total or 60)
    -- a thrown error must not leave the timeout set for every later request: turn it into an ordinary failure
    local ok, code, resp_headers = pcall(function() return socket.skip(1, http.request(req)) end)
    socketutil:reset_timeout()
    if not ok then code, resp_headers = "network error: " .. tostring(code), nil end
    return code, resp_headers, chunks
end

function Net.describe(code)
    if type(code) ~= "number" then return "Could not reach the website (" .. tostring(code) .. ")." end
    if code == 401 then return "Wrong password (or the website has no password set)." end
    if code == 403 then return "The website refused this password." end
    if code == 503 then return "The website is not set up yet (no password on the server)." end
    return "The website answered with error " .. code .. "."
end

return Net
