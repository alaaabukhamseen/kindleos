-- The KindleOS home screen.
local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local Button = require("ui/widget/button")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Size = require("ui/size")
local Games = require("kindleos.games")
local Refresh = require("kindleos.refresh")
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
    name = "kindleos_home",
    covers_fullscreen = true,
}

function Home:init()
    pcall(function() require("kindleos.keyboard").enable_arabic_once() end) -- the globe key gets Arabic, once
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    local pad = Screen:scaleBySize(16)

    local title = TitleBar:new{
        width = sw,
        fullscreen = true,
        title = "KindleOS",
        title_face = Font:getFace("tfont", 40),
        with_bottom_line = true,
        close_callback = function() self:onCloseButton() end,
        show_parent = self,
    }

    -- one line that tells the truth about the website connection (centred again every time its text changes)
    self.status = TextWidget:new{
        text = require("kindleos.sync_ui").home_status(),
        face = Font:getFace("cfont", 22),
        max_width = sw - 2 * pad,
    }
    local status_box = CenterContainer:new{ dimen = Geom:new{ w = sw, h = self.status:getSize().h }, self.status }
    -- next prayer (when a city is chosen in Settings > Language and time): "Asr 14:46  -  in 1 h 20 min"
    local prayer_line = require("kindleos.prayer").home_line()
    self.prayer = Button:new{
        text = prayer_line or " ", bordersize = 0, text_font_size = 22, text_font_bold = false,
        callback = function() require("kindleos.prayer").show_today() end, show_parent = self,
    }
    self.has_prayer = prayer_line ~= nil

    local UIKit = require("kindleos.uikit")
    local I = UIKit.icons
    -- the first button follows the connection: "Connect to my website" until you did it once, then simply "Sync now"
    self.sync_button = Button:new{
        text = self:syncLabel(),
        width = sw - 2 * pad,
        bordersize = Size.border.thick,
        radius = Screen:scaleBySize(14),
        padding_v = Screen:scaleBySize(self.has_prayer and 10 or 22), -- (slimmer when the prayer line is shown)
        text_font_size = 30,
        text_font_bold = true,
        callback = function()
            require("kindleos.sync_ui").sync_now(function() self:refreshStatus() end)
        end,
        show_parent = self,
    }
    -- Continue reading: the book last opened, with its progress. With no book yet it opens My library instead.
    local book = require("kindleos.continue").current()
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
        height = Screen:scaleBySize(self.has_prayer and 86 or 96),
        callback = function() self:openContinue() end,
    }
    -- 3 x 3 grid of big tiles
    local gap = Screen:scaleBySize(14)
    local tw = math.floor((sw - 2 * pad - 2 * gap) / 3)
    local th = Screen:scaleBySize(84)
    -- the tiles that open a plain screen flash the whole screen after it opens, when "Other screens" says so
    -- (Games does its own full repaint; Terminal, My library and Tools flash according to their own screen)
    local function tile(icon, label, cb, width, keep)
        return UIKit.Tile:new{ icon = icon, label = label, width = width or tw, height = th, callback = keep and cb or Refresh.after("other", cb) }
    end
    self.tiles = {
        tile(I.gamepad, _("Games"), function() self:openGames() end, nil, true),
        tile(I.image, _("Wallpapers"), function() require("kindleos.wallpapers_ui").open() end),
        tile(I.book, _("My library"), function() require("kindleos.library").open{ home = self } end, nil, true),
        tile(I.file, _("Notes"), function() require("kindleos.notes_ui").open() end),
        tile(I.terminal, _("Terminal"), function() self:openTerminal() end, nil, true),
        tile(I.cog, _("Connection"), function() require("kindleos.sync_ui").open() end),
        tile(I.wrench, _("Tools"), function() require("kindleos.tools.menu").open() end, nil, true),
        tile(I.cloud, _("Weather"), function() require("kindleos.weather_screen").open() end, nil, true),
        tile(I.tv, _("TV remote"), function() require("kindleos.tv.remote_screen").open() end, nil, true),
        tile(I.sliders, _("Settings"), function() require("kindleos.settings_ui").open{ home = self } end, nil, true),
        tile(I.briefcase, _("Jobman"), function() require("kindleos.settings_ui").open_jobman() end, nil, true),
        Home.kindleos_only()
            and tile(I.clock, _("Prayer times"), function() require("kindleos.prayer").show_today() end, nil, true)
            or tile(I.folder_open, _("KOReader"), function() self:openKOReader() end, nil, true),
    }
    local grid = VerticalGroup:new{
        align = "center",
        HorizontalGroup:new{ self.tiles[1], HorizontalSpan:new{ width = gap }, self.tiles[2], HorizontalSpan:new{ width = gap }, self.tiles[3] },
        VerticalSpan:new{ width = gap },
        HorizontalGroup:new{ self.tiles[4], HorizontalSpan:new{ width = gap }, self.tiles[5], HorizontalSpan:new{ width = gap }, self.tiles[6] },
        VerticalSpan:new{ width = gap },
        HorizontalGroup:new{ self.tiles[7], HorizontalSpan:new{ width = gap }, self.tiles[8], HorizontalSpan:new{ width = gap }, self.tiles[9] },
        VerticalSpan:new{ width = gap },
        HorizontalGroup:new{ self.tiles[10], HorizontalSpan:new{ width = gap }, self.tiles[11], HorizontalSpan:new{ width = gap }, self.tiles[12] },
    }
    self.update_button = Button:new{
        text = string.format(_("KindleOS %s  -  Update"), require("kindleos.version")),
        bordersize = 0,
        text_font_size = 24,
        callback = function() require("kindleos.update_ui").open() end,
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
            self.has_prayer and self.prayer or VerticalSpan:new{ width = 0 },
            VerticalSpan:new{ width = pad },
            self.buttons,
        },
    }
    -- your own picture behind the home screen (Settings > Screen > Home screen background)
    local bg = G_reader_settings:readSetting("kindleos_home_background")
    if bg and require("libs/libkoreader-lfs").attributes(bg, "mode") == "file" then
        local ok, img = pcall(function()
            return require("ui/widget/imagewidget"):new{ file = bg, width = sw, height = sh, scale_factor = 0, file_do_cache = false }
        end)
        if ok and img then
            self[1].background = nil
            self[1] = require("ui/widget/overlapgroup"):new{ dimen = Geom:new{ w = sw, h = sh }, img, self[1] }
        end
    end
    -- the prayer countdown stays right while the home screen is open
    if self.has_prayer then self:schedulePrayerUpdate() end
