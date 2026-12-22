-- "Who was that again?": hold a name in a book and see where it first appeared. The first time a name appears is
-- never later than the place you are reading, so this cannot spoil anything.
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local F = {}

--- The first hit that is a whole word ("Sam" must not stop at "same"). Only Latin letters are checked: Arabic
--- words carry their prefixes ("and Ahmed" is one word), so any match counts there.
function F.first(ui, name)
    local hits = ui.document:findAllText(name, true, 25, 300, false) or {}
    for __, h in ipairs(hits) do
        -- the search also finds pieces of words; the rest of such a word comes as a prefix or suffix
        local before = (h.matched_word_prefix or "") ~= "" and h.matched_word_prefix or h.prev_text or ""
        local after = (h.matched_word_suffix or "") ~= "" and h.matched_word_suffix or h.next_text or ""
        if not (name:match("^%a") and before:match("%a$")) and not (name:match("%a$") and after:match("^%a")) then
            return h
        end
    end
end

function F.show(ui, name)
    name = (name or ""):gsub("^[%s%p]+", ""):gsub("[%s%p]+$", "")
    if name == "" then return end
    local ok, hit = pcall(F.first, ui, name)
    if not ok or not hit then
        return UIManager:show(require("ui/widget/infomessage"):new{ text = string.format(_("Could not find \"%s\" in this book."), name), timeout = 4 })
    end
    local page
    pcall(function() page = ui.document:getPageFromXPointer(hit.start) end)
    local viewer
    viewer = require("ui/widget/textviewer"):new{
        name = "kindleos_first_seen",
        title = page and string.format(_("First seen on page %d"), page) or _("First seen"),
        text = "… " .. (hit.prev_text or "") .. "【" .. (hit.matched_text or name) .. "】" .. (hit.next_text or "") .. " …",
        buttons_table = { {
            { text = _("Go there"), callback = function()
                UIManager:close(viewer)
                ui.link:addCurrentLocationToStack() -- the back gesture returns to where you were
                ui:handleEvent(require("ui/event"):new("GotoXPointer", hit.start, hit.start))
            end },
            { text = _("Close"), callback = function() UIManager:close(viewer) end },
        } },
    }
    UIManager:show(viewer)
    return viewer
end

--- Add the button to the hold menu and to the dictionary window. Only for books with flowing text (EPUB and so on).
function F.attach(ui)
    if not ui or not ui.rolling then return end
    if ui.highlight and ui.highlight.addToHighlightDialog then
        ui.highlight:addToHighlightDialog("13_kindleos_first_seen", function(this)
            return { text = _("First seen"), callback = function()
                local text = this.selected_text and this.selected_text.text
                this:onClose()
                F.show(ui, text)
            end }
        end)
    end
    -- holding one word opens the dictionary, not the hold menu
    if ui.dictionary and ui.dictionary.addToDictButtons then
        ui.dictionary:addToDictButtons({
            id = "kindleos_first_seen",
            text = _("First seen"),
            show_func = function(popup) return not popup.is_wiki end,
            callback = function(popup)
                local word = popup.word
                popup:onClose()
                F.show(ui, word)
            end,
        })
    end
end

return F
