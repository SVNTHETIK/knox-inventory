-- What KnoxCrosshair.lua touches, outside the game (tools/crosshair/test.ps1): the
-- Java part's knoxVpPanel* globals over a made-up thing looked at (VP), the theme's
-- layout kit as far as sizes go, KnoxGrid / KnoxSearch / Knox's grab, a ui that
-- counts what is drawn.
require = function() end

clock = 1000
function getTimestampMs() return clock end
function getText(key) return key == "ContextMenu_Wash" and "Wash" or key end
function getTextOrNull(key)
    if key == "IGUI_ContainerTitle_fridge" or key == "IGUI_ContainerTitle_freezer" then return key end
end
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
    it.isUnwanted = function(self, player) return self.unwantedBy == player end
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
function knoxVpPanelTitle(c) return c and (c.title or ("Title " .. c.type)) or "Ground" end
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
Translator = {getMoveableDisplayName = function(n)
    if n == "White Window Door" then return n end
    if n == "Moveable object" then return "Generic (move)" end
    if n == "Scrapable object" then return "Generic (scrap)" end
    return "Named " .. n
end}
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
SWITCHES = {["vp.panel"] = true, ["vp.world"] = true}
function T.switch(k) return SWITCHES[k] end
function T.animOn() return true end
function T.anim(t) return math.max(0, math.min(1, t)) end
T.TILE_SETTLE_MS = 160
function T.tileSettle(t, cell) return math.floor(cell * 0.22 * (1 - t)^2 + 0.5), 0.35 + 0.65 * t end
function T.offInGame() end
function T.makeFont(style, size) return {key = style .. size} end
LOOKS = {}
function T.look(k) return LOOKS[k] or 100 end
function T.measure(f, s) return string.len(s or "") * 7 end
function T.upper(s) return string.upper(s) end

function T.mixInto(out, a, b, k)
    out.r, out.g, out.b = a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k
    return out
end
function T.mix(a, b, k) return T.mixInto({}, a, b, k) end
DRAWN = {rect = 0, label = 0, stencil = 0, unstencil = 0, glows = 0}
-- Author 2026-12-29. A glance must not draw the contents, and a long
-- inventory must only paint icons in the current two rows.
function DRAWN.begin()
    DRAWN.selectedFrames, DRAWN.selectedX, DRAWN.selectedY = 0, nil, nil
    DRAWN.edges, DRAWN.bars = {}, {}
    DRAWN.actionText, DRAWN.slide, DRAWN.soft = false, nil, nil
    DRAWN.plateColor, DRAWN.plateNumber, DRAWN.plateFrame, DRAWN.esc = nil, nil, nil, nil
    DRAWN.headerX, DRAWN.plateRight = nil, nil
    DRAWN.headerY, DRAWN.headerAlpha, DRAWN.numberAlpha, DRAWN.plateAlpha = nil, nil, nil, nil
    DRAWN.scan, DRAWN.fills, DRAWN.itemText, DRAWN.tileColors = nil, 0, false, {}
    DRAWN.move, DRAWN.use, DRAWN.overlays = nil, nil, 0
    DRAWN.shakes, DRAWN.transferFrames = 0, 0
    DRAWN.icons, DRAWN.weights, DRAWN.empty, DRAWN.header = {}, 0, false, nil
    DRAWN.lastWeight, DRAWN.glows = nil, 0
end
DRAWN.begin()
function T.fit(s, font, room)
    if T.measure(font, s) <= room then return s end
    return string.sub(s, 1, math.max(0, math.floor(room / 7) - 1)) .. "."
end
function T.plate(ui, band, s, o)
    assert(type(s) == "string" and band[3] > 0 and band[4] > 0)
    DRAWN.rect = DRAWN.rect + 1
end
function T.rect(_, x, y, w, h, color)
    if color == T.color.accent and KnoxCrosshair.L.wrapK then
        if not KnoxCrosshair.classic and h == 3 then
            table.insert(DRAWN.edges, {x = x, y = y, w = w})
        elseif KnoxCrosshair.classic and w == 2 and x == KnoxCrosshair.box.x + 1 then
            table.insert(DRAWN.bars, {y = y, h = h})
        end
    end
    if h == 20 and w >= h and (color == T.color.tileEdge or color == T.color.cell or color == T.color.accent) then
        DRAWN.plateColor, DRAWN.plateRight = color, x + w
    end
    DRAWN.rect = DRAWN.rect + 1
end
function T.quad()
    DRAWN.quads = (DRAWN.quads or 0) + 1
end
function T.progress(_, x, y, w, h, frac, alpha)
    DRAWN.move = {x = x, y = y, w = w, h = h, frac = frac, a = alpha}
    DRAWN.overlays = DRAWN.overlays + 1
