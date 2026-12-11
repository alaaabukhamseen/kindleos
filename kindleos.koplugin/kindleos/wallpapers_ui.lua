-- Screens for KindleOS > Wallpapers.
local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local ButtonTable = require("ui/widget/buttontable")
local Device = require("device")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local ImageWidget = require("ui/widget/imagewidget")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local CenterContainer = require("ui/widget/container/centercontainer")
local TitleBar = require("kindleos.uikit").TitleBar -- (with a Back arrow)
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local Wallpapers = require("kindleos.wallpapers")
local I = require("kindleos.uikit").icons
local _ = require("gettext")

local Screen = Device.screen
local UI = {}

-- ---------------------------------------------------------------------------------------------
-- full-screen preview of one picture, with a button to use it
-- ---------------------------------------------------------------------------------------------
local Preview = InputContainer:extend{ name = "kindleos_wallpaper_preview", covers_fullscreen = true, file = nil, picture = nil }

function Preview:init()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    local title = TitleBar:new{
        width = sw, fullscreen = true, title = self.picture, with_bottom_line = true,
        close_callback = function() self:onClose() end, show_parent = self,
    }
    local buttons = ButtonTable:new{
        width = sw - 40,
        buttons = { {
            { text = _("Use only this one"), callback = function() self:onUse() end },
            { text = _("Close"), callback = function() self:onClose() end },
        } },
        show_parent = self,
    }
    local image_h = sh - title:getSize().h - buttons:getSize().h - 40
    self.image = ImageWidget:new{ file = self.file, width = sw - 40, height = image_h, scale_factor = 0, file_do_cache = false }
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, bordersize = 0, padding = 0, margin = 0, width = sw, height = sh,
        VerticalGroup:new{
            align = "center",
            title,
            CenterContainer:new{ dimen = Geom:new{ w = sw, h = image_h + 20 }, self.image },
            CenterContainer:new{ dimen = Geom:new{ w = sw, h = buttons:getSize().h + 20 }, buttons },
        },
    }
end

function Preview:onUse()
    local ok, why = Wallpapers.use_single(self.picture)
    self:onClose()
    if ok then UI.open() else UIManager:show(InfoMessage:new{ text = _("This picture could not be used: ") .. tostring(why) }) end
end

function Preview:onClose()
    UIManager:close(self)
    UIManager:setDirty("all", "ui")
    return true
end

-- ---------------------------------------------------------------------------------------------
-- picture list
-- ---------------------------------------------------------------------------------------------
function UI.choose_one()
    local names = Wallpapers.list()
    if #names == 0 then return UI.how_to_add() end
    local dialog
    local rows = {}
    for _, name in ipairs(names) do
        rows[#rows + 1] = { {
            text = name,
            callback = function()
                UIManager:close(dialog)
                UIManager:show(Preview:new{ file = Wallpapers.dir() .. "/" .. name, picture = name })
            end,
        } }
    end
    rows[#rows + 1] = { { text = _("Back"), callback = function() UIManager:close(dialog); UI.open() end } }
    dialog = ButtonDialog:new{ title = _("Choose a picture"), buttons = rows, rows_per_page = 8 }
    UIManager:show(dialog)
end

function UI.how_to_add()
    UIManager:show(InfoMessage:new{
        text = _("Put .png or .jpg pictures (1072x1448 looks best) in this folder on the Kindle:") .. "\n\n"
            .. Wallpapers.dir() .. "\n\n"
            .. _("On your PC: make them with make_wallpaper.py and send them with send_wallpaper.sh."),
    })
end

-- ---------------------------------------------------------------------------------------------
-- main wallpapers dialog
-- ---------------------------------------------------------------------------------------------
function UI.status_text()
    local count = #Wallpapers.list()
    local mode = Wallpapers.mode()
    local now
    if mode == "random" then now = _("one of your pictures, picked at random")
    elseif mode == "order" then now = _("your pictures, one after the other")
    elseif mode == "single" then now = _("only") .. " " .. (Wallpapers.single_name() or "?")
    else now = _("KOReader's normal sleep screen") end
    return string.format(_("%d pictures on the Kindle."), count) .. "\n" .. _("Sleep screen: ") .. now
end

function UI.open()
    local dialog
    local function again(fn)
        return function()
            UIManager:close(dialog)
            if fn then fn() end
            UI.open()
        end
    end
    local function need_pictures(fn)
        return function()
            if #Wallpapers.list() == 0 then
                UIManager:close(dialog)
                UI.how_to_add()
            else
                again(fn)()
            end
        end
    end
    dialog = ButtonDialog:new{
        title = I.image .. "  " .. _("Wallpapers") .. "\n\n" .. UI.status_text(),
        title_align = "center",
        buttons = {
            {
                { text = I.sync .. "  " .. _("Random each time"), callback = need_pictures(function() Wallpapers.use_all(true) end) },
                { text = I.list .. "  " .. _("In order"), callback = need_pictures(function() Wallpapers.use_all(false) end) },
            },
            { { text = I.image .. "  " .. _("Choose one picture..."), callback = function() UIManager:close(dialog); UI.choose_one() end } },
            { { text = I.moon .. "  " .. _("Normal sleep screen"), callback = again(function() Wallpapers.restore() end) } },
            { { text = I.download .. "  " .. _("How to add pictures"), callback = function() UIManager:close(dialog); UI.how_to_add() end } },
            { { text = _("Close"), callback = function() UIManager:close(dialog) end } },
        },
    }
    UIManager:show(dialog)
end

UI.Preview = Preview
return UI
