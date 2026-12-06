package.path = "kindleos.koplugin/?.lua;" .. package.path
local N = require("kindleos.partynames")
local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then failures = failures + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
local function join(t) return table.concat(t, "|") end
check("one per line", join(N.parse("Rayan\nSara\nOmar", 3, "en")), "Rayan|Sara|Omar")
check("commas work too", join(N.parse("Rayan, Sara, Omar", 3, "en")), "Rayan|Sara|Omar")
check("arabic comma and arabic names", join(N.parse("ريان، سارة\nعمر", 3, "ar")), "ريان|سارة|عمر")
check("windows line ends", join(N.parse("a\r\nb\r\nc", 3, "en")), "a|b|c")
check("blank lines are skipped", join(N.parse("\n\nRayan\n\nSara\n", 2, "en")), "Rayan|Sara")
check("missing names become numbers (en)", join(N.parse("Rayan", 3, "en")), "Rayan|Player 2|Player 3")
check("missing names become numbers (ar)", join(N.parse("ريان", 2, "ar")), "ريان|لاعب 2")
check("nothing typed gives numbers", join(N.parse("", 3, "en")), "Player 1|Player 2|Player 3")
check("nil gives numbers", join(N.parse(nil, 2, "en")), "Player 1|Player 2")
check("extra names are ignored", join(N.parse("a\nb\nc\nd", 2, "en")), "a|b")
check("the same name twice gets a number", join(N.parse("Sam\nsam\nSam", 3, "en")), "Sam|sam 2|Sam 3")
check("names are cut to 14 letters", N.parse(("x"):rep(40), 1, "en")[1], ("x"):rep(14))
check("arabic names are cut by letters, not bytes", N.parse(("ك"):rep(30), 1, "ar")[1], ("ك"):rep(14))
check("spaces around names are trimmed", join(N.parse("  Rayan  \n  Sara ", 2, "en")), "Rayan|Sara")
check("control characters are removed", N.parse("Ray\1an", 1, "en")[1], "Rayan")
check("a name with a space inside stays", N.parse("Abu Ali", 1, "en")[1], "Abu Ali")
check("a typed name that looks like a default does not collide", join(N.parse("Player 2\n\n", 2, "en")), "Player 2|Player 2 2")
print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
