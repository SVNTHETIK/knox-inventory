-- What KnoxCrosshair.lua touches, outside the game (tools/crosshair/test.ps1): the
-- Java part's knoxVpPanel* globals over a made-up thing looked at (VP), the theme's
-- layout kit as far as sizes go, KnoxGrid / KnoxSearch / Knox's grab, a ui that
-- counts what is drawn.
require = function() end

clock = 1000
function getTimestampMs() return clock end
function getText(key) return key end
function instanceof(obj, class) return type(obj) == "table" and obj.classes ~= nil and obj.classes[class] == true end
function getTexture(path) return {path = path} end
local core = {getScreenWidth = function() return 1920 end, getScreenHeight = function() return 1080 end}
function getCore() return core end

PLAYER = {isDead = function() return false end, getPlayerNum = function() return 0 end}
function getSpecificPlayer() return PLAYER end

-- a Java list
function jlist(t)
    t = t or {}
    return {t = t, size = function(self) return #self.t end, get = function(self, i) return self.t[i + 1] end,
            add = function(self, v) table.insert(self.t, v) end}
end
ArrayList = {new = function() return jlist({}) end}

-- things: an item, a bag (with things of its own)
local nextId = 1
function item(name, w)
    nextId = nextId + 1
    local it = {name = name, w = w or 0.5, id = nextId, classes = {}}
    it.getName = function(self) return self.name end
    it.isHidden = function() return false end
    it.getID = function(self) return self.id end
    return it
end
function container(items, type)
    local c = {items = jlist(items or {}), type = type or "crate"}
    c.getItems = function(self) return self.items end
    c.getType = function(self) return self.type end
    return c
end
function bag(name, items)
    local b = item(name, 1)
    b.classes.InventoryContainer = true
    b.inv = container(items, "bag")
    b.getInventory = function(self) return self.inv end
    return b
end

-- what Viewpoint looks at, as the Java part gives it
VP = {owned = false, shown = false, kind = 3, locked = false, loot = true, containers = jlist({}),
      actions = {}, wheel = 0, pressed = 0, held = false, left = false, obj = nil, sq = nil}
