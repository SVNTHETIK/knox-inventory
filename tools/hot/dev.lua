-- Second run of HotLuaTest (author's audit, 2026-12-30). Activate the
-- inventory modules and the profiler. Keep every file and writer in memory.
local store, core = getModStorage(), getCore()
function store:reader(name)
    if name == "knox_dev.txt" then return {close = function() end} end
    if name ~= "knox_settings.txt" then return nil end
    local line = "dev.perf=1"
    return {readLine = function() local old = line line = nil return old end, close = function() end}
end
function store:appender() return {write = function() end, close = function() end} end
function core:getVersionNumber() return "42.23.2" end
function core:getGameMode() return "Survival" end

-- Drive the actual reload callback with an in-memory queue.
local reloader, pending, result
local event = Events.OnFETick
local add = event.Add
event.Add = function(fn)
    local file = getFilenameOfClosure(fn)
    if file and string.find(file, "/Knox/Knox_Hot.lua", 1, true) then reloader = fn end
    return add(fn)
end
function knoxHotStart() return "lua" end
function knoxHotBaseline() return 7 end
function knoxHotPoll() return pending end
function knoxHotRun() return result end

local us = 0
function knoxPerfNow() us = us + 1 return us end
function knoxJavaVersion() return 1000 end
function knoxApplyCursor() return true end
function knoxFontCovers() return false end
function isMouseButtonDown() return false end
ISMoveablesIconToolTip.knoxGuarded = false
local visible = false
function knoxSetScreenOpen(on) visible = on end

local tm = {}
function tm:MeasureStringX(font, text) return #text * 7 end
function tm:getFontHeight() return 15 end
function getTextManager() return tm end
JoypadState = {players = {}}
function getPlayerContextMenu() return nil end
function getPlayerHotbar() return nil end
local items = {size = function() return 0 end}
local bag = {getItems = function() return items end}
local player = {isDead = function() return false end, getInventory = function() return bag end}
local playing = false
function getSpecificPlayer(n) if playing and n == 0 then return player end end

-- stubs.lua answers unknown UI methods with a function. The game's
-- missing data fields on a real open panel have to stay nil.
local meta = getmetatable(ISBaseObject)
local fallback = meta.__index
local data = {__metatable = true, list = true, view = true, search = true, tabsFor = true, foundFor = true, foundCountMs = true,
    closed = true, snake = true, news = true, hidHotbar = true, dashHidden = true,
    knoxDashHidden = true, backSlot = true, moving = true, request = true}
meta.__index = function(t, key) if not data[key] then return fallback(t, key) end end
function ISUIElement:getHeight() return self.height end
function ISUIElement:getWidth() return self.width end
function ISUIElement:instantiate()
    if self.Type == "KnoxScreen" then self:createChildren() end
end
function ISUIElement:addToUIManager() self.attached = true end
function ISUIElement:removeFromUIManager() self.attached = false end
function ISUIElement:addChild(child) child.parent = self end
function ISUIElement:setFont(font) self.font = font end
function ISUIElement:isFocused() return false end
-- B42 sets Core.currentTextEntryBox on construction, even without focus.
local currentEntry
function ISTextEntryBox:unfocus()
    if currentEntry == self then currentEntry = nil end
end
function ISTextEntryBox:new(_, x, y, w, h)
    local o = ISUIElement.new(self, x, y, w, h)
    currentEntry = o
    o.javaObject = {setCentreVertically = function() end}
    return o
end

local lists, screen, handlers, wrapped
local function timed(t, key)
    local f = rawget(t, key)
    return type(f) == "function" and string.find(getFilenameOfClosure(f) or "", "/Knox/KnoxPerf.lua", 1, true)
end

-- Check the actual classes of every active module, not just stand-ins for
-- Viewpoint. A renamed entry in a list must not quietly disappear, either.
local function coverage()
    local seen = {}
    for _, group in ipairs({KnoxPerf.METHODS, KnoxPerf.MIXED, KnoxPerf.DETAIL}) do
        for _, m in ipairs(group) do
            local key = m[1] .. "." .. m[2]
            assert(not seen[key], "duplicate timer on " .. key)
            assert(_G[m[1]] and timed(_G[m[1]], m[2]), "missing timer on " .. key)
            seen[key] = true
        end
    end
    local skip = {ISButton = true, ISScrollBar = true, ISToolTip = true,
        KnoxDevPanel = true, KnoxStudio = true, KnoxHotNote = true, KnoxTestBench = true}
    for name, obj in pairs(_G) do
        if type(obj) == "table" and type(name) == "string" and not skip[name] then
            for key, f in pairs(obj) do
                if (key == "render" or key == "prerender" or key == "update") and type(f) == "function" then
                    local path = getFilenameOfClosure(f) or ""
                    if string.find(path, "/Knox/Knox", 1, true) then
                        assert(seen[name .. "." .. key], "unlisted UI callback " .. name .. "." .. key)
                    end
                end
            end
        end
    end
end

local layer, vpParts
local function viewFrame()
    assert(getmetatable(layer) == KnoxCrosshairLayer and timed(KnoxCrosshairLayer, "render"), "Viewpoint layer lost")
    assert(timed(KnoxCrosshair, "step") and timed(KnoxCrosshair, "build") and timed(KnoxCrosshair, "paint")
        and timed(KnoxCrosshairLook, "draw") and timed(KnoxCrosshairLook, "layout"), "Viewpoint detail lost")
    -- With Viewpoint absent, the real layer still runs its idle path.
    for name, r in pairs(KnoxPerf.recs) do
        if string.find(name, "KnoxCrosshairLayer.render (", 1, true) == 1 then
            local before = r.calls
            layer:render()
            assert(not KnoxCrosshair.failed and r.calls == before + 1, "Viewpoint frame failed or counted twice")
            return
        end
    end
    error("no Viewpoint frame record")
end

local function openScreen()
    assert(Knox.open(0, nil, true), tostring(Knox.failed))
    screen = KnoxScreen.instance
    assert(visible and screen and screen.attached and screen.dragLayer.attached, "no live inventory")
    assert(screen.equipment.screen == screen and screen.inventory.parent == screen and screen.loot.parent == screen,
        "screen children")
    assert(screen.searchBox.parent == screen and type(KnoxQuickSlot.lists) == "table", "search and slots")
    assert(not lists or screen.lists == lists, "ready lists replaced")
    lists = screen.lists
    assert(lists.search and lists.found and lists.search.id ~= lists.found.id, "ready list ids")
    lists.search.ui, lists.search.k1 = screen, screen.searchBox
    KnoxTheme.liveLists[lists.search] = true
    KnoxScreen.search = "key"
    local _, _, n = screen:foundRect()
    assert(n == "0", "empty search")
end

local function closeScreen()
    screen:close()
    assert(screen.closed and not visible and not screen.attached and not screen.dragLayer.attached, "screen not closed")
    assert(not KnoxScreen.instance and not KnoxScreen.search, "old search active")
    assert(currentEntry ~= screen.searchBox, "native text field retained closed screen")
    assert(not lists.search.ui and not lists.search.k1, "list holds old screen")
end

function devStart()
    playing = true
    assert(KnoxTheme.active and KnoxPerf.on and KnoxPerf.setDetail(true), "DEV modules not active")
    handlers, wrapped = KnoxPerf.knoxHandlers, KnoxPerf.wrapped
    assert(handlers > 0 and wrapped > 0, "counter not running")
    coverage()
    openScreen()
    vpParts = KnoxCompat.viewpoint()
    layer = KnoxCrosshairLayer:new()
    viewFrame()
end

function devAfter(name)
    if name == "KnoxCompat.lua" then
        assert(KnoxCompat.viewpoint() == vpParts, "reload reset Java panel ownership")
    end
    assert(KnoxPerf.detail and KnoxPerf.knoxHandlers == handlers and KnoxPerf.wrapped == wrapped,
        "timed calls or registrations changed")
    assert(screen == KnoxScreen.instance and getmetatable(screen) == KnoxScreen, "screen lost")
    viewFrame()
    if name == "KnoxScreen.lua" then KnoxScreen.knoxHotReload() end
    closeScreen()
    openScreen()
end

-- Real owners and teardown. UI3DModel's constructor registers the listener
-- even when dressing later fails, and a photo camera is not a scene child.
local function avatarWindows()
    local oldModel, release = ISUI3DModel, knoxAvatarRelease
    local oldDress, oldTake = knoxMenuDressUI, knoxBarPhotoTake
    local function noop() end
    local listeners, alive = {}, 0
    local methods = {__index = function() return noop end}
    ISUI3DModel = {}
    function ISUI3DModel:new()
        return setmetatable({instantiate = function(self)
            self.javaObject = setmetatable({}, methods)
            listeners[self.javaObject], alive = true, alive + 1
        end}, methods)
    end
    function knoxAvatarRelease(j)
        assert(listeners[j], "unregistered or duplicate release")
        listeners[j], alive = nil, alive - 1
    end
    function knoxMenuDressUI(_, rel) return rel == "ok" end
    function knoxBarPhotoTake() return true end
    local scene = {addChild = noop, removeChild = noop, removeFromUIManager = noop, frameLoaded = true}
    local portrait = KnoxMenuScene.makePortrait
    assert(not portrait(scene, {snap = true, rel = "invalid"}) and alive == 0, "failed dress retained model")
    local shown = portrait(scene, {snap = true, rel = "ok"})
    local camera = portrait(scene, {snap = true, rel = "ok"})
    scene.clock, scene.photoQueue = 2, {{slot = 0, since = 0, readyAt = 0, camera = camera}}
    KnoxMenuBar.updatePhotos(scene)
    assert(alive == 1 and listeners[shown.javaObject] and not scene.photoQueue[1], "completed photo camera")
    data.readyList = true
    openScreen()
    local readWorn = player.getWornItems
    player.getWornItems = function() return items end
    screen.equipment:createChildren()
    player.getWornItems = readWorn
    KnoxHealthModel.create({screen = screen, addChild = noop})
    assert(alive == 3, "inventory, health and menu listeners")
    closeScreen()
    assert(alive == 1 and listeners[shown.javaObject], "inventory released only its own models")
    KnoxMenuScene.retire(scene)
    KnoxMenuScene.retire(scene)
    assert(alive == 0, "retired scene kept its listener")
    local toggle, inv, loot = KnoxScreen.toggle, getPlayerInventory, getPlayerLoot
    getPlayerInventory, getPlayerLoot = noop, noop
    local dropped = false
    KnoxScreen.toggle = function()
        local w = {searchBox = {javaObject = {}, unfocus = function() dropped = true end}, removeFromUIManager = noop}
        KnoxScreen.building = w
        KnoxHealthModel.create({screen = w, addChild = noop})
        error("interrupted construction")
    end
    assert(not Knox.open(0, nil, true) and Knox.failed and not rawget(KnoxScreen, "building"), "interrupted screen build")
    assert(dropped and alive == 0, "partially built window retained input or model")
    KnoxScreen.toggle, getPlayerInventory, getPlayerLoot, Knox.failed = toggle, inv, loot, nil
    knoxAvatarRelease = nil
    local legacy = portrait(scene, {snap = true, rel = "ok"})
    assert(legacy and not scene.knoxAvatars, "older Java without listener API")
    ISUI3DModel, knoxAvatarRelease = oldModel, release
    knoxMenuDressUI, knoxBarPhotoTake = oldDress, oldTake
end

local function listReload()
    assert(reloader and KnoxHot.on, "no DEV callback")
    local L = KnoxTheme.newList()
    local time, now = getTimestampMs, getTimestampMs()
    getTimestampMs = function() now = now + 300 return now end
    local oldUI = ISUIElement
    ISUIElement = nil  -- no notification window on the headless stub
    local function fill()
        L.ui, L.k1, L.k8, L.writing = layer, layer, screen, true
        KnoxTheme.liveLists[L] = true
    end
    fill()
    pending = "cmd"
    reloader()
    assert(L.ui and L.k1 and L.k8 and L.writing, "command cleared lists")
    pending, result = "lua\tKnox.lua", "error\tfixture"
    reloader()
    assert(not L.ui and not L.k1 and not L.k8 and not L.writing and not KnoxTheme.liveLists[L],
        "failed reload retained list")
    fill()
    pending, result = "lua\tKnox.lua", "ok\tfixture"
    reloader()
    assert(not L.ui and not L.k1 and not L.k8 and not L.writing and not KnoxTheme.liveLists[L],
        "successful reload retained list")
    assert(KnoxTheme.newList().id > L.id, "reused list number")
    getTimestampMs, ISUIElement, pending = time, oldUI, nil
end

local function textWindows()
    local function noop() end
    local function field() return ISTextEntryBox:new("", 0, 0, 30, 20) end
    local w = {setVisible = noop, removeFromUIManager = noop, host = {removeChild = noop}}
    w.search = field()
    KnoxDevPanel.close(w)
    assert(not currentEntry, "closed DEV search")
    w.nameBox, w.searchBox = field(), field()
    currentEntry = w.searchBox
    KnoxEditor.close(w)
    assert(not currentEntry, "closed editor search")
    currentEntry = w.nameBox
    KnoxEditor.close(w)
    assert(not currentEntry, "closed editor rename")
    local saved = KnoxTestBench.save
    KnoxTestBench.save = noop
    w.note = field()
    KnoxTestBench.close(w)
    KnoxTestBench.save = saved
    assert(not currentEntry, "closed bench note")
    local chat = field()
    KnoxEditor.close(w)
    KnoxDevPanel.close(w)
    assert(currentEntry == chat, "stole other window's input")
    chat:unfocus()
end

function devFinish()
    closeScreen()
    textWindows()
    listReload()
    coverage()
    KnoxPerf.setDetail(false)
    assert(not KnoxPerf.detail and not timed(KnoxCrosshair, "step") and not timed(KnoxCrosshairLook, "draw"),
        "counter still in Detail")
    avatarWindows()
end
