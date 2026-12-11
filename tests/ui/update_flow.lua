local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
-- (the daily "an update is out" notice is tested in notices_flow.lua; here it would cover the dialogs this test checks)
G_reader_settings:saveSetting("kindleos_update_notice", false)
local UIManager = require("ui/uimanager")
local DataStorage = require("datastorage")
local lfs = require("libs/libkoreader-lfs")
local Sync = require("kindleos.sync")
local Update = require("kindleos.update")
local UpdateUI = require("kindleos.update_ui")
-- the buttons must not really restart the test run: record the calls (the real restart has its own test at the end)
local real_restart_now = UpdateUI.restart_now
local restart_calls = 0
UpdateUI.restart_now = function() restart_calls = restart_calls + 1 end

local site, device_pw = os.getenv("KINDLEOS_SITE"), os.getenv("KINDLEOS_DEVICE_PW")
local data = os.getenv("KINDLEOS_SITE_DATA")
local key_file, publisher, plugin_src = os.getenv("KINDLEOS_TEST_KEY_FILE"), os.getenv("KINDLEOS_PUBLISH"), os.getenv("KINDLEOS_PLUGIN_SRC")
local plugin = Update.plugin_dir()
local current = Update.version() -- the installed version, whatever it is

local function exists(path) return lfs.attributes(path, "mode") ~= nil end
local function read(path) local f = io.open(path, "rb"); if not f then return nil end local t = f:read("*a"); f:close(); return t end
local function sh(cmd) local ok = os.execute(cmd); return ok == true or ok == 0 end
local function tree_hash(dir)
    local p = io.popen("cd '" .. dir .. "' && find . -type f -print0 | sort -z | xargs -0 md5sum | md5sum")
    local out = p:read("*a"); p:close(); return out
end
local gh, gh_log = os.getenv("KINDLEOS_GH_DIR"), os.getenv("KINDLEOS_GH_LOG")
-- publish(variant) puts a test update where "GitHub" has it; publish(variant, data .. "/updates") puts it on the website instead
local function publish(variant, to)
    return sh(string.format("python3 -I '%s' %s '%s' '%s' '%s' >/dev/null", publisher, variant, to or gh, plugin_src, key_file))
end
local function gh_requests() return read(gh_log) or "" end
local function installed_version(dir)
    local f = loadfile(dir .. "/kindleos/version.lua"); if not f then return nil end
    setfenv(f, {}); return f()
end
local function request_log() return read(data .. "/server.log") or "" end
local function count(text, needle) local n = 0 for _ in text:gmatch(needle) do n = n + 1 end return n end
local before, gh_before

H.step(0.5, function()
    H.dismiss_popups()
    H.check("the plugin is a real copy, not a link", lfs.symlinkattributes(plugin, "mode"), "directory")
    H.check("installed version is a real version", current:match("^%d+%.%d+%.%d+$") ~= nil, true)
    H.check("no previous version saved yet", Update.backup_version(), nil)
    H.check("no key on the Kindle yet", Update.key(), nil)
    H.check("checking works without any website set up (nothing released yet = none)", Update.check().state, "none")
    before = tree_hash(plugin)
    gh_before = count(gh_requests(), "releases/latest")
    -- Nothing may ever look for updates by itself: set up sync, sync, open the home screen
    H.check("set up sync", (Sync.set_credentials(site, device_pw)), true)
    local r = Sync.run()
    H.check("a normal sync works", r.ok, true)
    local Home = require("kindleos.home")
    UIManager:show(Home:new{})
end)

H.step(0.6, function()
    H.dismiss_popups()
    H.shot("50_home_with_update_line")
    local log = request_log()
    H.check("sync and the home screen asked the website about updates 0 times", count(log, "api/update"), 0)
    H.check("sync and the home screen never asked GitHub about updates", count(gh_requests(), "releases/latest"), gh_before)
    H.check("sync did ask for its manifest (the log works)", count(log, "api/sync/manifest") >= 1, true)
    H.check("plugin files unchanged by a sync", tree_hash(plugin), before)
    UIManager:close(UIManager:getTopmostVisibleWidget())
end)

