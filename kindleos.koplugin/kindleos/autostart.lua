-- Settings > KindleOS > Start KindleOS when the Kindle turns on.
-- Starting by itself needs a small start-up entry in the Kindle's own system (outside KOReader), and how that is
-- done depends on this Kindle's jailbreak and Jobman. KindleOS does not guess there: a wrong start-up entry could
-- stop the Kindle from starting normally. Until it is known, this screen says what to run so it can be added safely.
local TextViewer = require("ui/widget/textviewer")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local A = {}

A.CHECK = "/var/local/kmc/bin/kpm list; ls /etc/upstart; grep -a -o -i 'app://[A-Za-z0-9._/-]*' /var/local/appreg.db | sort -u | grep -i -E 'job|kpm'"

function A.open()
    UIManager:show(TextViewer:new{
        name = "kindleos_autostart",
        title = _("Start KindleOS when the Kindle turns on"),
        text = _("Not switched on yet.\n\nTo start by itself, KindleOS needs a small start-up entry in the Kindle's own system, and how that is done depends on your jailbreak and Jobman. KindleOS will not guess: a wrong entry could stop the Kindle from starting normally.\n\nOpen Terminal, run this, and send the result to the person who helps you with KindleOS. It only reads; it changes nothing:\n\n") .. A.CHECK
            .. _("\n\nUntil then: tap the KindleOS book once after the Kindle starts. With \"KindleOS only\" on, you never see KOReader's own screens."),
    })
end

return A
