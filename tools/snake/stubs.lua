local function noop() end
require = noop
getTexture = noop
ISUIElement = {
    initialise = noop, instantiate = noop, addToUIManager = noop, removeFromUIManager = noop,
    setAlwaysOnTop = noop, setVisible = noop, drawTextureScaled = noop, drawTextureScaledAspect = noop,
    getMouseX = function() return -1 end, getMouseY = function() return -1 end
}
function ISUIElement:derive()
    self.__index = self
    return setmetatable({}, self)
end
function ISUIElement:new(x, y, w, h) return {width = w, height = h} end
KnoxTheme = {cell = 48, color = {accent = {}, bright = {}}, label = noop, button = noop, rect = noop, iconButton = noop,
    upper = string.upper, uiPartAlpha = function(a) lastAlpha = a end,
    easeInOut = function(t) return math.min(1, math.max(0, t)) end,
    inkBox = function(_, s) return 0, 3, #s * 5, s == "H" and 15 or 17 end,
    closeButton = noop, measure = function(_, text) return #text * 5 end,
    TILE_SETTLE_MS = 160, anim = function(t) return t end, animOn = function() return true end,
    tileFrame = noop, tileFill = noop, category = {food = {}}, categoryOf = function() return "food" end,
    readyTex = function() return true end, fit = function(s) return s end}
function KnoxTheme.rollNumber(ui, state, value)
    if state.text ~= value then state.old, state.text = state.text, value end
end
function KnoxTheme.inRect(x, y, r)
    return x >= r[1] and x < r[1] + r[3] and y >= r[2] and y < r[2] + r[4]
end
KnoxGridView = {drawRectGrid = noop}
KnoxDrag = {isActive = function() return false end}
KnoxTooltip = {reset = noop}
Keyboard = {KEY_RETURN = 1, KEY_SPACE = 2, KEY_UP = 3, KEY_DOWN = 4, KEY_LEFT = 5, KEY_RIGHT = 6,
    KEY_A = 7, KEY_D = 8, KEY_W = 9, KEY_S = 10}
clock = 0
function getTimestampMs() return clock end
function getText(k) return k end
function ZombRand(n) return 0 end
function instanceItem(name) return {getTex = function() return name end} end
local scores
function getFileWriter()
    return {write = function(_, s) scores = s end, close = noop}
end
function getFileReader()
    if not scores then return nil end
    local read = string.gmatch(scores, "[^\n]+")
    return {readLine = function() return read() end, close = noop}
end
host = {getWidth = function() return 1920 end, getHeight = function() return 1080 end,
    searchFocused = function() return false end, player = function(self) return self end,
    isBlockMovement = function(self) return self.blocked end,
    setBlockMovement = function(self, on) self.blocked = on end}
