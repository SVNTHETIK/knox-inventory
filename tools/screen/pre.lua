-- Shared fixture for the inventory screen. Real bars, controls, slots, layout,
-- fonts and timing, with the game's terminal drawing calls recorded in order.
local T = KnoxTheme
function noop() end
local function no() return false end
local function yes() return true end
local checks = 0
function check(label, actual)
    if not actual then error("screen failed: " .. label) end
    checks = checks + 1
end
function countChecks() return checks end
function knoxJavaVersion() return T.JAVA_NEEDED end
T.refreshJavaAvailability()
T.modules.health, T.modules.hotbar = true, true
T.refresh()
UIManager = UIManager or {}
TEST = {minute = 15, hour = 15, day = 8, month = 11, military = true, format = 1, num = 3, lang = "EN", speed = 1}
local G = TEST
local core = getCore()
function core:getOptionClock24Hour() return G.military end
function core:getOptionClockFormat() return G.format end
function core:getOptionLanguageName() return G.lang end
function getGameTime() return G end
function G:getHour() return G.hour end
function G:getMinutes() return G.minute end
function G:getDay() return G.day end
function G:getMonth() return G.month end
function G:getCurrentGameSpeed() return G.speed end
function G:ButtonClicked(code) self.clicked = code end
function G:isVisible() return not G.hideClock end
function G:isDateVisible() return not G.hideDate end
function getTexture(path) return path end
function isClient() return G.mp == true end
function UIManager.getClock() return G end
function UIManager.getSpeedControls() return G end
function getText(key, n)
    local s = string.gsub(key, "^IGUI_Knox_", "")
    return G.lang .. ":" .. s .. (n or "")
