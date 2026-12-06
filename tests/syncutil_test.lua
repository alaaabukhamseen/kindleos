package.path = "kindleos.koplugin/?.lua;" .. package.path
local U = require("kindleos.syncutil")

local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then
        failures = failures + 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

-- file names ---------------------------------------------------------------------------------
local function ok_name(n) return (U.safe_name(n)) end
for _, good in ipairs({ "a.png", "One Piece ch2.cbz", "كتاب جميل.epub", "x", ("a"):rep(200), "name.with.dots.pdf", "-dash.png", "(1) copy.png" }) do
    check("safe name: " .. good:sub(1, 20), ok_name(good), true)
end
for _, bad in ipairs({ "", ("a"):rep(201), "../x", "a/b", "a\\b", "/etc/passwd", ".hidden", ".", "..", "a\nb", "a\tb", "a\0b", "a\127b", "file.part", "x/../y" }) do
    check("unsafe name refused: " .. (bad:gsub("%c", "?")):sub(1, 20), ok_name(bad), false)
end
check("nil name", ok_name(nil), false)
check("number name", ok_name(5), false)
check("table name", ok_name({}), false)

-- website address ----------------------------------------------------------------------------
local function norm(s) return (U.normalize_server(s)) end
check("bare host", norm("my-site.vercel.app"), "https://my-site.vercel.app")
check("trailing slash", norm("https://my-site.vercel.app/"), "https://my-site.vercel.app")
check("http with port", norm("http://192.168.0.10:3000"), "http://192.168.0.10:3000")
check("spaces around", norm("  https://x.com  "), "https://x.com")
check("upper-case scheme", norm("HTTPS://X.com"), "https://X.com")
check("localhost port", norm("localhost:3000"), "https://localhost:3000")
for _, bad in ipairs({ "", "   ", "ftp://x.com", "https://user:pw@x.com", "https://x.com/path", "https://x.com?x=1", "https://x.com#a",
    "javascript:alert(1)", "x y.com", "https://", "-bad.com", "https://x.com/../../", "file:///etc/passwd" }) do
    check("address refused: " .. bad, norm(bad), nil)
end
check("nil address", norm(nil), nil)
check("number address", norm(7), nil)

-- URLs ---------------------------------------------------------------------------------------
check("escape space", U.escape_segment("a b"), "a%20b")
check("escape keeps safe", U.escape_segment("a-b_c.d~e"), "a-b_c.d~e")
check("escape specials", U.escape_segment("a?b#c%d"), "a%3Fb%23c%25d")
check("escape arabic", U.escape_segment("ب"), "%D8%A8")
check("file url", U.file_url("https://s.app", "manga", "One Piece.cbz"), "https://s.app/api/files/manga/One%20Piece.cbz")

-- manifest entries ---------------------------------------------------------------------------
local function file(over) local f = { shelf = "books", name = "a.epub", size = 100 }; for k, v in pairs(over or {}) do f[k] = v end; return f end
check("valid file", (U.check_file(file())), true)
check("empty file ok", (U.check_file(file({ size = 0 }))), true)
check("wallpapers shelf ok", (U.check_file(file({ shelf = "wallpapers", name = "w.png" }))), true)
check("manga shelf ok", (U.check_file(file({ shelf = "manga" }))), true)
check("apps shelf refused", (U.check_file(file({ shelf = "apps" }))), false)
check("misc shelf refused", (U.check_file(file({ shelf = "misc" }))), false)
check("path as shelf refused", (U.check_file(file({ shelf = "../etc" }))), false)
check("nil shelf refused", (U.check_file(file({ shelf = false }))), false)
check("traversal name refused", (U.check_file(file({ name = "../../etc/cron.d/x" }))), false)
check("negative size refused", (U.check_file(file({ size = -1 }))), false)
check("fractional size refused", (U.check_file(file({ size = 1.5 }))), false)
check("string size refused", (U.check_file(file({ size = "100" }))), false)
check("huge size refused", (U.check_file(file({ size = 5 * 1024 ^ 3 }))), false)
check("nan size refused", (U.check_file(file({ size = 0 / 0 }))), false)
check("not a table refused", (U.check_file("x")), false)

