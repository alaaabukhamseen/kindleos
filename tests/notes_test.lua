package.path = "kindleos.koplugin/?.lua;" .. package.path
-- only the pure rules (merge, clean) are tested here; the sync and the screens run inside KOReader (tests/ui/notes_flow.lua)
package.preload["datastorage"] = function() return { getSettingsDir = function() return "/tmp" end } end
package.preload["json"] = function() return { encode = function() return "" end, decode = function() return {} end } end
local stored
local store = {
    readSetting = function() return stored end,
    saveSetting = function(_, _, list) stored = list end,
    flush = function() end,
}
package.preload["luasettings"] = function() return { open = function() return store end } end
package.preload["kindleos.net"] = function() return {} end
local N = require("kindleos.notes")
local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then failures = failures + 1; local clock = os.time
os.time = function() return 1800000000 end
local first = N.put(nil, "first")
N.put(first.id, "edited")
check("same-second edit persists", N.list()[1].text, "edited")
check("same-second delete wins", N.remove(first.id), true)
check("edited note is gone", #N.list(), 0)
local too_long = ("a"):rep(N.MAX_TEXT + 1)
check("oversize save refused", N.put(nil, too_long), nil)
stored = N.merge({}, many, 1000)
local last_id = stored[#stored].id
check("301st note refused", N.put(nil, "another"), nil)
check("oldest note retained", N.list()[N.MAX_NOTES].id, last_id)
check("existing note still editable when full", N.put(last_id, "revised").text, "revised")
os.time = clock
print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
local a = { id = "note-aaaa", title = "A", text = "old", updated = 100 }
local m = N.merge({ a }, { { id = "note-aaaa", title = "A", text = "newer", updated = 200 }, { id = "note-bbbb", title = "B", text = "", updated = 50 } }, 1000)
check("two notes", #m, 2)
check("newest edit wins", m[1].text, "newer")
check("an older edit never wins", N.merge({ a }, { { id = "note-aaaa", title = "A", text = "older", updated = 50 } }, 1000)[1].text, "old")
local tie = N.merge({ a }, { { id = "note-aaaa", updated = 100, deleted = true } }, 1000)
check("a deletion wins a tie", tie[1].deleted, true)
check("a deleted note has no text", tie[1].text, "")
for i, bad in ipairs({ 5, "x", { id = "../x", updated = 1 }, { id = "short", updated = 1 }, { id = "ok-idok", updated = -1 }, { id = "ok-idok", updated = 1.5 }, { id = "ok-idok" }, { id = "a b c d e f", updated = 1 }, { id = ("x"):rep(41), updated = 1 } }) do
    check("refused " .. i, N.clean(bad), nil)
end
local long = N.clean({ id = "note-long", title = ("t"):rep(500), text = ("x"):rep(50000) .. "\0", updated = 1 })
check("title is cut", #long.title, 120)
check("text is cut", #long.text, 20000)
local arabic = N.clean({ id = "note-arab", title = ("ك"):rep(100), text = "", updated = 1 })
check("a cut never splits a letter", arabic.title:len() % 2, 0)
check("cut Arabic is still whole letters", arabic.title:match("^[\216-\219][\128-\191]") ~= nil, true)
check("controls are removed", N.clean({ id = "note-ctrl", title = "a\1b\127c", text = "x\0y\ttab", updated = 1 }).title, "abc")
check("tabs and newlines stay", N.clean({ id = "note-ctrl", title = "", text = "x\ty\nz", updated = 1 }).text, "x\ty\nz")
check("old deletions are forgotten", #N.merge({ { id = "note-gone", updated = 10, deleted = true } }, {}, 10 + 61 * 24 * 3600), 0)
check("recent deletions are kept", #N.merge({ { id = "note-gone", updated = 10, deleted = true } }, {}, 10 + 59 * 24 * 3600), 1)
local many = {}
for i = 1, 400 do many[i] = { id = string.format("note-%04d", i), title = "n", text = "", updated = i } end
check("at most 300 notes", #N.merge({}, many, 1000), 300)
check("the newest are kept", N.merge({}, many, 1000)[1].updated, 400)
check("title from first line", N.title_from("  Shopping list\nmilk"), "Shopping list")
check("title from nothing", N.title_from(""), "")
local locked = N.merge({}, { { id = "note-lock1", title = "x", text = "evil", updated = 4000000000 } }, 1800000000)
check("a far-future date is clamped", locked[1].updated <= 1800000000 + 24 * 3600, true)
local edited = N.merge(locked, { { id = "note-lock1", title = "x", text = "mine", updated = 1800000000 + 3 * 24 * 3600 } }, 1800000000 + 3 * 24 * 3600 + 5)
check("a later honest edit wins again", edited[1].text, "mine")
print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