H.step(0.2, function()
    -- no key on the Kindle: refuse, even for a perfectly good update
    H.check("publish a good update", publish("good"), true)
    local r = Update.check()
    H.check("an update is found", r.state, "newer")
    H.check("it is the published version", r.info.version, "99.0.0")
    local ok, err = Update.install(r.info)
    H.check("without a key nothing installs", ok, false)
    H.check("the reason mentions the key", (err or ""):find("no update key") ~= nil, true)
    H.check("plugin untouched", tree_hash(plugin), before)
    -- now put the key on the Kindle (what install_to_kindle.sh does)
    local f = io.open(Update.key_path(), "wb"); f:write(read(key_file)); f:close()
    H.check("key is found", Update.key() ~= nil, true)
    -- Cancel: a check that is cancelled says so; a cancelled download changes nothing
    H.check("a cancelled check says so", Update.check(function() return true end).cancelled, true)
    local again = Update.check()
    local cok, cerr = Update.install(again.info, nil, function() return true end)
    H.check("a cancelled update installs nothing", cok, false)
    H.check("and says it was cancelled", cerr, Update.CANCELLED)
    H.check("plugin untouched after a cancelled update", tree_hash(plugin), before)
end)

local bad = {
    { "wrongkey", "not signed with your key" },
    { "badmac", "not signed with your key" },
    { "tampered", "does not match the signed update" },
    { "evilpath", "refused" },
    { "absolute", "refused" },
    { "symlink", "refused" },
    { "badsyntax", "broken file" },
    { "lyingversion", "says it is not" },
    { "missingfile", "missing kindleos/home.lua" },
}
for _, case in ipairs(bad) do
    H.step(0.1, function()
        H.check("publish " .. case[1], publish(case[1]), true)
        local r = Update.check()
        H.check(case[1] .. ": GitHub offers it", r.state, "newer")
        H.check(case[1] .. ": it comes from GitHub", r.info and r.info.source, "github")
        local ok, err = Update.install(r.info)
        H.check(case[1] .. ": refused", ok, false)
        H.check(case[1] .. ": reason is '" .. case[2] .. "'", (err or ""):find(case[2], 1, true) ~= nil, true)
        if not (err or ""):find(case[2], 1, true) then H.log("info: got: " .. tostring(err)) end
        H.check(case[1] .. ": plugin folder unchanged", tree_hash(plugin), before)
        H.check(case[1] .. ": no half-installed folders", exists(plugin .. ".new") or exists(plugin .. ".old"), false)
        H.check(case[1] .. ": nothing written outside", exists("/tmp/kindleos_update_probe"), false)
        H.check(case[1] .. ": no leftover download", exists(DataStorage:getDataDir() .. "/kindleos/update/kindleos-99.0.0.zip.part")
            or exists(DataStorage:getDataDir() .. "/kindleos/update/kindleos-99.0.0.zip"), false)
    end)
end

