package.path = "kindleos.koplugin/?.lua;" .. package.path
local C = require("kindleos.updatecore")

local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then
        failures = failures + 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

-- the contract with tools/sign_update.py (the same example is pinned in tests/sign_update_test.py)
check("signed message format", C.mac_message("1.2.3", ("ab"):rep(32), 12345), "kindleos-update-v1\n1.2.3\n" .. ("ab"):rep(32) .. "\n12345")

-- versions ------------------------------------------------------------------------------------
check("parse ok", table.concat(C.parse_version("10.20.30"), ","), "10,20,30")
for _, bad in ipairs({ "", "1", "1.2", "1.2.3.4", "v1.2.3", "1.2.x", "1..3", "-1.2.3", "1.2.3 ", " 1.2.3", "1.2.3\n", "1.2.1234567" }) do
    check("bad version refused: [" .. bad:gsub("\n", "\\n") .. "]", C.parse_version(bad), nil)
end
check("non-text version", C.parse_version(5), nil)
check("0.10.0 newer than 0.9.9", C.compare("0.10.0", "0.9.9") > 0, true)
check("1.0.0 newer than 0.99.99", C.compare("1.0.0", "0.99.99") > 0, true)
check("equal", C.compare("1.2.3", "1.2.3"), 0)
check("older", C.compare("0.2.0", "0.2.1") < 0, true)
check("compare refuses garbage", pcall(C.compare, "x", "1.0.0"), false)

check("same_text", C.same_text("abc", "abc"), true)
check("different text", C.same_text("abc", "abd"), false)
check("different length", C.same_text("abc", "abcd"), false)
check("not text", C.same_text(nil, "a"), false)

-- update description -------------------------------------------------------------------------
local function info(over)
    local i = { version = "0.2.1", file = "kindleos-0.2.1.zip", sha256 = ("a"):rep(64), mac = ("b"):rep(64), size = 1000, notes = "hi" }
    for k, v in pairs(over or {}) do i[k] = v end
    return i
end
check("good info", (C.check_info(info())), true)
check("notes optional", select(2, C.check_info(info({ notes = false }))).notes, "")
check("long notes cut", #select(2, C.check_info(info({ notes = ("x"):rep(900) }))).notes, 500)
check("extra fields dropped", select(2, C.check_info(info({ evil = 1 }))).evil, nil)
for name, over in pairs({
    version = { version = "0.2" }, file_mismatch = { file = "kindleos-9.9.9.zip" }, file_path = { file = "../kindleos-0.2.1.zip" },
    sha_short = { sha256 = ("a"):rep(63) }, sha_upper = { sha256 = ("A"):rep(64) }, sha_nonhex = { sha256 = ("g"):rep(64) },
    mac_short = { mac = ("b"):rep(10) }, size_zero = { size = 0 }, size_big = { size = 6 * 1024 * 1024 }, size_float = { size = 1.5 },
    size_text = { size = "1000" },
}) do
    check("bad info refused: " .. name, (C.check_info(info(over))), false)
end
check("info not a table", (C.check_info("x")), false)
check("info nil", (C.check_info(nil)), false)

-- zip entries: everything that is not exactly the plugin inside the release folder is refused ---
local V = "0.2.1"
local P = "kindleos-0.2.1/kindleos.koplugin/"
check("plugin file", C.entry_target(V, P .. "main.lua", "file"), "main.lua")
check("nested plugin file", C.entry_target(V, P .. "kindleos/chess/ai.lua", "file"), "kindleos/chess/ai.lua")
check("plugin dir", C.entry_target(V, P, "directory"), "")
check("plugin subdir", C.entry_target(V, P .. "kindleos/", "directory"), "kindleos")
check("release dir itself skipped", C.entry_target(V, "kindleos-0.2.1/", "directory"), "skip")
check("INSTALL.txt skipped", C.entry_target(V, "kindleos-0.2.1/INSTALL.txt", "file"), "skip")
check("launcher skipped", C.entry_target(V, "kindleos-0.2.1/launcher/KindleOS.sh", "file"), "skip")
for _, bad in ipairs({
    P .. "../evil.lua", P .. "kindleos/../../evil.lua", "kindleos-0.2.1/../x", "/etc/passwd", "/kindleos-0.2.1/kindleos.koplugin/main.lua",
    P .. "a//b.lua", P .. "./main.lua", P .. "a\\b.lua", P .. "a\nb.lua", P .. "a\0b.lua", "", ("a/"):rep(200),
    "evil/kindleos.koplugin/main.lua", "kindleos-0.2.2/kindleos.koplugin/main.lua", "kindleos-0.2.10/kindleos.koplugin/main.lua", "kindleos-0.2.1x/kindleos.koplugin/main.lua",
    "main.lua", "kindleos.koplugin/main.lua", P .. ("x"):rep(130) .. ".lua",
}) do
    check("hostile path refused: " .. (bad:gsub("%c", "?")):sub(1, 40), C.entry_target(V, bad, "file"), nil)
end
check("symlink refused", C.entry_target(V, P .. "main.lua", "symlink"), nil)
check("device refused", C.entry_target(V, P .. "main.lua", "other"), nil)
check("nil path", C.entry_target(V, nil, "file"), nil)

-- whole listing ------------------------------------------------------------------------------
local function listing(over)
    local list = { { path = "kindleos-0.2.1/", mode = "directory", size = 0 }, { path = "kindleos-0.2.1/INSTALL.txt", mode = "file", size = 50 } }
    for _, rel in ipairs(C.REQUIRED) do list[#list + 1] = { path = P .. rel, mode = "file", size = 100 } end
    for _, e in ipairs(over or {}) do list[#list + 1] = e end
    return list
end
local plan = C.plan(listing(), V)
check("good listing", plan ~= nil, true)
check("plan has the required files", #plan.files, #C.REQUIRED)
check("plan skips INSTALL.txt", (function() for _, f in ipairs(plan.files) do if f.rel:find("INSTALL") then return true end end return false end)(), false)
check("empty zip", C.plan({}, V), nil)
check("nil listing", C.plan(nil, V), nil)
check("hostile entry refuses the whole zip", C.plan(listing({ { path = P .. "../x", mode = "file", size = 1 } }), V), nil)
check("duplicate path refused", C.plan(listing({ { path = P .. "main.lua", mode = "file", size = 1 } }), V), nil)
check("symlink entry refused", C.plan(listing({ { path = P .. "link.lua", mode = "symlink", size = 1 } }), V), nil)
check("file too big", C.plan(listing({ { path = P .. "big.bin", mode = "file", size = 3 * 1024 * 1024 } }), V), nil)
check("negative size", C.plan(listing({ { path = P .. "neg.bin", mode = "file", size = -5 } }), V), nil)
local many = {}
for i = 1, 400 do many[i] = { path = P .. "f" .. i .. ".lua", mode = "file", size = 1 } end
check("too many files", C.plan(listing(many), V), nil)
local heavy = {}
for i = 1, 6 do heavy[i] = { path = P .. "h" .. i .. ".bin", mode = "file", size = 1900 * 1024 } end
check("too much data", C.plan(listing(heavy), V), nil)
for _, need in ipairs(C.REQUIRED) do
    local list = {}
    for _, e in ipairs(listing()) do if e.path ~= P .. need then list[#list + 1] = e end end
    check("missing " .. need .. " refused", C.plan(list, V), nil)
end
check("file and folder with the same name", C.plan(listing({ { path = P .. "main.lua/inner.lua", mode = "file", size = 1 } }), V), nil)

print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