end
function isKeyDown(k) return G.key == k end
function getMouseX() return G.mx or 0 end
function getMouseY() return G.my or 0 end
function getPlayerContextMenu() return G.menu end
function knoxSetScreenOpen(v) G.open = v end
function knoxUiPartAlpha(v) G.alpha = v end
function getSpecificPlayer(n) return n == 0 and not G.missing and PLAYER or nil end
function PLAYER:getInventoryWeight() return G.weight or 7.13 end
function PLAYER:getMaxWeight() return G.max or 12 end
function PLAYER:getPrimaryHandItem() return G.primary end
function PLAYER:getSecondaryHandItem() return G.secondary end
function PLAYER:getVehicle() return G.vehicle end
function PLAYER:isDead() return G.dead end
local items = {size = function(self) return #self end, get = function(self,i) return self[i+1] end}
INV = {getItems = function() return items end, contains = function(_,it) return it and it.carried end}
function PLAYER:getInventory() return INV end
function newItem(n)
    return {getID = function() return n end, getAttachmentType = function() return "Knife" end,
            getContainer = function() return INV end, setAttachedSlot = function(self, i) self.index = i end,
            setAttachedSlotType = noop, setAttachedToModel = noop, carried = true, name = "item" .. n}
end
function slot(kind)
    return {slotType = kind, def = {name = kind, attachments = {Knife = kind .. "Knife"}}, texture = kind}
end
HB = ISPanel:new(0,0,320,40)
HB.availableSlot = {slot("Back"), slot("Belt"), slot("Left")}
HB.attachedItems = {}
HB.canBeAttached = function(_, _, it) return it and not it.blocked end
HB.isAllowedToActivateSlot = yes
function HB:isInHotbar(it)
    for _,other in pairs(self.attachedItems) do if other == it then return true end end
    return false
end
HB.setAttachAnim = noop
function HB:activateSlot(i) G.activated = i end
function HB:attachItem(it, at, i) G.attached, G.where, G.index = it, at, i end
function HB:doMenu(i) G.context = i end
function getPlayerHotbar() return not G.noBar and HB or nil end
local function initText(self, text, x, y, w, h)
    local o = ISPanel.new(self, x, y, w, h)
    o.text = text
    o.javaObject.setCentreVertically, o.javaObject.setFont = noop, noop
    return o
end
ISTextEntryBox = ISPanel:derive("ISTextEntryBox")
ISTextEntryBox.new, ISTextEntryBox.setClearButton = initText, noop
ISTextEntryBox.setTextRGBA, ISTextEntryBox.setPlaceholderTextRGBA = noop, noop
function ISTextEntryBox:setFont(f) self.font = f end
function ISTextEntryBox:setPlaceholderText(s) self.placeholder = s end
function ISTextEntryBox:getText() return self.text end
function ISTextEntryBox:setText(s) self.text = s end
function ISTextEntryBox:isFocused() return self.focused == true end
function ISTextEntryBox:focus() self.focused = true end
function ISTextEntryBox:unfocus() self.focused = false end
ISPanel.isVisible = ISPanel.getIsVisible
function ISPanel:isMouseOver() return self.over == true end
ISWorldMap = {IsAllowed = function() return not G.mapOff end, ShowWorldMap = function(i) G.map = i end}
KnoxLootPanel = ISPanel:derive("KnoxLootPanel")
function KnoxLootPanel:focus(c) self.selected = c end
KnoxHealthPanel = ISPanel:derive("KnoxHealthPanel")
KnoxHealthPanel.shown, KnoxHealthPanel.escape = noop, no
function KnoxHealthPanel:hintsStamp() return G.healthStamp or 2345 end
function KnoxHealthPanel:hints() return {{key = "X", label = "Health"}} end
KnoxDragLayer = ISPanel:derive("KnoxDragLayer")
KnoxDrag = {isActive = function() return KnoxDrag.entity ~= nil end, extras = {}, cancel = function() KnoxDrag.entity = nil end,
            startFromBody = function(it) G.started = it end, takeBack = noop, handOff = noop, partFits = no, canEquip = yes}
KnoxGridView = {fresh = {}, FRAME_OUTSET = 3, query = function() return KnoxScreen.instance and KnoxScreen.search end}
KnoxFoundWindow = {count = function() G.counts = (G.counts or 0) + 1 return G.num end, toggle = function(s) G.found = s end}
KnoxGrid = {onCharacter = function(c,p) return p == PLAYER and c == INV end,
            isEquippedNow = function(it) return G.equipped == it end,
            weightOf = function(it) return it.weight end, useNow = {}, updateUse = noop, pendingList = function() return G.pending end, pendingOf = function(it) return G.busy == it end,
            leavingSlot = function(_, id) if id == G.out then return G.outItem, G.progress end end,
            arrivingSlot = function(_, id) return id == G.into end,
            track = function(_, list, src, dest, fn) G.src, G.dest = src, dest fn() end}
G.pending = {slots={}}
KnoxEquip.updateHints, KnoxEquip.isHinted = noop, no
KnoxEquip.candidates = function() return {} end
KnoxEquip.gridSourceOf = function() return {} end
KnoxThread.isOpenFor = function(it) return G.window == it end
KnoxTooltip = {want = noop, reset = noop}
KnoxSelect = {clear = noop}
KnoxInspectWindow = {openFor = function(it) G.inspect = it end, updateAll = noop, closeAll = noop}
KnoxContainerWindow = {updateAll = noop, closeAll = noop}
KnoxLoad = {sync = noop, tipQuiet = no, slotHover = noop}
KnoxActions = {allViews = function() return {} end}
KnoxDevPanel = {}
KnoxTestBench = {devOn = function() return G.dev end}
KnoxSplitDialog = {}
KnoxSettings = {open = function() G.settings = true end}
KnoxSearch = {tick = noop, leave = noop, unseen = function(it) return G.unseen == it end}
KnoxRoadmap = {tex = function(name) if G.coin then return name end end}
T.categoryOf = function() return "wpn" end
T.levelOf = function() return 1 end
T.itemIcon = function(ui, it, x, y, side, a) ui:drawTextureScaled(it.name, x, y, side, side, a, 1, 1, 1) end
local rawNew = ISPanel.new
function ISPanel:new(x, y, w, h)
    local o = rawNew(self, x, y, w, h)
    o.javaObject.DrawTexture = G.gear
    return o
end
local lists, writing, trace, replay = {}, nil, nil, nil
function knoxListBegin(jo, id)
    if trace then
        if writing then error("Nested display list") end
        writing = {}
        lists[id] = writing
    end
end
function knoxListEnd() writing = nil return true end
function knoxListDraw(jo,id)
    if trace then
        local list = lists[id]
        if not list then error("Missing display list") end
        for _,cmd in ipairs(list) do trace[#trace+1] = cmd end
        replay = replay + 1
    end
    return 2
end
function knoxListClear() lists = {} end
local function primitive(kind)
    if not trace then return noop end
    return function(_, ...)
        if not finiteArgs(...) then error("non-finite " .. kind) end
        local args = {kind}
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            if type(v) == "number" then v = string.format("%.14g", v) end
            if type(v) == "table" then v = v.name or "table" end
            args[i+1] = tostring(v)
        end
        local cmd = table.concat(args, "|")
        trace[#trace+1] = cmd
        if writing then writing[#writing+1] = cmd end
    end
end
function G.capture(on)
    trace, replay = on and {} or nil, 0
    ISPanel.drawRect, ISPanel.drawRectBorder = primitive("r"), primitive("b")
    ISPanel.drawTextureScaled, ISPanel.drawTextureScaledAspect = primitive("s"), primitive("a")
    ISPanel.drawText, knoxDrawText = primitive("txt"), primitive("font")
    G.gear = primitive("gear")
end
function G.trace() return trace, replay end
G.capture(false)
function G.start(w, h)
    SCREEN.w, SCREEN.h = w or 1920, h or 1080
    KnoxScreen.toggle(0)
    local s = KnoxScreen.instance
    s.mx, s.my, s.over = 10, 500, true
    if s.loot then
        s.loot.header = {x = 30, w = 195}
        s.loot.selected = {getCapacityWeight = function() return 2 end,
            getType = function() return "locker" end, getEffectiveCapacity = function() return 50 end}
    end
    return s
end
function G.frame(s, dt)
    clock = clock + (dt or 16)
    s:prerender()
    s:render()
    for _,q in ipairs(s.quickSlots) do q:render() end
end
-- The real opening guards, player events and both vanilla hotbar actions run.
KnoxCompat = {vpHas = no, windowOpen = no}
knoxApplyCursor = yes
function knoxGameMode() return "Sandbox" end
KeybindId = {RELOAD_WEAPON = "reload"}
function core:isKey(id, k) return id == "reload" and k == 99 end
PLAYER.isLocalPlayer, PLAYER.isTimedActionInstant, PLAYER.isEquipped = yes, yes, no
PLAYER.setIsFarming = noop
function PLAYER:removeAttachedItem(it) G.removed = it end
function PLAYER:setAttachedItem(at, it) G.hung = it end
HB.chr = PLAYER
function HB:reloadIcons()
    if G.removed then
        for i,held in pairs(self.attachedItems) do
            if held == G.removed then self.attachedItems[i] = nil end
        end
        G.removed = nil
    end
    if G.hung then
        HB.attachedItems[G.hung.index] = G.hung
        G.hung = nil
    end
end
function syncItemFields(p, it) G.synced = it end
ISInventoryPage = {}
ISLogSystem = {logAction = noop}
ISTimedActionQueue = {add = function(a) table.insert(G.queue, a) end, getTimedActionQueue = function() return G end}
function G:onCompleted(a) G.last = a end
