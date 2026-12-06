-- The terminal sessions (tabs). They live here, not in the screen: hiding the terminal screen leaves every shell running,
-- and opening it again shows the same tabs with the same text. One timer reads the output of all the shells.
local Emu = require("kindleos.term.emu")
local Pty = require("kindleos.term.pty")
local UIManager = require("ui/uimanager")

local Manager = {
    sessions = {},   -- { emu =, pty =, exited =, view_offset =, unread =, title = }
    active = 1,
    screen = nil,    -- the terminal screen, while it is showing
    MAX = 6,
}

local timer_set = false

local function terminfo_dir()
    local here = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "."
    local lfs = require("libs/libkoreader-lfs")
    local dir = here .. "/terminfo"
    if lfs.attributes(dir, "mode") == "directory" then return dir end
end

function Manager.visible()
    return Manager.screen ~= nil and not Manager.screen.closed
end

function Manager.current()
    return Manager.sessions[Manager.active]
end

--- Start a shell in a new tab and make it the active one. Returns the session, or nil and a message.
function Manager.new_session(cols, rows, opts)
    opts = opts or {}
    if #Manager.sessions >= Manager.MAX then return nil, "Too many tabs (" .. Manager.MAX .. " at most)." end
    local lfs = require("libs/libkoreader-lfs")
    local cwd = opts.cwd or "/mnt/us"
    if lfs.attributes(cwd, "mode") ~= "directory" then cwd = os.getenv("HOME") or "/" end
    local pty, err = Pty.open{ cols = cols, rows = rows, cwd = cwd, shell = opts.shell, terminfo = terminfo_dir() }
    if not pty then return nil, err end
    local s = { emu = Emu.new(cols, rows), pty = pty, exited = false, view_offset = 0, unread = false }
    Manager.sessions[#Manager.sessions + 1] = s
    Manager.active = #Manager.sessions
    Manager.wake(0.05)
    return s
end

--- End a tab: the shell in it is stopped. Returns the new active tab number (0 when none are left).
function Manager.remove(i)
    local s = Manager.sessions[i]
    if not s then return Manager.active end
    if s.pty then s.pty:close() end
    table.remove(Manager.sessions, i)
    if Manager.active > #Manager.sessions then Manager.active = #Manager.sessions end
    if i < Manager.active then Manager.active = Manager.active - 1 end
    if Manager.active < 1 and #Manager.sessions > 0 then Manager.active = 1 end
    return #Manager.sessions == 0 and 0 or Manager.active
end

--- Read what every shell has written. Output of the tab on screen is drawn; other tabs get a dot.
function Manager.poll()
    local any = false
    for i, s in ipairs(Manager.sessions) do
        if s.pty and not s.exited then
            local data = s.pty:read()
            if data ~= "" then
                any = true
                s.emu:feed(data)
                local reply = s.emu:take_reply()
                if reply then s.pty:write(reply) end
                if s.emu.title then s.title = s.emu.title end
                if i == Manager.active and Manager.visible() then
                    s.view_offset = 0
                    Manager.screen:onOutput(s)
                else
                    s.unread = true
                    if Manager.visible() then Manager.screen:onTabsChanged() end
                end
            end
            if s.pty.dead and not s.pty:alive() then
                s.exited = true
                s.emu:feed("\r\n\27[7m[the shell has ended - tap to close this tab]\27[0m")
                if Manager.visible() then
                    if i == Manager.active then Manager.screen:onOutput(s) end
                    Manager.screen:onTabsChanged()
                end
            end
        end
    end
    return any
end

local function tick()
    timer_set = false
    local any = Manager.poll()
    if #Manager.sessions == 0 then return end
    local visible = Manager.visible()
    if any then Manager.delay = visible and 0.06 or 0.6
    else
        -- nothing to show: look less often (it saves the battery); hidden tabs are looked at slowly
        Manager.delay = visible and math.min(0.4, (Manager.delay or 0.05) * 1.5) or math.min(2.0, math.max(0.6, (Manager.delay or 0.6) * 1.5))
    end
    Manager.wake(Manager.delay)
end
Manager.tick = tick

--- Look at the shells again in `delay` seconds (and drop an earlier, later wake-up).
function Manager.wake(delay)
    UIManager:unschedule(tick)
    timer_set = true
    UIManager:scheduleIn(delay or 0.05, tick)
end

--- Stop every shell (KOReader is closing, or a test is done).
function Manager.shutdown()
    UIManager:unschedule(tick)
    for _, s in ipairs(Manager.sessions) do if s.pty then s.pty:close() end end
    Manager.sessions = {}
    Manager.active = 1
    Manager.screen = nil
end

return Manager