H.step(0.1, function()
    -- same or older versions are never installed
    publish("same")
    local r = Update.check()
    H.check("same version is recognised", r.state, "same")
    local ok, err = Update.install(r.info)
    H.check("same version is not installed", ok, false)
    H.check("because it is not newer", (err or ""):find("not newer") ~= nil, true)
    publish("older")
    r = Update.check()
    H.check("older version is recognised", r.state, "older")
    ok = Update.install(r.info)
    H.check("older version (downgrade) is not installed", ok, false)
    H.check("still untouched", tree_hash(plugin), before)
    -- nothing published at all
    sh("rm -f '" .. gh .. "'/kindleos-*")
    H.check("no update when nothing is published", Update.check().state, "none")
    -- problems with the release listing itself
    for _, case in ipairs({ { "ratelimit", "wait a bit" }, { "badurl", "no signed update files" }, { "nojson", "no signed update files" }, { "badtag", nil } }) do
        publish("good")
        local f = io.open(gh .. "/_mode", "w"); f:write(case[1]); f:close()
        local r = Update.check()
        if case[2] then
            H.check("release problem '" .. case[1] .. "' is explained", (r.error or ""):find(case[2], 1, true) ~= nil, true)
        else
            H.check("release problem '" .. case[1] .. "' means no update", r.state, "none")
        end
        H.check("release problem '" .. case[1] .. "' installs nothing", r.info == nil or r.error ~= nil or r.state == "none", true)
    end
    publish("good"); sh("rm -f '" .. gh .. "/_mode'")
    -- GitHub has nothing but your website has an update: the website is the backup route
    sh("rm -f '" .. gh .. "'/kindleos-*")
    publish("good", data .. "/updates")
    local w = Update.check()
    H.check("backup route: the website offers the update when GitHub has none", w.state .. ":" .. tostring(w.info and w.info.source), "newer:website")
    sh("rm -rf '" .. data .. "/updates'")
    H.check("backup route: nothing anywhere means none", Update.check().state, "none")
    H.check("a wrong website password does not stop checking GitHub", (function()
        Sync.set_credentials(site, "wrong-password-xx")
        local state = Update.check().state; Sync.set_credentials(site, device_pw); return state end)(), "none")
    -- the user's own data must survive an update
    sh("mkdir -p '" .. DataStorage:getSettingsDir() .. "' '" .. DataStorage:getDataDir() .. "/kindleos/wallpapers'")
    local f = io.open(DataStorage:getSettingsDir() .. "/kindleos_chess.lua", "wb"); f:write("saved-game"); f:close()
    f = io.open(DataStorage:getDataDir() .. "/kindleos/wallpapers/mine.png", "wb"); f:write("my-wallpaper"); f:close()
end)

