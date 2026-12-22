-- A long job (sync, update download...) with a message and a "✕ Cancel" button that really works.
--
-- KOReader does everything on one thread: while a download runs, KOReader's own loop does not, so a tap would
-- only be seen when the job is over. So the job checks for taps itself, a few times a second (job:cancelled(),
-- also called from inside downloads): it reads the touch screen once without waiting and hands what it finds to
-- this dialog only (nothing else on screen reacts while the job runs, and no other KOReader timer runs in between,
-- so nothing else can start halfway through a download). Pressing Cancel sets a flag; the job notices it at its
-- next check and stops cleanly (an unfinished download keeps its .part file and continues next time).
--
--   Busy.run(text, function(job)
--       job:say("Downloading 1 of 3...")    -- change the message
--       if job:cancelled() then return end  -- also lets the Cancel button react
--       job:no_cancel("Installing...")      -- a step that must not be interrupted: the button goes away
--   end, function(ok, result, cancelled) ... end)  -- at the end; ok = false when the job raised an error
local ButtonDialog = require("ui/widget/buttondialog")
local Device = require("device")
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local time = require("ui/time")
local _ = require("gettext")

local Busy = {}
Busy.PAUSE = time.s(0.25) -- how often taps are looked at

local Job = {}
Job.__index = Job

function Job:_show()
    if self.widget then UIManager:close(self.widget) end
    local text = self.cancel_asked and (self.text .. "\n\n" .. _("Stopping...")) or self.text
    if self.can_cancel and not self.cancel_asked then
        self.widget = ButtonDialog:new{
            name = "kindleos_busy",
            title = text,
            title_align = "center",
            dismissable = false, -- a tap next to it must not hide the only way to cancel
            buttons = { { {
                text = "✕  " .. _("Cancel"),
                callback = function()
                    self.cancel_asked = true
                    self:_show()
                end,
            } } },
        }
    else
        self.widget = InfoMessage:new{ name = "kindleos_busy", text = text, dismissable = false }
    end
    UIManager:show(self.widget)
    UIManager:forceRePaint()
end

--- Change the message.
function Job:say(text)
    self.text = text
    self:_show()
end

--- A step that must not be stopped half way (the Cancel button goes away).
function Job:no_cancel(text)
    self.can_cancel = false
    if text then self.text = text end
    self:_show()
end

--- Look at the touch screen once (no waiting) and let this dialog react to it. At most every Busy.PAUSE.
function Job:look()
    if time.since(self.last_look) < Busy.PAUSE then return end
    self.last_look = time.now()
    local input = Device.input
    local ok, events = pcall(input.waitEvent, input, time.now(), time.now())
    if not ok or type(events) ~= "table" then return end
    for __, ev in ipairs(events) do
        if self.widget and ev.handler == "onGesture" then
            pcall(self.widget.handleEvent, self.widget, ev)
        end
    end
    UIManager:forceRePaint()
end

--- true once Cancel was pressed (and lets the Cancel button react).
function Job:cancelled()
    if self.can_cancel and not self.cancel_asked then self:look() end
    return self.cancel_asked == true and self.can_cancel
end

--- For code that only wants a yes/no function: job:poller()() == job:cancelled()
function Job:poller()
    return function() return self:cancelled() end
end

--- A message with Cancel for work that is already running (close it with job:close()).
function Busy.start(text)
    local job = setmetatable({ text = text, can_cancel = true, last_look = time.now() }, Job)
    job:_show()
    UIManager:preventStandby()
    return job
end

function Job:close()
    UIManager:allowStandby()
    if self.widget then UIManager:close(self.widget); self.widget = nil end
    UIManager:forceRePaint()
end

function Busy.run(text, task, done)
    local job = setmetatable({ text = text, can_cancel = true, last_look = time.now() }, Job)
    job:_show()
    UIManager:preventStandby()
    local ok, result = xpcall(task, debug.traceback, job)
    UIManager:allowStandby()
    if job.widget then UIManager:close(job.widget); job.widget = nil end
    UIManager:forceRePaint()
    if done then
        local dok, derr = xpcall(done, debug.traceback, ok, result, job.cancel_asked == true)
        if not dok then require("logger").warn("KindleOS busy job, after:", derr) end
    end
    return job
end

return Busy
