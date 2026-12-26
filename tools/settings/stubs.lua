-- What KnoxSettings.lua touches, outside the game (tools/settings/test.ps1): the
-- real KnoxTheme / KnoxControls / KnoxOrder / KnoxWindowDrag over made-up fonts
-- (a letter is 7 px, a capital's line 16), ISPanel as far as a window goes, a
-- screen whose height the test sets, the mouse the test moves.
require = function() end
ISWearClothing = {}
ISClothingExtraAction = {}
ISWorldObjectContextMenu = {}

clock = 1000
function getTimestampMs() return clock end
-- (a text the length of a real one: its key twice, so wraps and widths are tried)
function getText(key, ...) return key .. " " .. key end
SCREEN = {w = 1920, h = 1080}
local core = {getScreenWidth = function() return SCREEN.w end, getScreenHeight = function() return SCREEN.h end,
              isCelsius = function() return true end,
              getOptionFontSizeReal = function() return 1 end, DelayResetLua = function() end,
              getOptionLanguageName = function() return "EN" end}
function getCore() return core end
-- (the main menu's recordings off: the see-through pictures draw its still picture - settings_v2, 2026-11-17)
Core = {getInstance = function() return {getOptionDoVideoEffects = function() return false end} end}
function getPlayer() return PLAYER end
PLAYER = {isDead = function() return false end, getPlayerNum = function() return 0 end}
function getSpecificPlayer() return PLAYER end
function getFileReader() return nil end
function getFileWriter() return {write = function() end, writeln = function() end, close = function() end} end
function getSoundManager() return {playUISound = function() end} end
function getTexture() return nil end
function getItemNameFromFullType(name) return name end
function isClient() return false end
function isServer() return false end
MOUSE = {down = {}}
function isMouseButtonDown(b) return MOUSE.down[b] == true end
-- (the screen's mouse: a click in the window's head starts moving it, KnoxWindowDrag)
function getMouseX() return 0 end
function getMouseY() return 0 end
function isKeyDown() return false end
Keyboard = {KEY_ESCAPE = 1, KEY_DELETE = 211, KEY_BACK = 14, KEY_LSHIFT = 42, KEY_RSHIFT = 54,
            KEY_LCONTROL = 29, KEY_RCONTROL = 157, KEY_LMENU = 56, KEY_RMENU = 184, KEY_TAB = 15, KEY_M = 50}
setmetatable(Keyboard, {__index = function() return 0 end})
Translator = {getLanguage = function() return {name = function() return "EN" end} end}

local events = {}
Events = setmetatable({}, {__index = function(t, k)
    local e = {list = {}, Remove = function() end}
    e.Add = function(f) table.insert(e.list, f) end
    rawset(t, k, e)
    return e
end})

-- the Java part's fonts
function knoxFontHeight(style, size) return 16 end
function knoxTextWidth(style, size, s) return #s * 7 end
function knoxTextInk(style, size, s) return "0,3," .. (#s * 7) .. ",14" end
function knoxFontReady() return true end
function knoxFontCovers() return true end
function getTextOrNull(key) return key end
function getKeyName(k) return "K" .. k end
function knoxDrawText() DRAWN = DRAWN + 1 end
function knoxJavaVersion() return 61 end
local tm = {getFontHeight = function() return 16 end, MeasureStringX = function(_, f, s) return #s * 7 end}
function getTextManager() return tm end
UIFont = setmetatable({}, {__index = function(_, k) return k end})
DRAWN = 0

-- ISPanel: a window as far as KnoxSettings goes
ISPanel = {}
ISPanel.__index = ISPanel
function ISPanel:derive(name)
    local c = {Type = name}
    c.__index = c
    setmetatable(c, {__index = ISPanel})
    return c
end
function ISPanel:new(x, y, w, h)
    local o = {x = x, y = y, w = w, h = h, javaObject = {}, mx = 0, my = 0, stencils = 0}
    setmetatable(o, self)
    self.__index = self
    function o.javaObject:getAbsoluteX() return o:getAbsoluteX() end
    function o.javaObject:getAbsoluteY() return o:getAbsoluteY() end
    function o.javaObject:getXScroll() return o:getXScroll() end
    function o.javaObject:getYScroll() return o:getYScroll() end
    return o
end
function ISPanel:initialise() end
function ISPanel:instantiate() if self.createChildren then self:createChildren() end end
function ISPanel:getWidth() return self.w end
function ISPanel:getHeight() return self.h end
function ISPanel:setWidth(w) self.w = w end
function ISPanel:setHeight(h) self.h = h end
function ISPanel:setX(x) self.x = x end
function ISPanel:setY(y) self.y = y end
function ISPanel:getX() return self.x end
function ISPanel:getY() return self.y end
function ISPanel:getAbsoluteX() return self.x end
function ISPanel:getAbsoluteY() return self.y end
function ISPanel:getXScroll() return 0 end
function ISPanel:getYScroll() return 0 end
function ISPanel:getMouseX() return self.mx end
function ISPanel:getMouseY() return self.my end
function ISPanel:isMouseOver() return false end
function ISPanel:drawRect() DRAWN = DRAWN + 1 end
function ISPanel:drawRectBorder() DRAWN = DRAWN + 1 end
function ISPanel:drawTextureScaled() end
function ISPanel:drawText() DRAWN = DRAWN + 1 end
function ISPanel:setStencilRect() self.stencils = self.stencils + 1 end
function ISPanel:clearStencilRect() self.stencils = self.stencils - 1 end
function ISPanel:repaintStencilRect() end
function ISPanel:addToUIManager() self.inUIManager = true end
function ISPanel:removeFromUIManager() self.inUIManager = false end
function ISPanel:setAlwaysOnTop(v) self.alwaysOnTop = v end
function ISPanel:setVisible(v) self.visible = v end
function ISPanel:getIsVisible() return self.visible ~= false end
function ISPanel:setWantKeyEvents() end
function ISPanel:setWantMouseEvents() end
function ISPanel:addChild(child) child.parent = self end
function ISPanel:removeChild(child) child.parent = nil end
function ISPanel:bringToTop() end
ISUI3DScene = ISPanel:derive("ISUI3DScene")
function ISUI3DScene:derive(name)
    local c = ISPanel:derive(name)
    c.new = ISPanel.new
    c.setView = function(self, mode) self.viewMode = mode end
    c.instantiate = function(self)
        self.commands = {}
        local cmd = self.commands
        self.javaObject = {
            fromLua1 = function(_, key, value)
                cmd[key] = value
                if key == "getObjectScale" or key == "getObjectTranslation" then
                    return {set = function(_, x, y, z) cmd[key] = {x, y, z} end}
                end
            end,
            fromLua2 = function(_, key, x, y) cmd[key] = {x, y} end,
            fromLua3 = function(_, key, x, y, z) cmd[key] = {x, y, z} end,
        }
    end
    return c
end
ISButton = ISPanel
ISUIElement = ISPanel
MainScreen = {}
UIManager = {isModalVisible = function() return false end}
KnoxGrid = {}