-- the good update, through the real screens
H.step(0.2, function()
    publish("good")
    UpdateUI.open()
end)
H.step(0.5, function()
    local d = UIManager:getTopmostVisibleWidget()
    H.check("update dialog: check + close (no previous version yet)", #d.buttons, 2)
    H.check("dialog says updates only install when you tap", tostring(d.title):find("only install when you tap") ~= nil, true)
    H.shot("51_update_dialog")
    UIManager:close(d)
    d.buttons[1][1].callback() -- Check for an update
end)
H.step(1.0, function()
    local c = UIManager:getTopmostVisibleWidget()
    H.check("a question is asked before anything is installed", tostring(c.text):find("99.0.0") ~= nil and tostring(c.text):find("Update now%?") ~= nil, true)
    H.check("the question shows the notes", tostring(c.text):find("test update %(good%)") ~= nil, true)
    H.check("nothing installed while the question is open", installed_version(plugin), current)
    H.shot("52_update_question")
    UIManager:close(c)
    c.ok_callback() -- the user presses Update
end)
H.step(1.0, function()
    H.check("installed: new version is in place", installed_version(plugin), "99.0.0")
    H.check("new file from the update is there", read(plugin .. "/kindleos/marker.txt"), "new-version-marker\n")
    H.check("the previous version is kept", installed_version(plugin .. ".old"), current)
    H.check("no staging folder left", exists(plugin .. ".new"), false)
    H.check("no download left", exists(DataStorage:getDataDir() .. "/kindleos/update/kindleos-99.0.0.zip"), false)
    H.check("saved game untouched", read(DataStorage:getSettingsDir() .. "/kindleos_chess.lua"), "saved-game")
    H.check("wallpaper untouched", read(DataStorage:getDataDir() .. "/kindleos/wallpapers/mine.png"), "my-wallpaper")
    H.check("the update key is untouched", Update.key() ~= nil, true)
    local c = UIManager:getTopmostVisibleWidget()
    H.check("a restart is offered", tostring(c.text):find("restart") ~= nil, true)
    H.shot("53_restart_question")
    UIManager:close(c) -- (not pressing Restart: the test goes on)
    H.check("backup version is reported", Update.backup_version(), current)
    local log = request_log()
    H.check("GitHub was asked only because the buttons were pressed (many explicit checks)", count(gh_requests(), "releases/latest") >= 10, true)
    H.check("no request to GitHub ever carried a login", count(gh_requests(), "auth=yes"), 0)
    H.check("every request to GitHub had a User-Agent", count(gh_requests(), "ua=no"), 0)
    H.check("the website password never went to GitHub (all requests anonymous)", count(gh_requests(), "auth=no") >= 10, true)
end)
H.step(0.2, function()
    UpdateUI.open()
end)
H.step(0.4, function()
    local d = UIManager:getTopmostVisibleWidget()
    H.check("update dialog now offers going back", #d.buttons, 3)
    H.check("the button names the version", d.buttons[2][1].text:find(current) ~= nil, true)
    H.shot("54_update_dialog_with_back")
    UIManager:close(d)
    d.buttons[2][1].callback()
end)
H.step(0.4, function()
    local c = UIManager:getTopmostVisibleWidget()
    H.check("going back asks first", tostring(c.text):find("Go back to KindleOS " .. current) ~= nil, true)
    UIManager:close(c)
    c.ok_callback()
end)
H.step(0.6, function()
    H.check("going back asks KOReader to restart", restart_calls, 1)
    H.check("rolled back to the old version", installed_version(plugin), current)
    H.check("the newer one is now the saved copy", installed_version(plugin .. ".old"), "99.0.0")
    H.check("the old copy has no marker file", exists(plugin .. "/kindleos/marker.txt"), false)
    UIManager:close(UIManager:getTopmostVisibleWidget())
    H.check("going forward again works", (Update.rollback()), true)
    H.check("back on 99.0.0", installed_version(plugin), "99.0.0")
    H.check("saved copy is the first version again", installed_version(plugin .. ".old"), current)
    sh("rm -rf '" .. plugin .. ".old'")
    local ok, err = Update.rollback()
    H.check("no backup, no rollback", ok, false)
    H.check("with a clear reason", (err or ""):find("no previous version") ~= nil, true)
end)

-- the real release process: make_release.sh + sign_update.py, installed over the previous update
H.step(0.2, function()
    H.check("publish a release built by the real scripts", publish("real"), true)
    local r = Update.check()
    H.check("real release is offered", r.state .. ":" .. tostring(r.info and r.info.version), "newer:99.1.0")
    local ok, err = Update.install(r.info)
    H.check("real release installs", ok, true)
    if not ok then H.log("info: " .. tostring(err)) end
    H.check("real release is in place", installed_version(plugin), "99.1.0")
    H.check("the version before it is the saved copy", installed_version(plugin .. ".old"), "99.0.0")
    H.check("the real release has the plugin files", exists(plugin .. "/main.lua") and exists(plugin .. "/kindleos/chess/ai.lua") and exists(plugin .. "/kindleos/update.lua"), true)
    H.check("the release extras were not copied into the plugin", exists(plugin .. "/INSTALL.txt") or exists(plugin .. "/install_to_kindle.sh"), false)
end)
H.step(0.3, function()
    -- pressing Restart now must really restart: KOReader's Restart event, and the exit-with-85 fallback after 3 s
    local UI = require("kindleos.update_ui")
    H.restarted, H.event_seen = false, false
    local old_restart = UIManager.restartKOReader
    local old_broadcast = UIManager.broadcastEvent
    local old_quit = UIManager.quit
    UIManager.quit = function(self_, code) if code == 85 then H.restarted = true end end -- (never really quit the test run)
    UIManager.restartKOReader = function() UIManager:quit(85) end
    UIManager.broadcastEvent = function(self_, ev)
        if ev and ev.handler == "onRestart" then H.event_seen = true end
        return old_broadcast(self_, ev)
    end
    H.undo_restart_stub = function() UIManager.restartKOReader = old_restart; UIManager.quit = old_quit; UIManager.broadcastEvent = old_broadcast end
    real_restart_now()
end)
H.step(3.6, function()
    H.check("Restart now sends KOReader's Restart event", H.event_seen, true)
    H.check("and quits for the restart if KOReader is still running", H.restarted, true)
    H.undo_restart_stub()
    H.dismiss_popups()
end)
H.run()
