-- kindleos/term/share.lua: long terminal text keeps its end, cut at a letter; the note gets a title.
package.path = "kindleos.koplugin/?.lua;" .. package.path
local saved
package.preload["kindleos.notes"] = function()
    return { MAX_TEXT = 20, put = function(id, text, title) saved = { id = id, text = text, title = title }; return { text = text, title = title } end }
end
local Share = require("kindleos.term.share")
local fails, total = 0, 0
local function check(name, got, want)
    total = total + 1
    if got ~= want then fails = fails + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
local t, cut = Share.fit("short")
check("short text is kept", t, "short"); check("and not marked cut", cut, false)
t, cut = Share.fit(("a"):rep(15) .. "0123456789")
check("long text keeps its end", t, ("a"):rep(10) .. "0123456789"); check("and is marked cut", cut, true)
check("exactly the limit is kept", Share.fit(("x"):rep(20)), ("x"):rep(20))
-- Arabic letters use 2 bytes: the cut must not start in the middle of one
t = Share.fit(("a"):rep(5) .. ("ك"):rep(10))
check("a cut never starts inside a letter", t:match("^[\216-\219][\128-\191]") ~= nil or t:sub(1, 1):byte() < 128, true)
check("what is kept is whole letters", #t % 2, 0)
check("the title says Terminal and the time", Share.title(1700000000):match("^Terminal %d%d %a%a%a %d%d:%d%d$") ~= nil, true)
local note = Share.save("ls -l\nfile", 1700000000)
check("save makes a new note", saved.id, nil); check("with the text", saved.text, "ls -l\nfile"); check("and a title", saved.title:find("^Terminal ") ~= nil, true)
print(string.format("%d checks, %d failures", total, fails))
os.exit(fails == 0 and 0 or 1)
