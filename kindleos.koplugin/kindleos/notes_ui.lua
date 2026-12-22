-- KindleOS > Notes: a list of notes you can add, edit and delete. They sync with the website (Notes tab).
local InputDialog = require("ui/widget/inputdialog")
local Menu = require("ui/widget/menu")
local Notes = require("kindleos.notes")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local UI = {}

local function items()
    local rows = { { text = "+  " .. _("New note"), new = true } }
    for __, n in ipairs(Notes.list()) do
        rows[#rows + 1] = { text = n.title ~= "" and n.title or _("(no title)"), mandatory = os.date("%d %b", n.updated), note = n }
    end
    if #rows == 1 then
        rows[#rows + 1] = { text = _("No notes yet. Tap New note, or write one on your website."), select_enabled = false }
    end
    return rows
end

--- Edit a note (nil = a new one). on_done is called after saving or deleting.
function UI.edit(note, on_done)
    local dialog
    local buttons = { {
        { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialog) end },
    } }
    if note then
        table.insert(buttons[1], { text = _("Delete"), callback = function()
            UIManager:show(require("ui/widget/confirmbox"):new{
                text = _("Delete this note?"),
                ok_text = _("Delete"),
                ok_callback = function()
                    Notes.remove(note.id)
                    UIManager:close(dialog)
                    if on_done then on_done() end
                end,
            })
        end })
    end
    table.insert(buttons[1], { text = _("Save"), is_enter_default = false, callback = function()
        local saved, reason = Notes.put(note and note.id, dialog:getInputText())
        if not saved then
            UIManager:show(require("ui/widget/infomessage"):new{ text = _(reason or "Could not save this note.") })
            return
        end
        UIManager:close(dialog)
        if on_done then on_done() end
    end })
    dialog = InputDialog:new{
        title = note and (note.title ~= "" and note.title or _("Note")) or _("New note"),
        input = note and note.text or "",
        input_hint = _("Write here"),
        allow_newline = true,
        fullscreen = true,
        buttons = buttons,
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
    return dialog
end

function UI.open()
    local menu
    menu = Menu:new{
        name = "kindleos_notes",
        title = _("Notes"),
        item_table = items(),
        is_borderless = true,
        is_popout = false,
        covers_fullscreen = true,
        items_font_size = 30,
        onMenuChoice = function(__, item)
            if item.new then
                UI.edit(nil, function() menu:switchItemTable(nil, items()) end)
            elseif item.note then
                UI.edit(item.note, function() menu:switchItemTable(nil, items()) end)
            end
        end,
    }
    local menu_swipe = menu.onSwipe
    menu.onSwipe = function(self_, arg, ges)
        if require("kindleos.statuspanel").maybe_show(ges) then return true end
        return menu_swipe(self_, arg, ges)
    end
    UIManager:show(menu)
    return menu
end

return UI