-- manifest shape -----------------------------------------------------------------------------
local function manifest(over)
    local m = { revision = "abc123", settings = {}, wallpaper = { mode = "keep" }, files = {} }
    for k, v in pairs(over or {}) do m[k] = v end
    return m
end
check("valid manifest", (U.check_manifest(manifest())), true)
check("single with name", (U.check_manifest(manifest({ wallpaper = { mode = "single", single = "a.png" } }))), true)
check("single without name", (U.check_manifest(manifest({ wallpaper = { mode = "single" } }))), false)
check("unknown mode", (U.check_manifest(manifest({ wallpaper = { mode = "explode" } }))), false)
check("no revision", (U.check_manifest(manifest({ revision = false }))), false)
check("empty revision", (U.check_manifest(manifest({ revision = "" }))), false)
check("no files", (U.check_manifest(manifest({ files = false }))), false)
check("no settings", (U.check_manifest(manifest({ settings = "x" }))), false)
check("not a table", (U.check_manifest("hello")), false)
check("nil", (U.check_manifest(nil)), false)
local many = {}; for i = 1, 5001 do many[i] = file() end
check("too many files", (U.check_manifest(manifest({ files = many }))), false)

-- settings -----------------------------------------------------------------------------------
local toggle = { key = "night_mode", type = "toggle" }
local number = { key = "full_refresh_count", type = "number", min = 0, max = 50 }
local choice = { key = "copt_font_size", type = "choice", choices = { { value = 20 }, { value = 22 }, { value = "x" } } }
check("toggle true", (U.validate_setting(toggle, true)), true)
check("toggle string refused", (U.validate_setting(toggle, "true")), false)
check("toggle number refused", (U.validate_setting(toggle, 1)), false)
check("number ok", (U.validate_setting(number, 10)), true)
check("number min ok", (U.validate_setting(number, 0)), true)
check("number max ok", (U.validate_setting(number, 50)), true)
check("number too big", (U.validate_setting(number, 51)), false)
check("number negative", (U.validate_setting(number, -1)), false)
check("number fractional", (U.validate_setting(number, 2.5)), false)
check("number string", (U.validate_setting(number, "7")), false)
check("number nan", (U.validate_setting(number, 0 / 0)), false)
check("choice ok", (U.validate_setting(choice, 22)), true)
check("choice string ok", (U.validate_setting(choice, "x")), true)
check("choice wrong type", (U.validate_setting(choice, "22")), false)
check("choice missing", (U.validate_setting(choice, 99)), false)
check("choice table", (U.validate_setting(choice, {})), false)
check("unknown kind", (U.validate_setting({ type = "file" }, "x")), false)

-- time and host helpers ---------------------------------------------------------------------
check("ago just now", U.ago(5), "just now")
check("ago minutes", U.ago(300), "5 min ago")
check("ago one hour", U.ago(3700), "1 h ago")
check("ago hours", U.ago(7300), "2 h ago")
check("ago one day", U.ago(90000), "1 day ago")
check("ago days", U.ago(3 * 86400 + 5), "3 days ago")
check("ago negative", U.ago(-50), "just now")
check("ago nil", U.ago(nil), "just now")
check("host", U.host_of("https://my-site.vercel.app"), "my-site.vercel.app")
check("host with port", U.host_of("http://127.0.0.1:3000"), "127.0.0.1:3000")
check("host nil", U.host_of(nil), nil)

-- summary ------------------------------------------------------------------------------------
local base = { downloaded = {}, skipped = {}, failed = {}, applied = {}, later = {}, restart_needed = {} }
check("error line", U.summary_lines({ error = "Wrong password." })[1], "Wrong password.")
check("nothing new", U.summary_lines(base)[1], "No new files.")
local r = { downloaded = { "a", "b" }, skipped = { "c" }, failed = { { name = "x", error = "no space" } }, applied = { "night_mode" }, later = {}, restart_needed = { "language" }, wallpaper = "one picture" }
local text = table.concat(U.summary_lines(r), "\n")
check("summary new files", text:find("2 new files: a, b", 1, true) ~= nil, true)
check("summary restart", text:find("Needs a KOReader restart: language", 1, true) ~= nil, true)
check("summary problem", text:find("Problem: x: no space", 1, true) ~= nil, true)
check("summary sleep", text:find("Sleep screen: one picture", 1, true) ~= nil, true)

print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
