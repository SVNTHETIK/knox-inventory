-- Author's audit, 2026-12-30. The real search window, sort, drag and
-- source validation on B42 Kahlua. Containers stand in for the world.
local noop = zeroDraw or function() end
require = noop
Events = setmetatable({}, {__index = function() return {Add = noop, Remove = noop} end})
ISPanel = {drawRect = noop, drawRectBorder = noop, setStencilRect = noop, clearStencilRect = noop,
           initialise = noop, instantiate = noop, setVisible = noop}
ISUIElement = ISPanel
ISWearClothing, ISClothingExtraAction = {new = noop}, {new = noop}
function ISPanel:derive() return setmetatable({}, {__index = self}) end
function ISPanel:new(x, y, w, h) return {x = x, y = y, width = w, height = h} end
function ISPanel:getY() return self.y end
function ISPanel:setX(x) self.x = x end
function ISPanel:setY(y) self.y = y end
function ISPanel:getWidth() return self.width end
function ISPanel:getHeight() return self.height end
function ISPanel:setWidth(w) self.width = w end
function ISPanel:setHeight(h) self.height = h end
function ISPanel:getMouseX() return MX end
function ISPanel:getMouseY() return MY end
function ISPanel:isMouseOver() return OVER end
MX, MY, OVER, NOW = 0, 0, false, 1798600004200
getMouseX, getMouseY = ISPanel.getMouseX, ISPanel.getMouseY
function getTimestampMs() return NOW end
function isMouseButtonDown() return true end
function isKeyDown() return false end
function getSoundManager() return {playUISound = noop} end
function getText(key, value) return value or key end
Keyboard = {}
local function same(a) return a end
local function one() return 1 end
local c = {r = 1, g = 1, b = 1}
KnoxTheme = {
    cell = 48, pad = 6, color = setmetatable({}, {__index = function() return c end}),
    category = {}, categoryOf = noop, upper = same, fit = same, anim = same, animOn = one,
    offInGame = noop, unfold = noop, tileFill = noop, tileFrame = noop, tileCount = noop,
    rect = noop, border = noop, button = noop, inkCentre = noop, closeButton = noop,
    inkLeft = noop, textCentre = noop, countLift = one, gridAlpha = one, gridLineAlpha = one,
    countPlate = function(_, state, text, x) state.text = text return x - 16 end,
    fontH = function() return 16 end, barMargin = function() return 6 end,
    measure = function() return 60 end,
    inRect = function(x, y, r) return x >= r[1] and y >= r[2] and x < r[1]+r[3] and y < r[2]+r[4] end,
    fold = function(w, close) w.foldMs = NOW close(w) end,
}
KnoxTooltip = {want = noop}
KnoxWindowDrag = {stop = noop, update = noop, begin = noop}
KnoxControls = {mods = function() return "" end, actionFor = function() return ACTION end}
KnoxSelect = {items = {}, isSelected = function(e) return KnoxSelect.items[e.item] end,
              toggle = function(e) KnoxSelect.items[e.item] = true end,
              clear = function() KnoxSelect.items = {} end}
ISInventoryItem = {renderItemIcon = noop}
ISInventoryPaneContextMenu = {createMenu = function(_, _, list) RIGHT = list end}
KnoxLootPanel = {isSeen = function(cont) return not cont.unseen end}
KnoxSearch = {unseen = function(item) return item.unseen end}
KnoxGrid = {
    pending = {}, isEquippedNow = function(it) return it.equipped end,
    build = function(cont, _, dry) if not dry then cont.wrote = true end return {placed = cont.tiles} end,
    dims = function(e, r) if r == 1 then return e.h, e.w end return e.w, e.h end,
}
KnoxGridView = {query = function() return QUERY end,
    hit = function(item, q) return string.find(item.name, q, 1, true) ~= nil end,
    entityHit = function(e, q)
        for _, it in ipairs(e.items) do if KnoxGridView.hit(it, q) then return true end end
        return false
    end}
function instanceof(it, kind) return it.kind == kind end
local function size(t) return #t end
local function get(t, i) return t[i + 1] end
local function items(t) return t.items end
local function holder(t) return t.holder end
local function container(it) return it.container end
local function name(it) return it.name end
local function inventory(it) return it.inventory end
local function kind(t) return t.kind end
local function hidden(t) return t.hidden end
local function data(t) return t.data end
function newContainer(kindName)
    return {tiles = {}, items = {size = size, get = get}, getItems = items,
        kind = kindName or "crate", getType = kind, getContainingItem = holder,
        isInCharacterInventory = function(t) return t == MINE end}
end
function addTile(t, title, w, h)
    local it = {name = title, getFullType = name, getDisplayName = name, getName = name,
        getInventory = inventory, getContainer = container, container = t,
        isHidden = hidden, getModData = data, data = {}, getDisplayCategory = kind, getCategory = kind}
    local e = {item = it, items = {it}, w = w or 1, h = h or 1, r = 0}
    t.tiles[#t.tiles + 1], t.items[#t.items + 1] = e, it
    return e
end
function getSpecificPlayer() return PLAYER end
function fixture()
    MINE, LOOT, QUERY = newContainer("inventory"), newContainer(), "key"
    PLAYER = {getInventory = function() return MINE end}
    local s = {playerNum = 0, player = getSpecificPlayer, loot = {containers = {{container = LOOT, name = "crate"}}},
        inventory = {sections = {{view = {container = MINE}, title = "pockets"}}}, topH = 32,
        foundRect = function() return {100, 1, 72, 32} end, getWidth = function() return 1280 end,
        getHeight = function() return 560 end, getAbsoluteX = one, getAbsoluteY = one,
        addChild = noop, removeChild = noop}
    KnoxScreen = {instance = s}
    return s
end
