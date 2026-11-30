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
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    self.dimen = Geom:new{ x = 0, y = 0, w = sw, h = sh }
    local pad = Screen:scaleBySize(16)

    local title = TitleBar:new{
        width = sw,
        fullscreen = true,
        title = "Alaa OS",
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

    -- big bordered buttons: easy to hit on an e-ink touch screen
    local function big_button(text, callback)
        return Button:new{
            text = text,
            width = sw - 4 * pad,
            bordersize = Size.border.button * 2,
            radius = Screen:scaleBySize(10),
            padding_v = Screen:scaleBySize(26),
            text_font_size = 30,
            callback = callback,
            show_parent = self,
        }
    end
    -- the first button follows the connection: "Connect to my website" until you did it once, then simply "Sync now"
    self.sync_button = big_button(self:syncLabel(), function()
        require("alaaos.sync_ui").sync_now(function() self:refreshStatus() end)
    end)
    self.buttons = VerticalGroup:new{
        align = "center",
        self.sync_button,
        VerticalSpan:new{ width = pad * 2 },
        big_button(_("Games"), function() self:openGames() end),
        VerticalSpan:new{ width = pad * 2 },
        big_button(_("Wallpapers"), function() require("alaaos.wallpapers_ui").open() end),
        VerticalSpan:new{ width = pad * 2 },
        big_button(_("My library"), function() require("alaaos.library").open{ home = self } end),
        VerticalSpan:new{ width = pad * 2 },
        HorizontalGroup:new{
            align = "center",
            Button:new{
                text = _("Website connection"),
                bordersize = 0,
                text_font_size = 24,
                callback = function() require("alaaos.sync_ui").open() end,
                show_parent = self,
            },
            HorizontalSpan:new{ width = pad * 2 },
            Button:new{
                text = string.format(_("Alaa OS %s  -  Update"), require("alaaos.version")),
                bordersize = 0,
                text_font_size = 24,
                callback = function() require("alaaos.update_ui").open() end,
                show_parent = self,
            },
        },
    }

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
            VerticalSpan:new{ width = pad * 2 },
            status_box,
            VerticalSpan:new{ width = pad * 3 },
            self.buttons,
        },
    }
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

function Home:openGames()
    local dialog
    local rows = {}
    for _, game in ipairs(Games) do
        rows[#rows + 1] = { {
            text = game.name,
            callback = function()
                UIManager:close(dialog)
                game.open()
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
