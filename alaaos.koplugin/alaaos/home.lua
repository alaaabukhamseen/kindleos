-- The Alaa OS home screen.
local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local Button = require("ui/widget/button")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Size = require("ui/size")
local Games = require("alaaos.games")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextWidget = require("ui/widget/textwidget")
local TitleBar = require("ui/widget/titlebar")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("gettext")

local Screen = Device.screen

local Home = InputContainer:extend{
    name = "alaaos_home",
    covers_fullscreen = true,
}

function Home:init()
    pcall(function() require("alaaos.keyboard").enable_arabic_once() end) -- the globe key gets Arabic, once
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    local pad = Screen:scaleBySize(16)

    local title = TitleBar:new{
        width = sw,
        fullscreen = true,
        title = "Alaa OS",
        title_face = Font:getFace("tfont", 40),
        with_bottom_line = true,
        close_callback = function() self:onClose() end,
        show_parent = self,
    }

    -- one line that tells the truth about the website connection (centred again every time its text changes)
    self.status = TextWidget:new{
        text = require("alaaos.sync_ui").home_status(),
        face = Font:getFace("cfont", 22),
        max_width = sw - 2 * pad,
    }
    local status_box = CenterContainer:new{ dimen = Geom:new{ w = sw, h = self.status:getSize().h }, self.status }

    local UIKit = require("alaaos.uikit")
    local I = UIKit.icons
    -- the first button follows the connection: "Connect to my website" until you did it once, then simply "Sync now"
    self.sync_button = Button:new{
        text = self:syncLabel(),
        width = sw - 2 * pad,
        bordersize = Size.border.thick,
        radius = Screen:scaleBySize(14),
        padding_v = Screen:scaleBySize(22),
        text_font_size = 30,
        text_font_bold = true,
        callback = function()
            require("alaaos.sync_ui").sync_now(function() self:refreshStatus() end)
        end,
        show_parent = self,
    }
    -- Continue reading: the book last opened, with its progress. With no book yet it opens My library instead.
    local book = require("alaaos.continue").current()
    local percent = ""
    if book then
        if book.done then percent = _("Finished")
        elseif book.percent then percent = string.format("%d%%", math.floor(book.percent * 100 + 0.5)) end
    end
    self.continue_row = UIKit.Row:new{
        icon = I.book,
        title = book and book.title or _("Continue reading"),
        subtitle = book and _("Continue reading") or _("Tap to open My library"),
        right = percent,
        width = sw - 2 * pad,
        height = Screen:scaleBySize(96),
        callback = function() self:openContinue() end,
    }
    -- 2 x 3 grid of big tiles
    local gap = Screen:scaleBySize(14)
    local tw = math.floor((sw - 2 * pad - gap) / 2)
    local th = Screen:scaleBySize(118)
    local function tile(icon, label, cb, width)
        return UIKit.Tile:new{ icon = icon, label = label, width = width or tw, height = th, callback = cb }
    end
    self.tiles = {
        tile(I.gamepad, _("Games"), function() self:openGames() end),
        tile(I.image, _("Wallpapers"), function() require("alaaos.wallpapers_ui").open() end),
        tile(I.book, _("My library"), function() require("alaaos.library").open{ home = self } end),
        tile(I.file, _("Notes"), function() require("alaaos.notes_ui").open() end),
        tile(I.terminal, _("Terminal"), function() self:openTerminal() end),
        tile(I.cog, _("Connection"), function() require("alaaos.sync_ui").open() end),
    }
    local grid = VerticalGroup:new{
        align = "center",
        HorizontalGroup:new{ self.tiles[1], HorizontalSpan:new{ width = gap }, self.tiles[2] },
        VerticalSpan:new{ width = gap },
        HorizontalGroup:new{ self.tiles[3], HorizontalSpan:new{ width = gap }, self.tiles[4] },
        VerticalSpan:new{ width = gap },
        HorizontalGroup:new{ self.tiles[5], HorizontalSpan:new{ width = gap }, self.tiles[6] },
    }
    self.update_button = Button:new{
        text = string.format(_("Alaa OS %s  -  Update"), require("alaaos.version")),
        bordersize = 0,
        text_font_size = 24,
        callback = function() require("alaaos.update_ui").open() end,
        show_parent = self,
    }
    self.buttons = VerticalGroup:new{
        align = "center",
        self.sync_button,
        VerticalSpan:new{ width = gap },
        self.continue_row,
        VerticalSpan:new{ width = gap },
        grid,
        VerticalSpan:new{ width = pad },
        self.update_button,
    }

    self.ges_events = { Swipe = { GestureRange:new{ ges = "swipe", range = self.dimen } } }
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        bordersize = 0,
        padding = 0,
        margin = 0,
        width = sw,
        height = sh,
        VerticalGroup:new{
            align = "center",
            title,
            VerticalSpan:new{ width = pad },
            status_box,
            VerticalSpan:new{ width = pad },
            self.buttons,
        },
    }
end

--- Swipe down from the top (or up from the bottom): date, time, battery, Wi-Fi, like the normal Kindle's top bar.
function Home:onSwipe(arg, ges)
    return require("alaaos.statuspanel").maybe_show(ges) or nil
end

function Home:syncLabel()
    return require("alaaos.sync").is_configured() and _("Sync now") or _("Connect to my website")
end

--- Update the status line and the first button after something changed (a sync, a new login).
function Home:refreshStatus()
    self.status:setText(require("alaaos.sync_ui").home_status())
    self.sync_button:setText(self:syncLabel(), self.sync_button.width)
    UIManager:setDirty(self, "ui")
end

--- The "Continue reading" row: open the last book, or My library when there is none yet.
function Home:openContinue()
    local Continue = require("alaaos.continue")
    local book = Continue.current()
    if not book then return require("alaaos.library").open{ home = self } end
    UIManager:close(self)
    UIManager:setDirty("all", "ui")
    Continue.open(book.path)
end

--- Terminal tile: starts KOReader's own terminal emulator (the "Terminal emulator" plugin, a basic VT52 screen with
--- an on-screen keyboard). The plugin is a child of the file manager / reader, so the event is broadcast to all widgets.
function Home:openTerminal()
    local Event = require("ui/event")
    local InfoMessage = require("ui/widget/infomessage")
    local plugged = false
    local ok, FileManager = pcall(require, "apps/filemanager/filemanager")
    if ok and FileManager.instance and FileManager.instance.terminal then plugged = true end
    local ReaderUI = package.loaded["apps/reader/readerui"]
    if ReaderUI and ReaderUI.instance and ReaderUI.instance.terminal then plugged = true end
    if not plugged then
        UIManager:show(InfoMessage:new{ text = _("The terminal is not available here. KOReader's Terminal emulator plugin is missing or turned off.") })
        return
    end
    UIManager:broadcastEvent(Event:new("TerminalStart"))
end

function Home:openGames()
    local dialog
    local rows = {}
    for _, game in ipairs(Games) do
        rows[#rows + 1] = { {
            text = game.name,
            callback = function()
                UIManager:close(dialog)
                game.open()
                -- closing the menu only refreshed the menu's own corner of the e-ink screen: repaint all of it,
                -- or the game shows in that corner and the rest still shows the home screen
                UIManager:scheduleIn(0.2, function() UIManager:setDirty("all", "full") end)
            end,
        } }
    end
    dialog = ButtonDialog:new{ title = _("Games"), buttons = rows }
    UIManager:show(dialog)
end

function Home:onClose()
    UIManager:close(self)
    UIManager:setDirty("all", "ui")
    return true
end

return Home