end
function T.inUse(_, x, y, w, h, frac, thickness, alpha)
    DRAWN.use = {x = x, y = y, w = w, h = h, frac = frac, thickness = thickness, a = alpha}
    DRAWN.overlays = DRAWN.overlays + 1
end
function T.glowRect() DRAWN.rect = DRAWN.rect + 1 DRAWN.glows = DRAWN.glows + 1 end
-- A known offset lets the test distinguish moving the icon from moving the frame.
function T.itemShake(ms, x, y)
    assert(type(ms) == "number" and type(x) == "number" and type(y) == "number")
    DRAWN.shakes = DRAWN.shakes + 1
    return 1, -1
end
function T.itemColor(_, c) return c end
function T.border() DRAWN.rect = DRAWN.rect + 1 end
function T.tileFrame(_, x, y, w, h, color, a, thickness)
    DRAWN.rect = DRAWN.rect + 1
    DRAWN.thickness = thickness
    if color == T.color.accent and thickness == 3 and h == 20 then
        DRAWN.plateFrame, DRAWN.plateAlpha = true, a
    elseif color == T.color.accent and thickness == 3 then
        if a == 0.9 then DRAWN.transferFrames = DRAWN.transferFrames + 1 end
        DRAWN.selectedFrames, DRAWN.selectedX, DRAWN.selectedY = DRAWN.selectedFrames + 1, x, y
    end
end
function T.tileFill(_, _, _, _, _, level, color)
    assert(color)
    DRAWN.fills = DRAWN.fills + 1
    DRAWN.tileColors[DRAWN.fills] = color
    if level then DRAWN.level = level end
end
KnoxGridView = {itemAppearance = function(r, it) r.cat, r.level = T.category.misc, it.level end}
function T.itemIcon(ui, it, x, y, side, a) ISInventoryItem.renderItemIcon(ui, it, x, y, a, side, side) end
function T.label(ui, s, band, c, o)
    if string.find(s, "Esc", 1, true) then DRAWN.esc = true end
    if (s == "Yourself" or s == "Coat" or s == "Wash") and band[3] <= 64 then DRAWN.actionText = true end
    if s == "Knife" or s == "Backpack" then DRAWN.itemText = true end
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
function T.marquee(ui, st, s, x, y, w, c, font, a, outer, soft)
    DRAWN.soft = soft
    ui:setStencilRect()
    DRAWN.label, DRAWN.slide, st.text = DRAWN.label + 1, s, s
    ui:clearStencilRect()
end
function T.fontH() return 16 end
function T.rollNumber(ui, st, s, x, y, w, h, r, g, b, a)
    assert(type(s) == "string")
    if st == KnoxCrosshair.L.counter then DRAWN.plateNumber, DRAWN.numberAlpha = s, a end
    DRAWN.label = DRAWN.label + 1
end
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
function UI:drawTextureScaledAspect(tex, x, y, w, h, a)
    if tex == KnoxCrosshair.tex or tex == KnoxCrosshair.icon then
        DRAWN.header, DRAWN.headerSize, DRAWN.headerX, DRAWN.headerY, DRAWN.headerAlpha = tex, w, x, y, a
    end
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
    table.insert(DRAWN.icons, {it = it, x = x, y = y, size = w, a = a})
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
Events = {OnGameStart = {Add = function() end}, OnPostRender = {Add = function(fn) VP.beforeBar = fn end}}
VP.bar = {isVisible = function(b) return b.visible end, getY = function(b) return b.y end,
          getHeight = function() return 30 end, setY = function(b, y) b.y = y end}
UIManager = {getProgressBar = function() return VP.bar end}
KnoxCompat = {vpHas = function() return true end, windowOpen = function() return false end,
              viewpointLooking = function() return not VP.topDown end,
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
KnoxActions = {inTakeAll = function(it, player) return not it.locked and not it:isUnwanted(player) end}
KnoxGrid = {pending = {}}
function KnoxGrid.weightOf(it) return it.w end
function KnoxGrid.pendingOf(it) local p = PENDING[it] if p then return {}, p end return nil end
function KnoxGrid.build() return {} end
function KnoxGrid.useDelta(a) return a.delta end
KnoxSearch = {queue = {}, done = 0, spent = 0, container = nil}
function KnoxSearch.on() return false end
function KnoxSearch.waiting() return false end
function KnoxSearch.busy() return false end
function KnoxSearch.needs() return false end
function KnoxSearch.unseen() return false end
function KnoxSearch.tick() end
function KnoxSearch.drawCurrent(_, x, y, w, h, frac)
    DRAWN.scan = {x = x, y = y, w = w, h = h, frac = frac}
end
ISTimedActionQueue = {getTimedActionQueue = function() return {queue = VP.queue or {}} end}

GRABBED = {}
Knox = {viewpointGrab = function(player, items)
    for _, it in ipairs(items) do table.insert(GRABBED, it) end
end}
