-- A shell on a pseudo-terminal, for the KindleOS terminal. Same idea as KOReader's own Terminal plugin
-- (open /dev/ptmx, fork, run the shell on the other end), but the shell gets a controlling terminal and
-- a real window size, so job control, Ctrl-C and full-screen programs behave.
local ffi = require("ffi")
local bit = require("bit")
local C = ffi.C
require("ffi/posix_h")

pcall(ffi.cdef, [[int chdir(const char *);]])
pcall(ffi.cdef, [[struct kindleos_winsize { unsigned short ws_row, ws_col, ws_xpixel, ws_ypixel; };]])
pcall(ffi.cdef, [[int execvp(const char *, char *const[]);]])

local TIOCGWINSZ, TIOCSWINSZ, TIOCSCTTY = 0x5413, 0x5414, 0x540E -- the same on x86 and ARM Linux
local SIGHUP, SIGKILL = 1, 9
local EAGAIN = 11

local Pty = {}
Pty.__index = Pty

local function is_exec(path)
    local f = io.open(path, "rb")
    if not f then return false end
    f:close()
    return os.execute("test -x '" .. path:gsub("'", "") .. "'") == 0
end

--- Find a shell: $SHELL, then bash, ash, sh in the usual places.
function Pty.find_shell()
    local list = {}
    local env = os.getenv("SHELL")
    if env and env ~= "" then list[#list + 1] = env end
    for _, p in ipairs{ "/bin/bash", "/usr/bin/bash", "/bin/ash", "/bin/sh", "/usr/bin/sh", "/system/bin/sh" } do list[#list + 1] = p end
    for _, p in ipairs(list) do if is_exec(p) then return p end end
end

local function set_size(fd, cols, rows)
    local ws = ffi.new("struct kindleos_winsize")
    ws.ws_row, ws.ws_col = rows, cols
    return C.ioctl(fd, TIOCSWINSZ, ws) == 0
end

--- Start a shell. opts: cols, rows, cwd, shell, terminfo (folder), env (table of extra variables).
--- Returns the terminal object, or nil and a message.
function Pty.open(opts)
    local cols, rows = opts.cols or 80, opts.rows or 24
    local shell = opts.shell or Pty.find_shell()
    if not shell then return nil, "No shell was found on this device." end

    local ptmx = C.open("/dev/ptmx", bit.bor(C.O_RDWR, C.O_NONBLOCK, C.O_CLOEXEC))
    if ptmx == -1 then return nil, "Cannot open /dev/ptmx: " .. ffi.string(C.strerror(ffi.errno())) end
    if C.grantpt(ptmx) ~= 0 or C.unlockpt(ptmx) ~= 0 then
        local m = ffi.string(C.strerror(ffi.errno())); C.close(ptmx)
        return nil, "Cannot set up the terminal device: " .. m
    end
    local name = C.ptsname(ptmx)
    if name == nil then C.close(ptmx); return nil, "ptsname failed" end
    local slave = ffi.string(name)
    set_size(ptmx, cols, rows)

    -- everything the child needs is prepared before fork(): the child must do as little as possible
    local env = {
        TERM = "xterm", COLORTERM = false, TERMINFO = opts.terminfo or false,
        COLUMNS = tostring(cols), LINES = tostring(rows), SHELL = shell,
        LANG = os.getenv("LANG") or "C.UTF-8",
        HOME = os.getenv("HOME") or "/mnt/us",
    }
    for k, v in pairs(opts.env or {}) do env[k] = v end
    local envlist = {}
    for k, v in pairs(env) do envlist[#envlist + 1] = { k, v } end
    local argv = ffi.new("char *[3]")
    local shell_c = ffi.new("char[?]", #shell + 1, shell)
    argv[0], argv[1], argv[2] = shell_c, nil, nil
    local cwd = opts.cwd
    local slave_c = ffi.new("char[?]", #slave + 1, slave)

    local pid = C.fork()
    if pid < 0 then C.close(ptmx); return nil, "fork failed: " .. ffi.string(C.strerror(ffi.errno())) end
    if pid == 0 then
        -- child
        C.setsid()
        local pts = C.open(slave_c, C.O_RDWR)
        if pts == -1 then C._exit(127) end
        C.ioctl(pts, TIOCSCTTY, 0)
        C.dup2(pts, 0); C.dup2(pts, 1); C.dup2(pts, 2)
        if pts > 2 then C.close(pts) end
        C.close(ptmx)
        for _, kv in ipairs(envlist) do
            if kv[2] == false then C.unsetenv(kv[1]) else C.setenv(kv[1], kv[2], 1) end
        end
        if cwd then C.chdir(cwd) end
        C.execvp(shell_c, argv)
        C._exit(127)
    end

    local self = setmetatable({ fd = ptmx, pid = pid, cols = cols, rows = rows, dead = false, shell = shell }, Pty)
    self.buf = ffi.new("char[?]", 8192)
    return self
end

--- Everything the shell has written so far ("" if nothing). Sets `dead` when the shell has exited.
function Pty:read(max)
    if self.fd == nil then return "" end
    local out, total = {}, 0
    max = max or 32768
    while total < max do
        local n = tonumber(C.read(self.fd, self.buf, 8192))
        if n > 0 then
            out[#out + 1] = ffi.string(self.buf, n); total = total + n
        else
            if n < 0 and ffi.errno() ~= EAGAIN and ffi.errno() ~= 4 then self.dead = true end -- EIO: the shell closed
            if n == 0 then self.dead = true end
            break
        end
    end
    return table.concat(out)
end

--- Send bytes to the shell.
function Pty:write(s)
    if self.fd == nil or #s == 0 then return false end
    local off, tries = 0, 0
    while off < #s and tries < 50 do
        local n = tonumber(C.write(self.fd, ffi.cast("const char *", s) + off, #s - off))
        if n > 0 then off = off + n
        else
            if ffi.errno() ~= EAGAIN then return false end
            tries = tries + 1
            C.poll(nil, 0, 2)
        end
    end
    return off == #s
end

--- Tell the shell the window size changed (programs like vi then redraw).
function Pty:resize(cols, rows)
    self.cols, self.rows = cols, rows
    if self.fd ~= nil then set_size(self.fd, cols, rows) end
end

--- Has the shell process ended?
function Pty:alive()
    if self.dead_reaped then return false end
    local status = ffi.new("int[1]")
    local r = C.waitpid(self.pid, status, C.WNOHANG)
    if r == self.pid or r == -1 then
        self.dead_reaped = true; self.dead = true
        return false
    end
    return true
end

--- Stop the shell (hang up, then kill if it does not leave) and free the terminal.
function Pty:close()
    if self.fd ~= nil then
        C.close(self.fd); self.fd = nil
    end
    if self.pid and not self.dead_reaped then
        C.kill(self.pid, SIGHUP)
        local status = ffi.new("int[1]")
        local waited = false
        for _ = 1, 20 do
            if C.waitpid(self.pid, status, C.WNOHANG) ~= 0 then waited = true; break end
            C.poll(nil, 0, 10)
        end
        if not waited then
            C.kill(self.pid, SIGKILL)
            C.waitpid(self.pid, status, 0)
        end
        self.dead_reaped = true
    end
    self.dead = true
end

return Pty
