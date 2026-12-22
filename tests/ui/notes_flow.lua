local H = dofile(os.getenv("KINDLEOS_UI_DIR") .. "/harness.lua")
local UIManager = require("ui/uimanager")
local Sync = require("kindleos.sync")
local Notes = require("kindleos.notes")
local NotesUI = require("kindleos.notes_ui")
local JSON = require("json")
local site, admin_pw, device_pw = os.getenv("KINDLEOS_SITE"), os.getenv("KINDLEOS_ADMIN_PW"), os.getenv("KINDLEOS_DEVICE_PW")

local function curl(method, path, body)
    local cmd = string.format("curl -s -X %s -u 'kindle:%s' -H 'Content-Type: application/json' %s%s %s", method, admin_pw, site, path, body and ("-d '" .. body .. "'") or "")
    local p = io.popen(cmd); local out = p:read("*a"); p:close()
    return out
end
local function site_notes() return JSON.decode(curl("GET", "/api/notes")).notes end
local function find_note(list, text) for _, n in ipairs(list) do if n.text == text and not n.deleted then return n end end end

local now = os.time()
local menu

H.step(0.5, function()
    H.dismiss_popups()
    H.check("no notes at the start", #Notes.list(), 0)
    H.check("connect", (Sync.set_credentials(site, device_pw)), true)
    -- a note written on the website
    curl("POST", "/api/notes", string.format('{"notes":[{"id":"web-note-aaa","title":"From the web","text":"hello from the website","updated":%d}]}', now))
    -- a note written on the Kindle
    local n = Notes.put(nil, "Buy milk\nand eggs")
    H.check("a new note is saved", n ~= nil and n.title == "Buy milk", true)
    H.check("its text is kept with the new line", Notes.list()[1].text, "Buy milk\nand eggs")
    H.check("an empty note is not saved", Notes.put(nil, "   \n "), nil)
    H.check("still one note", #Notes.list(), 1)
end)
H.step(0.2, function()
    local r = Sync.run()
    H.check("sync works", r.error, nil)
    H.check("sync reports the notes", r.notes_line ~= nil and r.notes_line:find("Notes:", 1, true) ~= nil, true)
    H.check("the website's note arrived", find_note(Notes.list(), "hello from the website") ~= nil, true)
    H.check("the Kindle's note went to the website", find_note(site_notes(), "Buy milk\nand eggs") ~= nil, true)
    H.check("both notes are on the Kindle", #Notes.list(), 2)
end)
H.step(0.2, function()
    -- edit on the Kindle, then sync: the website gets the new text
    local mine = find_note(Notes.list(), "Buy milk\nand eggs")
    Notes.put(mine.id, "Buy milk, eggs and bread")
    local r = Sync.run()
    H.check("second sync works", r.error, nil)
    H.check("the website has the edited text", find_note(site_notes(), "Buy milk, eggs and bread") ~= nil, true)
    H.check("and not the old one", find_note(site_notes(), "Buy milk\nand eggs"), nil)
    H.check("the title stays the first one", find_note(site_notes(), "Buy milk, eggs and bread").title, "Buy milk")
end)
H.step(0.2, function()
    -- delete on the website: the Kindle drops it at the next sync
    curl("POST", "/api/notes", string.format('{"notes":[{"id":"web-note-aaa","title":"From the web","text":"","updated":%d,"deleted":true}]}', os.time() + 10))
    local r = Sync.run()
    H.check("third sync works", r.error, nil)
    H.check("the deleted note is gone from the Kindle", find_note(Notes.list(), "hello from the website"), nil)
    H.check("the other note is still there", #Notes.list(), 1)
    -- delete on the Kindle: the website drops it
    H.check("delete on the Kindle", Notes.remove(Notes.list()[1].id), true)
    H.check("nothing left on the Kindle", #Notes.list(), 0)
    Sync.run()
    H.check("the website lists no live notes", #(function() local t = {} for _, n in ipairs(site_notes()) do if not n.deleted then t[#t + 1] = n end end return t end)(), 0)
end)
H.step(0.2, function()
    -- a wrong password never loses notes: they stay on the Kindle
    Notes.put(nil, "kept safe")
    local cfg = Sync.config()
    cfg.password = "wrong-password"
    local res, err = Notes.sync(cfg)
    H.check("a failed notes sync says why", res == nil and err ~= nil, true)
    H.check("and keeps the notes", find_note(Notes.list(), "kept safe") ~= nil, true)
end)
H.step(0.2, function()
    -- the screen
    menu = NotesUI.open()
end)
H.step(0.5, function()
    H.check("notes screen lists New note first", menu.item_table[1].new, true)
    H.check("and the note", menu.item_table[2].note.text, "kept safe")
    H.shot("90_notes_list")
    -- write a new note through the editor
    local dialog = NotesUI.edit(nil, function() menu:switchItemTable(nil, (function()
        local rows = { { text = "+  New note", new = true } }
        for _, n in ipairs(Notes.list()) do rows[#rows + 1] = { text = n.title, note = n } end
        return rows
    end)()) end)
    dialog:setInputText("Typed in the editor")
    H.shot("91_note_editor")
    local save = dialog.buttons[1][#dialog.buttons[1]]
    H.check("the editor has a Save button", save.text, "Save")
    save.callback()
end)
H.step(0.4, function()
    H.check("the typed note was saved", find_note(Notes.list(), "Typed in the editor") ~= nil, true)
    local n = find_note(Notes.list(), "Typed in the editor")
    local dialog = NotesUI.edit(n, function() end)
    local del
    for _, b in ipairs(dialog.buttons[1]) do if b.text == "Delete" then del = b end end
    H.check("an existing note can be deleted from the editor", del ~= nil, true)
    del.callback()
    H.check("delete asks first", find_note(Notes.list(), "Typed in the editor") ~= nil, true)
    UIManager:getTopmostVisibleWidget().ok_callback()
    H.check("it is gone", find_note(Notes.list(), "Typed in the editor"), nil)
    -- the swipe panel works over the notes screen too
    H.check("a swipe from the top shows the status panel", menu:onSwipe(nil, { direction = "south", pos = { y = 30 } }), true)
end)
H.step(0.3, function()
    local top = UIManager:getTopmostVisibleWidget()
    if top and top.name == "kindleos_status_panel" then top:onTap() end
end)
-- "Copy and send to website" from the terminal: the text becomes a note, and the sync takes it to the website
H.step(0.3, function()
    local Share = require("kindleos.term.share")
    local note = Share.save("$ ls\nfile1  file2\n")
    H.check("the terminal text is saved as a note", note ~= nil and note.title:find("^Terminal ") ~= nil, true)
    H.check("it is pushed to the website", Share.push(), true)
end)
H.step(1.0, function()
    local n = find_note(site_notes(), "$ ls\nfile1  file2\n")
    H.check("the note arrived on the website", n ~= nil, true)
end)
H.run()