end

function Home:schedulePrayerUpdate()
    local me = self
    self.prayer_task = function()
        if not Home.visible() then return end
        local line = require("kindleos.prayer").home_line()
        if line then me.prayer:setText(line, me.prayer.width); UIManager:setDirty(me, "ui") end
        UIManager:scheduleIn(60, me.prayer_task)
    end
    UIManager:scheduleIn(60, self.prayer_task)
end

function Home:onCloseWidget()
    if self.prayer_task then UIManager:unschedule(self.prayer_task) end
end

--- Swipe down from the top (or up from the bottom): date, time, battery, Wi-Fi, like the normal Kindle's top bar.
function Home:onSwipe(arg, ges)
    return require("kindleos.statuspanel").maybe_show(ges) or nil
end

function Home:syncLabel()
    return require("kindleos.sync").is_configured() and _("Sync now") or _("Connect to my website")
end

--- Update the status line and the first button after something changed (a sync, a new login).
function Home:refreshStatus()
    self.status:setText(require("kindleos.sync_ui").home_status())
    self.sync_button:setText(self:syncLabel(), self.sync_button.width)
    UIManager:setDirty(self, "ui")
end

--- The "Continue reading" row: open the last book, or My library when there is none yet.
function Home:openContinue()
    local Continue = require("kindleos.continue")
    local book = Continue.current()
    if not book then return require("kindleos.library").open{ home = self } end
    UIManager:close(self)
    UIManager:setDirty("all", "ui")
    Continue.open(book.path)
end

--- Terminal tile: KindleOS's own terminal (a real shell with colours dropped, cursor movement, vi / nano / less / top).
function Home:openTerminal()
    require("kindleos.term.screen").open{ cwd = "/mnt/us" }
end

function Home:openGames()
    local dialog
    local rows = {}
    for __, game in ipairs(Games) do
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

--- Where the X at the top goes: "kindle" (default: straight back to the Kindle's home screen) or "koreader".
function Home.x_goes_to()
    if Home.kindleos_only() then return "kindle" end
    return G_reader_settings:readSetting("kindleos_x_goes_to") == "koreader" and "koreader" or "kindle"
end

--- KindleOS only (default): KOReader's own screens are hidden; KindleOS is what you see. Settings > KindleOS.
function Home.kindleos_only()
    return G_reader_settings:nilOrTrue("kindleos_only")
end

function Home:onCloseButton()
    if Home.x_goes_to() == "koreader" then return self:onClose() end
    UIManager:close(self)
    require("kindleos.kindle").exit_to_kindle()
    return true
end

--- The KOReader tile: KOReader's own file browser (KindleOS stays one tap away in its Tools menu).
function Home:openKOReader()
    self:onClose()
end

--- Is the KindleOS home screen open?
function Home.visible()
    for __, w in ipairs(UIManager._window_stack) do
        if w.widget and w.widget.name == "kindleos_home" then return true end
    end
    return false
end

return Home