function knoxVpPanelOwn(on) VP.owned = on return on end
function knoxVpPanelWants(on) VP.wants = on end
function knoxVpPanelPlaces(on) VP.places = on end
function knoxVpPanelPlaceKey() return VP.placeKey == true end
function knoxVpPanelPlaceable(it) return it.noPlace ~= true end
-- (Viewpoint 0.1.7-rc3's use key: what it does, the game's text key; it.useWord, nil for nothing)
function knoxVpPanelUses(on) VP.uses = on end
function knoxVpPanelUseKey() return VP.useKey == true end
function knoxVpPanelUseWords(player, it) return it.useWord end
function knoxVpPanelShown() return VP.shown end
function knoxVpPanelKind() return VP.kind end
function knoxVpPanelLocked() return VP.locked end
function knoxVpPanelLoot() return VP.loot end
function knoxVpPanelSquare() return VP.sq end
function knoxVpPanelObject() return VP.obj end
function knoxVpPanelContainers() return VP.containers end
function knoxVpPanelTitle(c) return c and ("Title " .. c.type) or "Ground" end
function knoxVpPanelActions() return #VP.actions end
function knoxVpPanelActionLabel(i) return VP.actions[i + 1].label end
function knoxVpPanelActionOn(i) return VP.actions[i + 1].on end
function knoxVpPanelActionProgress(i) local a = VP.actions[i + 1] return a and a.p or 0 end   -- (as the Java part's: 0 past the end)
function knoxVpPanelActionsTitle() return VP.title or "Door" end
-- (the game's tables the panel knows functions of: a car's doors, "Disassemble"; a thing's name)
ISVehicleMenu = {onOpenDoor = function() end, onCloseDoor = function() end}
ISDisassembleMenu = {disassemble = function() end}
ISRadioAndTvMenu = {openRadioPanel = function() end, openTvPanel = function() end}
ISMoveableSpriteProps = {fromObject = function(obj) return obj and obj.moveName and {name = obj.moveName} or nil end}
Translator = {getMoveableDisplayName = function(n) return "Named " .. n end}
function knoxVpPanelActionsVersion() return VP.version or 0 end
VP.ran = {}
function knoxVpPanelRun(i) table.insert(VP.ran, i) end
function knoxVpPanelWheel() local w = VP.wheel VP.wheel = 0 return w end
function knoxVpPanelPressed() local p = VP.pressed VP.pressed = 0 return p end
function knoxVpPanelHeld() return VP.held end
function knoxVpPanelLeft() return VP.left end

-- the theme: sizes and the kit's calls (text 7 px a letter)
KnoxTheme = {cell = 48, javaFonts = true, active = true, fontHeader = {key = "h"}, fontText = {key = "t"}, fontTile = {key = "s"}}
local T = KnoxTheme
local function rgb(v) return {r = v, g = v, b = v} end
T.color = {badText = rgb(0.7), accent = rgb(0.8), dim = rgb(0.5), text = rgb(0.8), bright = rgb(0.9), border = rgb(0.2), header = rgb(0.1),
           window = rgb(0.07), cell = rgb(0.05), ink = rgb(0.04), tileFrame = rgb(0.35), tileEdge = rgb(0.24)}
T.category = {misc = rgb(0.3), food = rgb(0.3)}
function T.categoryOf() return "misc" end
function T.on() return true end
SWITCHES = {["vp.panel"] = true}
function T.switch(k) return SWITCHES[k] end
function T.animOn() return true end
function T.anim(t) return math.max(0, math.min(1, t)) end
function T.makeFont(style, size) return {key = style .. size} end
LOOKS = {}
function T.look(k) return LOOKS[k] or 100 end
function T.measure(f, s) return string.len(s or "") * 7 end
function T.upper(s) return string.upper(s) end

function T.mix(a, b, k) return {r = a.r + (b.r - a.r) * k, g = a.g + (b.g - a.g) * k, b = a.b + (b.b - a.b) * k} end
DRAWN = {rect = 0, label = 0, stencil = 0, unstencil = 0, glows = 0}
-- Author 2026-12-29. A glance must not draw the contents, and a long
-- inventory must only paint icons in the current two rows.
function DRAWN.begin()
    DRAWN.icons, DRAWN.weights, DRAWN.empty, DRAWN.header = {}, 0, false, nil
    DRAWN.lastWeight, DRAWN.glows = nil, 0
end
DRAWN.begin()
function T.fit(s, font, room)
    if T.measure(font, s) <= room then return s end
    if string.find(s, "Dog treats", 1, true) then DRAWN.fitted = true end
    return string.sub(s, 1, math.max(0, math.floor(room / 7) - 1)) .. "."
end
function T.plate(ui, band, s, o)
    assert(type(s) == "string" and band[3] > 0 and band[4] > 0)
    DRAWN.rect = DRAWN.rect + 1
end
function T.rect() DRAWN.rect = DRAWN.rect + 1 end
function T.quad() DRAWN.quads = (DRAWN.quads or 0) + 1 end
function T.glowRect() DRAWN.rect = DRAWN.rect + 1 DRAWN.glows = DRAWN.glows + 1 end
function T.itemColor(_, c) return c end
function T.border() DRAWN.rect = DRAWN.rect + 1 end
function T.tileFrame() DRAWN.rect = DRAWN.rect + 1 end
function T.label(ui, s, band, c, o)
    assert(type(s) == "string", "a label of " .. type(s))
    if string.find(s, "IGUI_Knox_Kg", 1, true) and s ~= DRAWN.lastWeight then
        DRAWN.weights, DRAWN.lastWeight = DRAWN.weights + 1, s
    end
    if s == "IGUI_Knox_VPEmpty" then DRAWN.empty = true end
    DRAWN.label = DRAWN.label + 1
    return T.measure(nil, s)
end
function T.inkOrigin(s, x, y) return x, y end
function T.inkBox(f, s) return 0, 2, T.measure(f, s), 12 end
-- (as the real one: clipped to its line, the clip taken off)
function T.marquee(ui) ui:setStencilRect() DRAWN.label = DRAWN.label + 1 ui:clearStencilRect() end
function T.fontH() return 16 end
function T.rollNumber(ui, st, s) assert(type(s) == "string") DRAWN.label = DRAWN.label + 1 end
-- (as the real one: one letter's plate as wide as M's, the author 2026-11-08)
function T.keyW(key, font)
    if key ~= nil and string.len(key) == 1 then return T.measure(font, "M") + 10 end
    return T.measure(font, key or "") + 10
end
function T.keyHint(ui, x, y, key, label)
    assert(type(key) == "string" and type(label) == "string", "a hint without its key or label")
    DRAWN.label = DRAWN.label + 2
    return x + T.keyW(key) + 6 + T.measure(nil, label)
end

UI = {}
function UI:drawRect() DRAWN.rect = DRAWN.rect + 1 end
function UI:drawTextureScaledAspect(tex, x, y, w, h)
    if tex == KnoxCrosshair.tex or tex == KnoxCrosshair.icon then DRAWN.header, DRAWN.headerSize = tex, w end
    DRAWN.rect = DRAWN.rect + 1
end
function UI:drawTextureScaled() DRAWN.rect = DRAWN.rect + 1 end
-- (the game's clips nest: a level each, a clear takes one off; a box taken off inside
-- another is painted back - repaintStencilRect - and never with no clip on)
STENCIL = {level = 0, left = 0, bad = 0}
function UI:setStencilRect() DRAWN.stencil = DRAWN.stencil + 1 STENCIL.level = STENCIL.level + 1 end
function UI:clearStencilRect() DRAWN.unstencil = DRAWN.unstencil + 1 if STENCIL.level > 0 then STENCIL.level = STENCIL.level - 1 end end
function UI:repaintStencilRect() if STENCIL.level <= 0 then STENCIL.bad = STENCIL.bad + 1 end end

ISInventoryItem = {renderItemIcon = function(ui, it, x, y, a, w, h)
    DRAWN.rect = DRAWN.rect + 1
    table.insert(DRAWN.icons, {it = it, x = x, y = y, size = w})
end}
ContainerButtonIcons = {floor = {path = "floor"}}
-- (an element as the game's: sizes, children, the mouse; it draws as UI does - the news' demo)
ISUIElement = setmetatable({}, {__index = UI})
ISUIElement.__index = ISUIElement
function ISUIElement:derive(name) local o = setmetatable({Type = name}, self) self.__index = self return o end
function ISUIElement:new(x, y, w, h) local o = setmetatable({x = x, y = y, width = w, height = h, visible = true}, self) self.__index = self return o end
function ISUIElement:initialise() end
function ISUIElement:instantiate() end
function ISUIElement:setX(v) self.x = v end
function ISUIElement:setY(v) self.y = v end
function ISUIElement:getX() return self.x end
function ISUIElement:getY() return self.y end
function ISUIElement:setWidth(v) self.width = v end
function ISUIElement:setHeight(v) self.height = v end
function ISUIElement:setVisible(v) self.visible = v end
function ISUIElement:addChild(c) end
MOUSE = {x = -1, y = -1, down = false}
function ISUIElement:getMouseX() return MOUSE.x end
function ISUIElement:getMouseY() return MOUSE.y end
function isMouseButtonDown(b) return b == 0 and MOUSE.down end
SOUNDS = 0
function getSoundManager() return {playUISound = function() SOUNDS = SOUNDS + 1 end} end
Events = {OnGameStart = {Add = function() end}}
KnoxCompat = {vpHas = function() return true end, windowOpen = function() return false end,
              topDown = function() return VP.topDown == true end}
-- (by a sub menu's name as the real one: "Wash: Socks" is "use"; "Yourself" has an icon of its own)
local LOOK = {Wash = "use", Drink = "use", Fill = "use", Disassemble = "build"}
KnoxContextMenu = {worldLook = function(label)
    if string.find(label, "Smash") then return {path = "smash"}, "danger" end
    local head = string.match(label, "^(.-): ") or label
    if LOOK[head] then return {path = head}, LOOK[head] end
    if label == "Yourself" then return {path = "self"}, nil end
    if label == "T-Shirt" or label == "Socks" or label == "Window" then return nil, nil end
    return {path = "icon"}, "door"
end}

-- the grids: the weight; things on their way (PENDING[item] = 0..1)
PENDING = {}
KnoxGrid = {pending = {}}
function KnoxGrid.weightOf(it) return it.w end
function KnoxGrid.pendingOf(it) local p = PENDING[it] if p then return {}, p end return nil end
function KnoxGrid.build() return {} end
KnoxSearch = {queue = {}, done = 0, spent = 0, container = nil}
function KnoxSearch.on() return false end
function KnoxSearch.busy() return false end
function KnoxSearch.needs() return false end
function KnoxSearch.unseen() return false end
function KnoxSearch.tick() end
function KnoxSearch.drawCurrent() end
ISTimedActionQueue = {getTimedActionQueue = function() return {queue = {}} end}

GRABBED = {}
Knox = {viewpointGrab = function(player, items)
    for _, it in ipairs(items) do table.insert(GRABBED, it) end
end}
