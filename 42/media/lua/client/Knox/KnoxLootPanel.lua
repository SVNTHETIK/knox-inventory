-- "Surroundings" column: the containers around the character (the floor,
-- furniture, corpses, vehicle parts, bags lying around) on the left, the grid
-- of the chosen one on the right.
--
-- The list comes from the game's own loot window (kept hidden): its
-- refreshBackpacks() knows walls, doors, vehicles and safehouse rules. We call
-- it ourselves since a hidden window doesn't update.

require "ISUI/ISPanel"
require "Knox/KnoxTheme"
require "Knox/KnoxGridView"
require "Knox/KnoxActions"
require "Knox/KnoxSearch"
require "ISUI/LootWindow/ISLootWindowContainerControls"

local T = KnoxTheme
local REFRESH_MS = 1000

-- Scrolling area holding the grid ------------------------------------------------

KnoxLootGridArea = ISPanel:derive("KnoxLootGridArea")

function KnoxLootGridArea:new(x, y, w, h)
    local o = ISPanel:new(x, y, w, h)
    setmetatable(o, self)
    self.__index = self
    o.background = false
    o.contentH = 0
    return o
end

function KnoxLootGridArea:setView(view)
    if self.view then self:removeChild(self.view) end
    self.view = view
    self:setYScroll(0)
    if view then
        view:setX(0)
        view:setY(0)
        self:addChild(view)
    end
end

function KnoxLootGridArea:markAllDirty()
    for _, v in ipairs(KnoxActions.allViews()) do v:markDirty() end
end

function KnoxLootGridArea:clampScroll()
    local minY = math.min(0, self:getHeight() - self.contentH)
    local ys = self:getYScroll()
    if ys < minY then self:setYScroll(minY) elseif ys > 0 then self:setYScroll(0) end
end

function KnoxLootGridArea:onMouseWheel(del)
    self:setYScroll(self:getYScroll() - del * T.cell)
    self:clampScroll()
    return true
end

function KnoxLootGridArea:onMouseDown(x, y)
    local screen = self.parent and self.parent.parent
    if screen and screen.startSelectionBand then
        screen:startSelectionBand()
        return true
    end
    return ISPanel.onMouseDown(self, x, y)
end

function KnoxLootGridArea:prerender()
    local outset = KnoxGridView.FRAME_OUTSET
    self.contentH = self.view and self.view:getHeight() + outset or 0
    self:setScrollChildren(true)
    self:setScrollHeight(self.contentH)
    self:clampScroll()
    -- (scrolled to the top: a few pixels of room above the grid, so a tile of
    -- its first row lifted under the mouse keeps its top frame - KnoxGridView
    -- lift; scrolled down, the rows above must stay hidden)
    local up = self:getYScroll() >= 0 and math.max(4, math.floor(T.cell / 10)) or 0
    -- Include the two pixels of the grid frame outside the cells.
    self:setStencilRect(-outset, -up, self:getWidth() + outset, self:getHeight() + up)
end

function KnoxLootGridArea:render()
    -- a grid taller than the column (a car's boot, a big shelf): its rows fade at
    -- the edges as the inventory column's do (the author, 2026-10-22)
    local now = getTimestampMs()
    local dt = math.min(100, now - (self.fadeMs or now))
    self.fadeMs = now
    T.edgeFades(self, self.contentH, 0, self:getWidth(), dt)
    self:clearStencilRect()
    local h = self:getHeight()
    if self.contentH > h then
        local barH = math.max(T.cell, math.floor(h * h / self.contentH))
        local barY = math.floor(-self:getYScroll() / (self.contentH - h) * (h - barH))
        local c = T.color.tileEdge
        self:drawRect(self:getWidth() - 4, barY - self:getYScroll(), 3, barH, 1, c.r, c.g, c.b)
    end
end

-- Panel ----------------------------------------------------------------------------

-- A container the character may not open: one built by another player and
-- locked to them - the only case the game itself locks a container button.
-- (Asked of the object, not of the game's button: a mod that rebuilds those
-- buttons left them without `onclick`, and every row, the floor too, came out
-- locked - a player's screenshots, 2026-10-16.)
local function lockedFor(container, player)
    local obj = container:getParent()
    return player ~= nil and obj ~= nil and instanceof(obj, "IsoThumpable") and obj:isLockedToCharacter(player) == true
end

KnoxLootPanel = ISPanel:derive("KnoxLootPanel")

function KnoxLootPanel:new(x, y, w, h, playerNum)
    local o = ISPanel:new(x, y, w, h)
    setmetatable(o, self)
    self.__index = self
    o.playerNum = playerNum
    o.background = false
    o.containers = {}
    o.selected = nil
    o.view = nil
    o.lastRefreshMs = 0
    return o
end

function KnoxLootPanel:player()
    return getSpecificPlayer(self.playerNum)
end

function KnoxLootPanel:metrics()
    local ft = T.fontH(T.fontText)
    local m = {}
    m.listW = math.floor(T.cell * 4.6 + 0.5)
    m.rowH = ft * 2 + T.pad
    m.gap = math.max(4, math.floor(T.cell / 8))
    m.gridX = m.listW + T.pad
    m.headerH = T.sectionH + 4
    return m
end

function KnoxLootPanel:createChildren()
    local m = self:metrics()
    self.m = m
    self.area = KnoxLootGridArea:new(m.gridX, m.headerH, self:getWidth() - m.gridX, self:getHeight() - m.headerH)
    self.area:initialise()
    self:addChild(self.area)
    -- big containers get a grid as wide as this column shows (see KnoxGrid.getSize)
    KnoxGrid.worldCols = math.max(8, math.min(12, math.floor((self.area:getWidth() - 6) / T.cell)))
    self:refresh(true)
end

-- Containers ------------------------------------------------------------------------

function KnoxLootPanel:refresh(force)
    local player = self:player()
    local page = getPlayerLoot(self.playerNum)
    if not player or not page then return end
    local now = getTimestampMs()
    local sq, dir = player:getCurrentSquare(), player:getDir()
    -- The game's search for containers around is slow where there are many of
    -- them (a warehouse, a big base): then it is done less often - a change or
    -- a step waits a few of its run times, the look-over without one 40 of them.
    local since = now - self.lastRefreshMs
    local cost = self.refreshCost or 0
    local moved = sq ~= self.lastSquare or dir ~= self.lastDir
    local scanned = false
    if force or ((KnoxLootPanel.dirty or moved) and since >= cost * 4)
        or since > math.max(REFRESH_MS, cost * 40) then
        scanned = true
        KnoxLootPanel.dirty = false
        self.lastSquare, self.lastDir = sq, dir
        page:refreshBackpacks()
        local done = getTimestampMs()
        self.refreshCost = done - now
        self.lastRefreshMs = done
    end

    local only = KnoxLootPanel.onlyOpened()
    -- in a car: the floor outside, to drop things through the door, when the game
    -- lets one (its "Drop": the door or its window open, or no window) - the
    -- game's list has no floor there, and the screen covers the world it was
    -- dropped onto (LBBz, 2026-10-19)
    local carDrop = player:getVehicle() ~= nil and KnoxLootPanel.canDropFromCar(player)
    local backpacks = page.backpacks or {}
    -- (the column's list made anew only when the game's has changed - it refreshes
    -- it on its own too: ISInventoryPage.dirtyUI - or what picks from it has: made
    -- every frame, it cost a table and a few calls into the game per container)
    if scanned or only ~= self.listOnly or self.opened ~= self.listOpened or carDrop ~= self.listCarDrop
            or not self:sameSource(backpacks) then
        self.listOnly, self.listOpened, self.listCarDrop = only, self.opened, carDrop
        local src = {}
        for i, b in ipairs(backpacks) do src[i] = {c = b.inventory, n = b.name, i = b.textureOverride or b.image} end
        self.listSrc = src
        local list = {}
        -- (the setting "Surroundings: only the opened one": that container, the
        -- others of the same piece of furniture - a fridge's freezer, an oven's top
        -- shelf; with the fridge opened its freezer could not be reached, The
        -- laziest's report, 2026-10-16 - and the floor)
        local openedObj = only and self.opened and self.opened:getParent() or nil
        -- (furniture only: a car's trunk opened from outside is that trunk alone)
        if openedObj and (not instanceof(openedObj, "IsoObject") or instanceof(openedObj, "BaseVehicle")) then openedObj = nil end
        for _, b in ipairs(backpacks) do
            local c = b.inventory
            if c and (not only or c == self.opened or c:getType() == "floor"
                    or (openedObj ~= nil and c:getParent() == openedObj)) then
                table.insert(list, {container = c, name = b.name or "?",
                                    icon = b.textureOverride or b.image, locked = lockedFor(c, player)})
            end
        end
        if carDrop then
            table.insert(list, {container = KnoxLootPanel.carFloor(), name = getTextOrNull("IGUI_ContainerTitle_floor") or "",
                                icon = ContainerButtonIcons and ContainerButtonIcons.floor or nil, locked = false})
        end
        -- Walking with the screen open used to retain every cupboard and body
        -- passed along the way in the two animation maps (audit, 2026-12-30).
        if self.plates or self.nameSt then
            local plates, names = {}, {}
            for _, row in ipairs(list) do
                local c = row.container
                if self.plates then plates[c] = self.plates[c] end
                if self.nameSt then names[c] = self.nameSt[c] end
            end
            self.plates, self.nameSt = plates, names
        end
        self.containers = list
    end
    local list = self.containers

    -- keep the chosen container while it is still around, else take the one
    -- the game picked (the one the character faces), else the first
    local keep = false
    for _, c in ipairs(list) do
        if c.container == self.selected and not c.locked then keep = true end
    end
    if not keep then
        local pick
        for _, c in ipairs(list) do
            if not c.locked and c.container == page.inventory then pick = c.container end
        end
        if not pick then
            for _, c in ipairs(list) do
                if not c.locked then pick = c.container break end
            end
        end
        -- (a failure here is told in the log by name, see report)
        local ok, err = pcall(self.select, self, pick, false)
        if not ok then
            if self.lastFail ~= tostring(err) then
                self.lastFail = tostring(err)
                print("[Knox] surroundings: choosing " .. tostring(pick and pick:getType()) .. " failed: " .. tostring(err))
            end
        end
    else
        -- the game's loot window follows our choice (its context menu
        -- actions like "Put in" use it), silently
        page.inventory = self.selected
        if page.inventoryPane then page.inventoryPane.inventory = self.selected end
    end
    -- (only when the game looked round again or the choice changed: built every
    -- frame it cost a string per container per frame - a performance pass, 2026-10-16)
    if scanned or self.selected ~= self.reportedSel then
        self.reportedSel = self.selected
        self:report(page, only)
    end
end

--- Is the game's list the one the column's list was made from? (table reads only:
--- its buttons are a pool the game fills anew, so their containers are compared)
function KnoxLootPanel:sameSource(backpacks)
    local src = self.listSrc
    if not src or #src ~= #backpacks then return false end
    for i, b in ipairs(backpacks) do
        local s = src[i]
        if s.c ~= b.inventory or s.n ~= b.name or s.i ~= (b.textureOverride or b.image) then return false end
    end
    return true
end

-- What the column was given and what it made of it, a line in console.txt
-- each time that changes (40 at most a game). A player's containers were all
-- shown locked and none could be chosen, and the log had nothing to tell why
-- (2026-10-16).
local reportsLeft = 40
function KnoxLootPanel:report(page, only)
    if reportsLeft <= 0 then return end
    local parts = {}
    for _, b in ipairs(page.backpacks or {}) do
        local c = b.inventory
        local mark = ""
        if c == nil then mark = "!nocontainer"
        else
            for _, e in ipairs(self.containers) do
                if e.container == c and e.locked then mark = "!locked" end
            end
            if c == self.selected then mark = mark .. "*" end
        end
        table.insert(parts, tostring(c and c:getType() or "?") .. mark .. (b.onclick == nil and "~" or ""))
    end
    local line = "game " .. #(page.backpacks or {}) .. " [" .. table.concat(parts, " ") .. "], listed " .. #self.containers
        .. ", scope " .. tostring(T.choice("loot.scope")) .. (only and " (only opened)" or "")
        .. ", chosen " .. tostring(self.selected and self.selected:getType() or "none")
        .. ", grid " .. tostring(self.view ~= nil)
    if line == self.lastReport then return end
    self.lastReport = line
    reportsLeft = reportsLeft - 1
    print("[Knox] surroundings: " .. line)
end

--- Does the column list only the opened container and the floor? (the setting
--- loot.scope; "auto": while Viewpoint's own view is on - looking around in 3D,
--- the containers are gone through one by one, as in its crosshair loot menu;
--- not with OldPoint's overhead camera, which sees all around as the game's does)
function KnoxLootPanel.onlyOpened()
    -- in a car: its seats, glove box and trunk are all within reach (and nothing
    -- there is "opened" from the world: the list would be empty)
    local p = getSpecificPlayer(0)
    if p and p:getVehicle() then return false end
    local v = T.choice("loot.scope")
    if v == "opened" then return true end
    if v == "all" then return false end
    return KnoxCompat ~= nil and KnoxCompat.viewpointLooking()
end

--- May the character drop things out of the car? The game's own rule for its
--- "Drop" (ISInventoryPaneContextMenu): a door by the seat, and that door or its
--- window open (or broken, or no window). Its drop goes through that door.
function KnoxLootPanel.canDropFromCar(player)
    local vehicle = player:getVehicle()
    if not vehicle then return false end
    local ok, can = pcall(function()
        local door = vehicle:getPassengerDoor(vehicle:getSeat(player))
        if not door then return false end
        local d = door:getDoor()
        if not d or d:isOpen() then return true end
        local wp = VehicleUtils.getChildWindow(door)
        local w = wp and wp:getWindow()
        return w == nil or w:isOpen() or w:isDestroyed()
    end)
    return ok and can == true
end

--- The floor shown in a car: a container of Knox's own, always empty (the
--- game's floor container isn't emptied in a car - it still held what lay by
--- the car when the character got in). What is dropped on it goes out (KnoxDrag.moveTo).
local carFloor = nil
function KnoxLootPanel.carFloor()
    if not carFloor then
        carFloor = ItemContainer.new("floor", nil, nil)
        carFloor:setExplored(true)
    end
    return carFloor
end

--- Show a given container (one clicked in the world): fresh list, then select it.
--- It is "the opened one" for the setting above.
function KnoxLootPanel:focus(container)
    self.opened = container
    self:refresh(true)
    for _, c in ipairs(self.containers) do
        if c.container == container then
            if not c.locked then self:select(container, false) end   -- the game already played the open sound
            return
        end
    end
    -- (asked to open a container the game's own list doesn't have - Viewpoint's
    -- loot key, a mod: said once per kind, "containers don't open" can be told apart)
    local kind = tostring(container and container:getType())
    KnoxLootPanel.notListed = KnoxLootPanel.notListed or {}
    if container and not KnoxLootPanel.notListed[kind] then
        KnoxLootPanel.notListed[kind] = true
        print("[Knox] surroundings: asked to open " .. kind .. ", not in the game's list of containers around")
    end
end

-- Looked into already: a container opened in Knox gets a mark in the list. It
-- is kept on what the container belongs to (the furniture, the corpse, the car
-- part, the bag), so it lasts with the save. The game's own "explored" can't
-- tell: it is set on every container around when they get their loot.

--- What keeps the mark and under which key; nil when none can (the floor, the
--- character's own pockets - never searched).
local function seenHolder(container)
    if container:getType() == "floor" then return nil end
    local item = container:getContainingItem()
    if item then return item, "knoxSeen" end
    local part = container:getVehiclePart()
    if part then return part, "knoxSeen" end
    local obj = container:getParent()
    if obj and instanceof(obj, "IsoPlayer") then return nil end
    -- an object may hold several containers (a fridge and its freezer)
    if obj and obj.getModData then return obj, "knoxSeen_" .. tostring(container:getType()) end
    return nil
end

--- Can the mark be kept for this container at all?
function KnoxLootPanel.canMark(container)
    return seenHolder(container) ~= nil
end

-- (in a game with others a search is the character's own - the author, 2026-10-20:
-- kept by the server per character under the container's key, KnoxNet)
-- Two counters can share the same square AND type (Muldraugh 10769,10267,
-- MP audit, 2026-12-30). Preserve existing keys where unambiguous. These
-- addresses are only for searches, never rewrite saved grid positions.
local function searchAddress(c)
    local key = KnoxGrid.containerKey(c, nil)
    if c:getContainingItem() then return key end
    local obj = c:getParent()
    if not obj then return key end
    if instanceof(obj, "IsoDeadBody") then
        local id = obj.getObjectIDAsLong and obj:getObjectIDAsLong()
        if id and id > 0 then return "body:" .. tostring(id) end
        if obj.getStaticMovingObjectIndex then return key .. ":" .. tostring(obj:getStaticMovingObjectIndex()) end
        return key
    end
    local part = c:getVehiclePart()
    local kind = c:getType()
    if part then
        if string.sub(key, 1, 2) == "mk" then return key end  -- already includes the part id
        if obj.getPartCount and part.getId then
            for i = 0, obj:getPartCount() - 1 do
                local other = obj:getPartByIndex(i):getItemContainer()
                if other and other ~= c and other:getType() == kind then return key .. ":" .. part:getId() end
            end
        end
        return key
    end
    local sq = obj.getSquare and obj:getSquare()
    local list = sq and sq:getObjects()
    if list and obj.getObjectIndex and obj.getContainerIndex then
        for i = 0, list:size() - 1 do
            local o = list:get(i)
            for j = 0, o:getContainerCount() - 1 do
                local other = o:getContainerByIndex(j)
                if other and other ~= c and other:getType() == kind then
                    return key .. ":" .. obj:getObjectIndex() .. ":" .. obj:getContainerIndex(c)
                end
            end
        end
    end
    return key
end

local addresses, addressCount = {}, 0
function KnoxLootPanel.forgetAddresses()
    if addressCount > 0 then addresses, addressCount = {}, 0 end
end

local function netKey(container)
    if not (KnoxNet and KnoxNet.mp()) then return nil end
    -- One address per holder across the list, header and every tile.
    -- Refresh on world updates, and periodically for changes by other mods.
    local now = getTimestampMs()
    local entry = addresses[container]
    if entry and now >= entry.ms and now - entry.ms < REFRESH_MS then return entry.key end
    local key = searchAddress(container)
    if not entry then
        if addressCount >= 256 then KnoxLootPanel.forgetAddresses() end
        entry = {}
        addresses[container], addressCount = entry, addressCount + 1
    end
    entry.key, entry.ms = key, now
    return key
end

function KnoxLootPanel.isSeen(container)
    local owner, key = seenHolder(container)
    if not owner then return false end
    local nk = netKey(container)
    if nk then return KnoxNet.isSeen(nk) end
    -- (asked every frame for every row and tile: a thing or object with no
    -- modData yet is not given an empty one just by being looked at)
    if (instanceof(owner, "InventoryItem") or instanceof(owner, "IsoObject")) and not owner:hasModData() then return false end
    return owner:getModData()[key] == true
end

function KnoxLootPanel.markSeen(container)
    local owner, key = seenHolder(container)
    if not owner then return end
    local nk = netKey(container)
    if nk then KnoxNet.setSeen(nk, true) else owner:getModData()[key] = true end
end

--- Not looked into any more (the filming mode's "search again": KnoxStudio).
function KnoxLootPanel.unmarkSeen(container)
    local owner, key = seenHolder(container)
    if not owner then return end
    local nk = netKey(container)
    if nk then
        KnoxNet.setSeen(nk, false)
    elseif not (instanceof(owner, "InventoryItem") or instanceof(owner, "IsoObject")) or owner:hasModData() then
        owner:getModData()[key] = nil
    end
end

function KnoxLootPanel:select(container, byUser)
    if container == self.selected and self.view then return end
    -- the chosen row's sand frame slides from the old row to the new one
    for i, c in ipairs(self.containers) do
        if c.container == self.selected then
            -- A second notch can arrive while the list is still moving (author, 2026-12-29).
            self.selFrom = self.selDrawY or (i - 1) * (self.m.rowH + self.m.gap)
            self.selMs = getTimestampMs()
        end
    end
    self.listTarget = nil
    self.selected = container
    self.header, self.btnPress, self.iconHint = nil, nil, nil
    self:actionsChanged()
    local page = getPlayerLoot(self.playerNum)
    if container and page then
        if byUser then
            page:setNewContainer(container)   -- also plays the open sound
        else
            page.inventory = container
            if page.inventoryPane then page.inventoryPane.inventory = container end
        end
    end
    local oldW = self.view and self.view:getWidth() or 0
    local oldH = self.view and self.view:getHeight() or 0
    -- what lay in the grid being left: it fades out while the grid changes its size
    local gone = {}
    if self.view and byUser then
        for _, e in ipairs(self.view.layout.placed) do
            if #gone >= 80 then break end
            -- (not what a search left half-way has not found yet: it must not show
            -- while fading out either - seen in game 2026-10-14)
            -- (the thing being found right now: its filling plate fades out with the rest)
            -- (kept in pixels: a bag with compartments has its tiles where they are)
            local st, frac = KnoxSearch.stateOf(e.item, e)
            local px, py, pw, ph = self.view:tileRect(e)
            if px then px = px + self.view:getX() end
            if px and st == "current" then
                table.insert(gone, {searchPlate = true, frac = frac, x = px, y = py, w = pw, h = ph, a = 1})
            end
            if px and not e.reserved and not st then
                -- (its level as the grid has it: a stack's is their average; asked once, not each frame)
                local level
                if e.draw then level = e.draw.level else level = T.itemLevel(e.item) end
                table.insert(gone, {item = e.item, x = px, y = py, w = pw, h = ph, a = e.ghost and 0.4 or 1,
                                    level = level, broken = e.item:isBroken()})
            end
        end
    end
    KnoxGrid.releaseView(self.view)
    if container then
        self.view = KnoxGridView:new(0, 0, container, self.playerNum)
        self.view:initialise()
        -- not looked into yet: it is searched first, and marked when that is done
        -- (see KnoxSearch); else it is marked at once
        if not KnoxSearch.begin(container, self.view.layout) then KnoxLootPanel.markSeen(container) end
        if byUser then
            local now = getTimestampMs()
            -- the grid first changes its size from the last container's to this
            -- one's (an empty grid stretching or shrinking: see prerender)...
            local wait = 0
            if oldW > 0 then
                self.morph = {w = oldW, h = oldH, ms = now, gone = gone}
                wait = 150
            end
            -- ...then its things settle into their cells, row after row
            for _, e in ipairs(self.view.layout.placed) do
                KnoxGridView.settle[e.item] = now + wait + math.min(160, e.y * 22)
            end
        end
    else
        self.view = nil
    end
    self.area:setView(self.view)
end

-- Drawing -------------------------------------------------------------------------------

-- Which picture a button of the object's own action gets, by the name of the
-- game's handler behind it (first match; anything else: three dots).
local ACTION_ICONS = {
    {"MoveToFloor", "floor"}, {"RemoveAll", "cross"}, {"RemoveCampfire", "cross"},
    {"Settings", "sliders"}, {"SetMode", "sliders"}, {"Toggle", "power"},
    {"RemoveTank", "minus"}, {"PutOut", "minus"}, {"AddTank", "plus"}, {"AddFuel", "plus"}, {"AddCorpse", "plus"},
    {"LightFuel", "fire"}, {"LockTrunk", "lock"}, {"CloseTrunk", "lid"}, {"WearAll", "plus"},
}

local function actionIcon(handlerType)
    for _, pair in ipairs(ACTION_ICONS) do
        if string.find(handlerType or "", pair[1], 1, true) then return pair[2] end
    end
    return "dots"
end

--- How far right the grid stands under its header: a bag with compartments
--- narrower than the header (six cells at least) in the middle, symmetric as its
--- compartments are; a plain grid at the left.
function KnoxLootPanel:gridOffset()
    local v = self.view
    if not (v and v.layout and v.layout.shape) then return 0 end
    local w = math.min(self:getWidth() - self.m.gridX, math.max(v:getWidth(), 6 * T.cell + 1))
    return math.max(0, math.floor((w - v:getWidth()) / 2))
end

--- The chosen container's header: as wide as its grid (six cells at least),
--- the name and the size on the left, small square picture buttons at its
--- right end - Sort, Take all, then one for each action the object itself
--- offers (move to the floor, remove all, switch on, settings, lock the
--- boot...). A button's name shows above it while the mouse is on it.
--- @return {x, w, h, info, bad, textRight, buttons = {{rect, title, id, icon, action}}}
function KnoxLootPanel:headerLayout()
    local m, pad = self.m, T.pad
    local L = self.view and self.view.layout
    local w = math.min(self:getWidth() - m.gridX, math.max(self.view and self.view:getWidth() or 0, 6 * T.cell + 1))
    -- between two containers the header goes from the last one's width to this one's with the grid
    local morph = self.morph
    if morph then
        local t = T.anim(math.max(0, math.min(1, (getTimestampMs() - morph.ms) / 150)), "anim.switch")
        local e = 1 - (1 - t) * (1 - t)
        local w0 = math.min(self:getWidth() - m.gridX, math.max(morph.w, 6 * T.cell + 1))
        w = math.floor(w0 + (w - w0) * e + 0.5)
    end
    -- Include the outside of the frame while keeping the grid at gridX (2026-12-11).
    local left = m.gridX - KnoxGridView.FRAME_OUTSET
    local right = math.min(self:getWidth(), m.gridX + w + KnoxGridView.FRAME_OUTSET)
    local out = self.header or {buttons = {}}
    out.x, out.w, out.h = left, right - left, m.headerH
    if not (L and self.selected) then
        if #out.buttons > 0 then out.buttons, out.actions = {}, nil end
        out.info, out.bad, out.textRight = "", false, right - pad
        return out
    end
    local base = L.free and math.max(L.minRows, L.bottom) or (L.baseRows or L.rows)
    if out.layout ~= L or out.base ~= base or out.cols ~= L.cols or out.limit ~= L.limit or L.shape then
        out.layout, out.base, out.cols, out.limit, out.size = L, base, L.cols, L.limit, KnoxGrid.sizeText(L)
    end
    out.info = out.size
    -- being searched: how many things are found so far, of all in it - things,
    -- as the list's plate counts (the tiles of this go only, 0 / 5, didn't
    -- count what an earlier go had found while the plate said 2)
    if KnoxSearch.busy(self.selected) then
        out.info = getText("IGUI_Knox_Searching", KnoxSearch.found(), self.selected:getItems():size())
    end
    out.bad = #L.overflow > 0
    if out.bad then out.info = getText("IGUI_Knox_Overflow", #L.overflow) .. "  " .. out.info end
    -- Only the header width, layout mode and object controls dictate the
    -- buttons. Search progress and the item count above are always live.
    local actions = self:objectActions()
    if #actions == 0 then actions = nil end
    local eye = KnoxOrder.layoutOf(self.selected) and (KnoxOrder.ghostsOn() and "IGUI_Knox_Order_HideGhosts" or "IGUI_Knox_Order_ShowGhosts") or nil
    if #out.buttons > 0 and out.right == right and out.pad == pad and out.buttonH == m.headerH
            and out.free == L.free and out.eye == eye and out.actions == actions and out.epoch == T.listEpoch then return out end
    out.right, out.pad, out.buttonH = right, pad, m.headerH
    out.free, out.eye, out.actions, out.epoch = L.free, eye, actions, T.listEpoch
    local list = {{title = getText("IGUI_Knox_SortFull"), id = "sort", icon = "sort"}}
    -- Compact, left of Sort: only with no limit (KnoxGrid.free; the author 2026-11-15, mockup K1)
    if L.free then table.insert(list, {title = getText("IGUI_Knox_Compact"), id = "compact", icon = "compact"}) end
    -- the eye: the layout's silhouettes shown or hidden (only where there is a layout)
    if eye then table.insert(list, {title = getText(eye), id = "ghosts", icon = "eye"}) end
    table.insert(list, {title = getText("IGUI_Knox_TakeAll"), id = "take", icon = "take"})
    if actions then
        for _, a in ipairs(actions) do
            table.insert(list, {title = a.title, id = "act", icon = actionIcon(a.type), action = a})
        end
    end
    local gap = 3
    local s = m.headerH - KnoxGridView.FRAME_OUTSET - 2 * gap
    local x = right - 3
    for _, b in ipairs(list) do
        b.rect = {x - s, gap, s, s}
        out.textRight = b.rect[1] - pad
        x = x - s - 4
    end
    out.buttons = list
    return out
end

--- The picture of a header button, drawn of plain rectangles inside rect `r`.
local function drawIcon(ui, r, icon, c, a, centreY)
    local s = r[3]
    local u = math.max(2, math.floor(s / 9 + 0.5))        -- stroke
    local p = math.floor(s * 0.24 + 0.5)                  -- margin
    local x0, y0, w = r[1] + p, r[2] + p, s - p * 2
    local x1, y1 = x0 + w, y0 + w
    local cx, cy = r[1] + math.floor(s / 2), r[2] + math.floor(s / 2)
    local hu = math.floor(u / 2)
    local function box(x, y, bw, bh) ui:drawRect(x, y, bw, bh, a or 1, c.r, c.g, c.b) end
    if icon == "eye" then
        KnoxOrder.drawEye(ui, r, c, KnoxOrder.ghostK(), a)
    elseif icon == "sort" then
        -- three bars, each shorter than the one above by the same step (10 / 7 / 4, not
        -- 10 / 7 / 3 - the author 2026-11-16)
        local step = math.floor((w - u) / 2)
        local d = math.floor(w / 3 + 0.5)
        box(x0, y0, w, u)
        box(x0, y0 + step, w - d, u)
        box(x0, centreY and y1 - u or y0 + step * 2, w - d * 2, u)
    elseif icon == "take" then
        -- an arrow to the left, towards the character's bags, onto a line
        local head = math.max(3, math.floor(w * 0.36 + 0.5))
        local tip = x0 + u + 1
        box(tip + head, cy - hu, x1 - tip - head, u)
        for i = 0, head - 1 do box(tip + i, cy - i, 1, i * 2 + 1) end
        box(x0, y0, u, w)
    elseif icon == "floor" then
        -- an arrow down onto a line: to the floor
        local head = math.max(3, math.floor(w * 0.36 + 0.5))
        local base = y1 - u
        local tip = base - 2
        box(cx - hu, y0, u, tip - head - y0 + 1)
        -- (each row of the head 2i + u wide, around the stem: centred on it as the line is -
        -- 2i + 1 stood half a pixel right of it, the critic 2026-11-15)
        for i = 0, head - 1 do box(cx - hu - i, tip - i, i * 2 + u, 1) end
        box(x0, base, w, u)
    elseif icon == "compact" then
        -- a line on top, an arrow up to it: the things go up (the "floor" one turned over;
        -- Compact, the author 2026-11-15, mockup free_grid.html K1)
        local head = math.max(3, math.floor(w * 0.36 + 0.5))
        local tip = y0 + u + 1
        box(x0, y0, w, u)
        for i = 0, head - 1 do box(cx - hu - i, tip + i, i * 2 + u, 1) end
        box(cx - hu, tip + head, u, y1 - tip - head)
    elseif icon == "cross" then
        for i = 0, w - u do
            box(x0 + i, y0 + i, u, u)
            box(x1 - u - i, y0 + i, u, u)
        end
    elseif icon == "plus" or icon == "minus" then
        box(x0, cy - hu, w, u)
        if icon == "plus" then box(cx - hu, y0, u, w) end
    elseif icon == "power" then
        -- a bar in an open ring
        box(cx - hu, y0 - 1, u, math.floor(w * 0.5))
        local top = y0 + math.floor(w * 0.3)
        box(x0, top, u, y1 - top)
        box(x1 - u, top, u, y1 - top)
        box(x0, y1 - u, w, u)
    elseif icon == "sliders" then
        -- three lines, a knob at a different place on each
        local step = math.floor((w - u) / 2)
        local knob = u + 2
        for i = 0, 2 do
            local y = y0 + step * i
            box(x0, y, w, math.max(1, u - 1))
            local kx = x0 + math.floor((w - knob) * ((i == 1) and 0.75 or (i == 0 and 0.2 or 0.45)))
            box(kx, y - 1, knob, u + 1)
        end
    elseif icon == "fire" then
        -- a flame: a pointed top widening to a flat base
        for i = 0, w - 1 do
            local half = math.floor(i * 0.5)
            box(cx - half, y0 + i, half * 2 + 1, 1)
        end
        box(x0 + 1, y1 - u, w - 2, u)
    elseif icon == "lock" then
        local body = math.floor(w * 0.55)
        box(x0, y1 - body, w, body)
        local sw = math.floor(w * 0.6)
        local sx = cx - math.floor(sw / 2)
        box(sx, y0, sw, u)
        box(sx, y0, u, w - body)
        box(sx + sw - u, y0, u, w - body)
    elseif icon == "lid" then
        -- closing: a lid coming down onto a box
        box(x0, y0, w, u)
        for i = 0, math.floor(w * 0.3) do box(cx - i, y0 + u + 2 + math.floor(w * 0.3) - i, i * 2 + 1, 1) end
        box(x0, y1 - u, w, u)
    else
        -- three dots
        local d = u + 1
        local gap = math.floor((w - d * 3) / 2)
        for i = 0, 2 do box(x0 + i * (d + gap), cy - math.floor(d / 2), d, d) end
    end
end
KnoxLootPanel.drawIcon = drawIcon   -- (the Sort button of the character's bags draws the same picture)
local inRect = T.inRect

-- What the game's loot window offers for the object of the chosen container
-- (a bin's "Remove all", a stove's "Turn on" and settings, a fireplace's fuel,
-- a car trunk's lock...): the game's own handlers say when and what
-- (ISLootWindowContainerControls); Knox draws them as its buttons in the
-- header. Take all stays Knox's own; picture-only buttons are left out.
local SKIP_HANDLERS = {
    ISLootWindowObjectControlHandler_TakeAll = true, ISLootWindowFloorControlHandler_TakeAll = true,
    ISLootWindowObjectControlHandler_TakeSameType = true, ISLootWindowFloorControlHandler_TakeSameType = true,
}

--- The object a container belongs to, as the game's loot window finds it.
local function objectOf(container)
    local outer = container:getOutermostContainer()
    if outer and outer:getVehiclePart() then return outer:getVehiclePart():getVehicle() end
    if container:getContainingItem() then return container:getContainingItem():getWorldItem() end
    return container:getParent()
end

--- {handler, title} for the chosen container: asked of the game's handlers a
--- few times a second (some twenty of them, a pcall or two each - they were asked
--- every frame), anew at once when another container is chosen or a button of
--- the header is pressed (KnoxLootPanel:actionsChanged).
local ACTIONS_MS = 200

function KnoxLootPanel:objectActions()
    local now = getTimestampMs()
    local c = self.actionsFor
    if c and c.container == self.selected and now - c.ms < ACTIONS_MS then return c.list end
    local list = self:askObjectActions()
    self.actionsFor = {container = self.selected, ms = now, list = list}
    return list
end

function KnoxLootPanel:actionsChanged()
    self.actionsFor = nil
end

function KnoxLootPanel:askObjectActions()
    local out = {}
    local page = getPlayerLoot(self.playerNum)
    local container = self.selected
    if not page or not container or not ISLootWindowContainerControls_HandlerList then return out end
    local object = objectOf(container)
    local list
    if object then
        list = ISLootWindowContainerControls_HandlerList
    elseif container:getType() == "floor" then
        list = ISLootWindowContainerControls_FloorHandlerList
    end
    if not list then return out end
    self.handlers = self.handlers or {}
    local player = self:player()
    for _, cls in ipairs(list) do
        if not SKIP_HANDLERS[cls.Type] then
            local h = self.handlers[cls]
            if not h then
                h = cls:new()
                self.handlers[cls] = h
            end
            h.lootWindow, h.playerNum, h.playerObj = page, self.playerNum, player
            h.object, h.container = object, container
            local ok, visible = pcall(h.shouldBeVisible, h)
            if ok and visible then
                local ok2, control = pcall(h.getControl, h)
                local title = ok2 and control and control.title or ""
                if title ~= "" then
                    -- a switch (stove, washer, dryer, barbecue): is the thing on now?
                    local on = false
                    if object and string.find(cls.Type or "", "Toggle", 1, true) then
                        if object.Activated then on = object:Activated() == true
                        elseif object.isActivated then on = object:isActivated() == true end
                    end
                    table.insert(out, {handler = h, title = title, type = cls.Type, on = on})
                end
            end
        end
    end
    return out
end

function KnoxLootPanel:runAction(a)
    local ok, err = pcall(a.handler.perform, a.handler)
    if not ok then print("[Knox] loot action: " .. tostring(err)) end
    self:actionsChanged()   -- (a switch turned: lit or not at once)
    -- the game's "Remove all?" question: over the Knox screen, always
    local page = getPlayerLoot(self.playerNum)
    local dlg = page and page.inventoryPane and page.inventoryPane.removeAllDialog
    if dlg then
        dlg:setAlwaysOnTop(true)
        dlg:bringToTop()
    end
    -- a menu the handler opened (fuel to add...) goes to the mouse, not to the hidden game window
    local menu = getPlayerContextMenu(self.playerNum)
    if menu and menu:getIsVisible() then
        menu:setX(getMouseX())
        menu:setY(getMouseY())
    end
end

-- The rows of the container list: ready lists by the row's place, a set per player,
-- for good (the inventory's FPS, stage 2 - the author, 2026-10-29)
local rowLists, headerLists = {}, {}
local ROW_FRAME = 3
local LIST_BAR_W = 3
local HEADER_BUTTON_FRAME = 3
local HEADER_BUTTON_STYLE = {}
local LIT_ICON = {r = 0.08, g = 0.08, b = 0.08}

function KnoxLootPanel.knoxHotReload()
    T.listEpoch = T.listEpoch + 1
end

function KnoxLootPanel:prerender()
    if self.queuedAction then
        local a = self.queuedAction
        self.queuedAction = nil
        self:runAction(a)
    end
    self:refresh(false)
    KnoxSearch.tick(self.selected, self.view and self.view.layout)
    local m, pad = self.m, T.pad
    local player = self:player()
    local ft = T.fontH(T.fontText)
    local mx, my = self:getMouseX(), self:getMouseY()
    local over = self:isMouseOver()

    -- container list: scrolls with the wheel when it is taller than the column
    -- (a shop, a car with all its parts), clipped to the column
    local listH = self:getHeight()
    local total = #self.containers * (m.rowH + m.gap) - m.gap
    local nowMs = getTimestampMs()
    local t = self.selMs and T.anim(math.min(1, (nowMs - self.selMs) / 140), "anim.switch") or 1
    local slide = 1 - (1 - t) * (1 - t)
    -- Move the rows, their hit boxes and the thumb with the selection frame.
    if self.listTarget then
        self.listScroll = math.floor(self.listFrom + (self.listTarget - self.listFrom) * slide + 0.5)
        if t >= 1 then self.listTarget = nil end
    end
    self.listScroll = math.max(0, math.min(self.listScroll or 0, total - listH))
    local listW = m.listW
    if total > listH then
        -- Equal whole-pixel margins around the 3 px thumb, without moving the grid (author, 2026-12-29).
        local free = m.gridX - KnoxGridView.FRAME_OUTSET - listW - LIST_BAR_W
        listW = listW - free % 2
    end
    self:setStencilRect(0, 0, listW, listH)
    local listBox = self.listBox or {0, 0, 0, 0}
    self.listBox = listBox
    listBox[3], listBox[4] = listW, listH
    local hitRows = self.rowRects or {}
    self.rowRects = hitRows
    local y = -self.listScroll
    local lists = rowLists[self.playerNum]
    if not lists then
        lists = {}
        rowLists[self.playerNum] = lists
    end
    local quickTargets = KnoxActions.quickLit and KnoxActions.quickLit()
    local query = KnoxGridView.query()
    for i, c in ipairs(self.containers) do
        local hit = hitRows[i]
        if not hit then
            hit = {rect = {0, 0, 0, 0}}
            hitRows[i] = hit
        end
        local r = hit.rect
        hit.entry, r[2], r[3], r[4] = c, y, listW, m.rowH
        local active = c.container == self.selected
        local hover = over and inRect(mx, my, r) and not c.locked
        -- (while the chosen row's frame is sliding to it, the row has a plain one)
        local sliding = active and t < 1
        if sliding then self.selRow = r end
        local dragOver = hover and KnoxDrag.isActive()
        local ix = 12
        local iconS = math.floor((m.rowH - 7) * 0.7)   -- the icon's place; the picture itself: see below
        -- icon, name and count: centred in the row
        local area = m.rowH
        local iy = y + math.floor((area - iconS) / 2)
        local ty = y + math.floor((area - ft) / 2)
        -- how many things are in it, in a small sand frame near the right edge.
        -- Not looked into yet: nobody knows - the plate is grey and empty;
        -- looked into: sand with the number, and the name a little dimmer
        local seen = c.container:getType() == "floor" or KnoxLootPanel.isSeen(c.container)
        local unknown = not seen and not c.locked
        local countText = unknown and "" or tostring(c.container:getItems():size())
        -- Looked into but not searched through (being searched now, or a search
        -- left half-way - switched to another container): how many things are
        -- found so far, sand on a dark plate in a sand frame. The rest of what is
        -- in it stays unknown; the plate fills with sand once all is found. (It
        -- was grey and empty as if never looked into: a player's remark, 14.10.)
        local partial = false
        if unknown then
            local busy = KnoxSearch.busy(c.container)
            local n = busy and KnoxSearch.found() or KnoxSearch.knownIn(c.container)
            if busy or n > 0 then
                unknown, partial = false, true
                countText = tostring(n)
            end
        end
        -- a search by name is on: a container looked into says how many things
        -- in it match (sand plate; grey with a dim 0 when none) - a half searched
        -- one, how many of what is found so far. One not looked into says
        -- nothing: nobody knows what is in it.
        local q = query
        local plateOff = unknown
        local zero = false
        if q and (seen or partial) and not c.locked then
            local n = seen and KnoxGridView.countIn(c.container, q) or KnoxSearch.knownIn(c.container, q)
            countText = tostring(n)
            plateOff = n == 0
            zero = n == 0
            if zero then partial = false end
        end
        local cf = T.fontCaps
        local boxH = ft + 4
        local boxW = math.max(boxH, T.measure(cf, countText) + 10)
        local boxX = listW - 10 - boxW
        local cw = boxW + 4
        local nameX = ix + iconS + 12
        local nameW = listW - nameX - cw - 12
        local nameC = c.locked and T.color.dim or (active and T.color.bright or (seen and T.color.dim or T.color.text))
        -- The plate turns from grey to sand over a moment (a container just
        -- looked into, a search begun), and its number rolls when it changes.
        self.plates = self.plates or {}
        local st = self.plates[c.container]
        if not st then
            st = {mix = (unknown or partial) and 0 or 1, part = partial and 1 or 0, ms = nowMs}
            self.plates[c.container] = st
        end
        local want = (plateOff or partial) and 0 or 1
        local wantPart = partial and 1 or 0
        local k = T.anim(math.min(1, math.min(100, nowMs - st.ms) / 140), "anim.switch")
        st.mix = st.mix + (want - st.mix) * k
        if math.abs(want - st.mix) < 0.02 then st.mix = want end
        st.part = (st.part or 0) + (wantPart - (st.part or 0)) * k
        if math.abs(wantPart - st.part) < 0.02 then st.part = wantPart end
        st.ms = nowMs
        local pa = c.locked and 0.35 or 1
        st.base = T.mixInto(st.base or {}, T.color.tileEdge, T.color.accent, st.mix)
        local base = st.base
        if st.part > 0 then
            st.basePart = T.mixInto(st.basePart or {}, base, T.color.cell, st.part)
            base = st.basePart
        end
        local rp = self.rowPress
        local pressed = rp and rp.container == c.container

        -- (from the row's ready list while nothing on it moves - no item held over
        -- it, the chosen frame not sliding to it, its plate and number settled, its
        -- name not sliding, not just clicked; the key is all the row shows. The
        -- inventory's FPS, stage 2 - the author, 2026-10-29)
        local L
        if not dragOver and not sliding and not pressed and st.mix == want and st.part == wantPart
                and T.measure(T.fontText, c.name) <= nameW then
            local rolling
            if st.text ~= countText then
                rolling = st.text ~= nil and st.text ~= "" and countText ~= "" and T.anim(0, "anim.roll") < 1
            else
                rolling = countText ~= "" and st.old ~= nil and st.old ~= ""
                    and T.anim((nowMs - (st.rollMs or 0)) / 180, "anim.roll") < 1
            end
            if not rolling then
                L = lists[i]
                if not L then
                    L = T.newList()
                    lists[i] = L
                end
                local flags = (active and 1 or 0) + (hover and 2 or 0) + (c.locked and 4 or 0) + (seen and 8 or 0)
                    + (zero and 16 or 0) + (partial and 32 or 0) + (plateOff and 64 or 0)
                if T.listDraw(self, L, c, y, flags, countText, c.name, c.icon or false, m, listW) then L = false end
            end
        end
        if L ~= false then
            T.rect(self, r[1], r[2], r[3], r[4], active and T.color.header or T.color.cell, T.bgAlpha())
            if hover then self:drawRect(r[1], r[2], r[3], r[4], 0.05, 1, 1, 1) end
            local selectedFrame = active and not sliding
            T.tileFrame(self, r[1], r[2], r[3], r[4], selectedFrame and T.color.accent or T.color.border,
                1, ROW_FRAME)
            -- an item held over the row: it can be dropped on it, into that container
            -- (green: it may go there, red: it may not)
            if dragOver then
                local dc = (KnoxDrag.canDropInto(c.container, player) and not KnoxDrag.tooFarFor(player, c.container)) and T.color.ok or T.color.bad
                self:drawRect(r[1], r[2], r[3], r[4], 0.18, dc.r, dc.g, dc.b)
                T.tileFrame(self, r[1], r[2], r[3], r[4], dc, 1, ROW_FRAME)
            end
            -- the picture sits on a small framed plate of its own, like an item on
            -- its tile (bare on the row it looked lost); sand frame on the chosen one
            local fp = 3
            T.rect(self, ix - fp, iy - fp, iconS + fp * 2, iconS + fp * 2, T.color.header)
            T.tileFrame(self, ix - fp, iy - fp, iconS + fp * 2, iconS + fp * 2, active and T.color.accent or T.color.tileEdge,
                c.locked and 0.4 or 1, ROW_FRAME)
            if c.icon then
                -- the game's container pictures are small pixel art: stretched or
                -- squeezed to an odd size they blur. Drawn at their own size or a
                -- whole number of times it, centred in the icon's place
                local tw, th = c.icon:getWidth(), c.icon:getHeight()
                local side = math.max(tw, th)
                if side > 0 and side <= iconS then
                    local n = math.max(1, math.floor(iconS / side))
                    self:drawTextureScaled(c.icon, ix + math.floor((iconS - tw * n) / 2), iy + math.floor((iconS - th * n) / 2),
                        tw * n, th * n, c.locked and 0.4 or 1, 1, 1, 1)
                else
                    self:drawTextureScaledAspect(c.icon, ix, iy, iconS, iconS, c.locked and 0.4 or 1, 1, 1, 1)
                end
            end
            -- (a long name is not cut with a dot: it slides to show its end and back -
            -- the author, 2026-10-21: «Водительское сидень.»)
            self.nameSt = self.nameSt or {}
            local nst = self.nameSt[c.container]
            if not nst then
                nst = {}
                self.nameSt[c.container] = nst
            end
            T.marquee(self, nst, c.name, nameX, ty, nameW, nameC, T.fontText, 1, listBox)
            -- a plate with the number in the heavier caps font: sand with black
            -- when looked into, plain grey when not yet; centred by its pixels
            T.rect(self, boxX, ty - 2, boxW, boxH, base, pa)
            if st.part > 0 then
                -- half searched: a sand frame and a sand number on the dark plate
                local a = T.color.accent
                T.tileFrame(self, boxX, ty - 2, boxW, boxH, a, st.part * pa, 3)
                T.rollNumber(self, st, countText, boxX, ty - 2, boxW, boxH, a.r, a.g, a.b, st.part, cf)
            else
                T.rollNumber(self, st, countText, boxX, ty - 2, boxW, boxH, 0.08, 0.08, 0.08, st.mix, cf)
            end
            if zero then
                local dc = T.color.dim
                T.inkCentre(self, "0", boxX, ty - 2, boxW, boxH, dc.r, dc.g, dc.b, 1 - st.mix, cf)   -- (by its pixels, as the plates' numbers)
            end
            -- (just clicked: the row dips for a moment)
            if pressed then
                local pt = T.anim((nowMs - rp.ms) / 130, "anim.switch")
                if pt < 1 then
                    self:drawRect(r[1] + 2, r[2] + 2, r[3] - 4, r[4] - 4, 0.22 * (1 - pt), 0, 0, 0)
                else
                    self.rowPress = nil
                end
            end
            if L then T.listEnd(L) end
        end

        if quickTargets and quickTargets[c.container] and not c.locked then
            T.target(self, r[1], r[2], r[3], r[4], T.color.ok, 1, ROW_FRAME)
        end
        y = y + m.rowH + m.gap
    end
    for i = #self.containers + 1, #hitRows do hitRows[i] = nil end
    -- the chosen row's frame on its way from the row chosen before
    if self.selRow and self.selFrom then
        local r = self.selRow
        local targetY = r[2] + self.listScroll
        self.selDrawY = math.floor(self.selFrom + (targetY - self.selFrom) * slide + 0.5)
        T.tileFrame(self, r[1], self.selDrawY - self.listScroll, r[3], r[4], T.color.accent, 1, ROW_FRAME)
    else
        self.selDrawY = nil
    end
    self.selRow = nil
    -- The rows move, not the panel: only the remaining height can fade at the bottom (author, 2026-12-29).
    if total > listH or (self.fadeBottom or 0) > 0.01 then
        local dt = math.min(100, nowMs - (self.fadeMs or nowMs))
        T.edgeFades(self, total - self.listScroll, 0, listW, dt)
    end
    self.fadeMs = nowMs
    self:clearStencilRect()

    -- header of the chosen container
    local gx = m.gridX
    local H = self:headerLayout()
    local hx = H.x
    if total > listH then
        local barX = listW + (hx - listW - LIST_BAR_W) / 2
        local barH = math.max(T.cell, math.floor(listH * listH / total))
        local barY = math.floor(self.listScroll / (total - listH) * (listH - barH))
        local c = T.color.tileEdge
        self:drawRect(barX, barY, LIST_BAR_W, barH, 1, c.r, c.g, c.b)
    end
    self.header = H
    if self.view then
        local offset = self:gridOffset()
        if self.view:getX() ~= offset then self.view:setX(offset) end
    end
    self.iconHint, self.headerEdge = nil, nil
    if self.area:getY() ~= H.h then self.area:setY(H.h) end
    if self.area:getHeight() ~= self:getHeight() - H.h then self.area:setHeight(self:getHeight() - H.h) end
    T.rect(self, hx, 0, H.w, H.h, T.color.header, T.bgAlpha())
    -- between two containers: an empty grid going from the size of the last
    -- one to the size of this one; then the real grid
    local morph = self.morph
    if morph and self.view then
        local t = T.anim((getTimestampMs() - morph.ms) / 150, "anim.switch")
        if t >= 1 then
            self.morph = nil
            self.view:setVisible(true)
        else
            self.view:setVisible(false)
            local e = 1 - (1 - t) * (1 - t)
            local cs = T.cell
            local gw = math.floor(morph.w + (self.view:getWidth() - morph.w) * e + 0.5)
            local gh = math.min(math.floor(morph.h + (self.view:getHeight() - morph.h) * e + 0.5), self:getHeight() - H.h)
            local shape = self.view.layout and self.view.layout.shape
            if shape then
                -- into a bag with compartments: the plate gives way to them as it
                -- takes their size (not a plain grid that snaps into them at the end)
                T.rect(self, gx, H.h, gw, gh, T.color.cell, T.gridAlpha() * (1 - e))
                KnoxGridView.drawShape(self, gx + self:gridOffset(), H.h, shape, cs, gh, e)
            else
                KnoxGridView.drawRectGrid(self, gx, H.h, gw - 1, gh - 1, cs, 1)
            end
            -- the last container's things, fading out where they lay
            local fade = (1 - t) * (1 - t)
            for _, o in ipairs(morph.gone or {}) do
                local tx, ty = gx + o.x, H.h + o.y
                local pw, ph = o.w, o.h
                if o.searchPlate and ty + ph <= self:getHeight() then
                    KnoxSearch.drawCurrent(self, tx, ty, pw, ph, o.frac or 0, o.a * fade, 3)
                elseif ty + ph <= self:getHeight() then
                    local a = o.a * fade
                    T.tileFill(self, tx, ty, pw, ph, o.level, T.category[T.categoryOf(o.item)], a)
                    T.tileFrame(self, tx, ty, pw, ph, T.color.tileFrame, a)
                    local side = math.floor(math.min(pw, ph) * 0.85)
                    local ix, iy = tx + math.floor((pw - side) / 2), ty + math.floor((ph - side) / 2)
                    if o.broken then
                        T.brokenIcon(self, o.item, ix, iy, side, a)
                    else
                        ISInventoryItem.renderItemIcon(self, o.item, ix, iy, a, side, side)
                    end
                end
            end
        end
    end
    -- an item held over the header: dropped there it goes into this container
    if self.selected and KnoxDrag.isActive() and over and inRect(mx, my, {hx, 0, H.w, H.h}) then
        local dc = (KnoxDrag.canDropInto(self.selected, player) and not KnoxDrag.tooFarFor(player, self.selected)) and T.color.ok or T.color.bad
        self:drawRect(hx, 0, H.w, H.h, 0.18, dc.r, dc.g, dc.b)
        self.headerEdge, self.headerEdgeAlpha = dc, 1
    end
    -- a container that is a thing to carry (a bag lying around): under the
    -- mouse its header gets a faint sand frame - it can be taken by it
    if self.selected and not KnoxDrag.isActive() and over and inRect(mx, my, {hx, 0, H.w, H.h})
            and KnoxLootPanel.takeable(self.selected, player) then
        local onButton = false
        for _, b in ipairs(H.buttons) do
            if inRect(mx, my, b.rect) then onButton = true end
        end
        if not onButton then self.headerEdge, self.headerEdgeAlpha = T.color.accent, 0.55 end
    end
    if self.view and self.selected then
        local name = ""
        for _, c in ipairs(self.containers) do
            if c.container == self.selected then name = c.name end
        end
        local ty = math.floor((m.headerH - ft) / 2)
        local infoW = T.measure(T.fontText, H.info)
        T.textRight(self, H.info, H.textRight, ty, H.bad and T.color.bad or T.color.dim, T.fontText)
        self.headSt = self.headSt or {}
        T.marquee(self, self.headSt, T.upper(name), hx + 6, math.floor((m.headerH - T.fontH(T.fontCaps)) / 2), H.textRight - infoW - pad - hx - 6, T.color.text, T.fontCaps)
        -- The fixed Sort / Compact / Take buttons alone took 61 us per
        -- frame. Keep animated presses, hints, the eye and world actions
        -- live. A new set of rectangles invalidates the list (2026-12-30).
        local bp = self.btnPress
        if bp and nowMs - bp.ms >= 120 and not isMouseButtonDown(0) then
            self.btnPress, bp = nil, nil
        end
        local buttons
        if not (bp or H.actions or H.eye or self.morph or (over and mx >= H.textRight and my >= 0 and my < H.h)) then
            buttons = headerLists[self.playerNum]
            if not buttons then
                buttons = T.newList()
                headerLists[self.playerNum] = buttons
            end
            if T.listDraw(self, buttons, H.buttons) then return end
        end
        for _, b in ipairs(H.buttons) do
            local hover = over and inRect(mx, my, b.rect)
            -- a switch that is on: a lit green plate with a dark picture
            local lit = b.action and b.action.on
            -- pressed: the plate sinks a pixel into its frame, darker, for as
            -- long as the button is held and a moment after a quick click
            local down = bp ~= nil and bp.title == b.title
                and ((hover and isMouseButtonDown(0)) or T.anim((getTimestampMs() - bp.ms) / 120) < 1)
            local br = b.rect
            if down then br = {b.rect[1] + 1, b.rect[2] + 1, b.rect[3] - 2, b.rect[4] - 2} end
            local framePx = down and 1 or HEADER_BUTTON_FRAME
            HEADER_BUTTON_STYLE.hover, HEADER_BUTTON_STYLE.framePx = hover, framePx
            T.button(self, br, "", HEADER_BUTTON_STYLE)
            if lit then
                T.rect(self, br[1], br[2], br[3], br[4], T.color.good)
                T.tileFrame(self, br[1], br[2], br[3], br[4], hover and T.color.bright or T.color.good, 1, framePx)
            end
            if down then
                self:drawRect(br[1], br[2], br[3], br[4], 0.3, 0, 0, 0)
                T.tileFrame(self, b.rect[1], b.rect[2], b.rect[3], b.rect[4], T.color.accent, 1, HEADER_BUTTON_FRAME)
            end
            -- (the object's own actions in green, as the game marks them)
            local c = hover and T.color.accent or (b.action and T.color.good or T.color.text)
            if lit then c = LIT_ICON end
            drawIcon(self, down and {b.rect[1], b.rect[2] + 1, b.rect[3], b.rect[4]} or b.rect, b.icon, c)
            if hover then self.iconHint = b end
        end
        if buttons then T.listEnd(buttons) end
    end
end

--- Label above a header button (the author, 2026-12-25).
function KnoxLootPanel.drawHeaderHint(ui, title, left, bx, by, bw)
    local f = T.fontCaps
    title = T.upper(title)
    local w = T.measure(f, title) + 16
    local h = T.fontH(f) + 8
    local x, y = math.max(left, bx + bw - w), by - h - 4
    T.rect(ui, x, y, w, h, T.color.window)
    T.tileFrame(ui, x, y, w, h, T.color.accent, 1, 3)
    local c = T.color.text
    T.inkCentre(ui, title, x, y, w, h, c.r, c.g, c.b, 1, f)
end

--- Over the grid: the header frame and the name of the button under the mouse.
function KnoxLootPanel:render()
    local H = self.header
    if H and self.headerEdge then
        T.tileFrame(self, H.x, 0, H.w, H.h, self.headerEdge, self.headerEdgeAlpha, 3)
    end
    local b = self.iconHint
    if not b then return end
    KnoxLootPanel.drawHeaderHint(self, b.title, H.x, b.rect[1], b.rect[2], b.rect[3])
end
function KnoxLootPanel:onMouseWheel(del)
    -- over the list of containers or the chosen one's header: the wheel goes to
    -- the next or the previous container (as over the game's own loot window),
    -- skipping locked ones, and the list follows so the chosen row stays in view
    local m = self.m
    if self:getMouseX() < (self.listBox and self.listBox[3] or m.listW) or self:getMouseY() < m.headerH then
        local n = #self.containers
        if n == 0 then return true end
        local at = 0
        for i, c in ipairs(self.containers) do
            if c.container == self.selected then at = i end
        end
        local dir = del > 0 and 1 or -1
        local i = at
        for _ = 1, n do
            i = i + dir
            if i < 1 or i > n then break end              -- (stops at the ends, doesn't wrap)
            if not self.containers[i].locked then
                self:select(self.containers[i].container, true)
                local top = (i - 1) * (m.rowH + m.gap)
                local scroll = self.listScroll or 0
                local target = math.max(top + m.rowH - self:getHeight(), math.min(top, scroll))
                if target ~= scroll then
                    self.listFrom, self.listTarget = scroll, target
                end
                break
            end
        end
        return true
    end
    return false
end

-- Taking a container itself: a bag, a backpack, a garbage bag lying around is
-- a thing that can be carried - its header (or its row in the list) is
-- dragged like a tile, to a grid of the character's, a slot on the body, a
-- hand. Furniture, a corpse, a car's trunk are not things: they don't move.
local DRAG_START_PX = 5

--- The item a surroundings container is, if it can be picked up; else nil.
function KnoxLootPanel.takeable(container, player)
    if not container or container:getType() == "floor" or container:getVehiclePart() then return nil end
    local item = container:getContainingItem()
    if not item or not instanceof(item, "InventoryContainer") then return nil end
    local holder = item:getContainer()
    if not holder or (player and holder:isInCharacterInventory(player)) then return nil end
    return item
end

--- Take the container's item in hand, as a tile from nowhere in particular
--- (it lies in the world: the move picks it up from where it is).
function KnoxLootPanel:dragContainer(item, p)
    local w, h = KnoxFootprint.get(item)
    KnoxDrag.start({item = item, items = {item}, w = w, h = h, r = 0, fromWorld = true}, nil,
        math.floor((w - 1) / 2), math.floor((h - 1) / 2))
end

function KnoxLootPanel:onMouseMove(dx, dy)
    local p = self.grab
    if not p or KnoxDrag.isActive() then return end
    if not isMouseButtonDown(0) then
        self.grab = nil
        return
    end
    if math.abs(getMouseX() - p.x) + math.abs(getMouseY() - p.y) < DRAG_START_PX then return end
    self.grab = nil
    -- (still there, still not carried: the press was a moment ago)
    if KnoxLootPanel.takeable(p.container, self:player()) == p.item then self:dragContainer(p.item, p) end
end

function KnoxLootPanel:onMouseMoveOutside(dx, dy)
    self:onMouseMove(dx, dy)
end

function KnoxLootPanel:onMouseUpOutside(x, y)
    self.grab = nil
end

--- An item let go over a container's name - a row of the list or the chosen
--- one's header - goes into that container.
function KnoxLootPanel:onMouseUp(x, y)
    self.grab = nil
    if not KnoxDrag.isActive() then return true end
    local target
    for _, rr in ipairs(self.rowRects or {}) do
        if inRect(x, y, rr.rect) and y >= 0 and y < self:getHeight() and not rr.entry.locked then
            target = rr.entry.container
        end
    end
    local H = self.header
    if not target and H and self.selected and inRect(x, y, {H.x, 0, H.w, H.h}) then target = self.selected end
    if target then
        KnoxDrag.dropInto(target, self:player())
    else
        KnoxDrag.cancel()
    end
    for _, v in ipairs(KnoxActions.allViews()) do v:markDirty() end
    return true
end

function KnoxLootPanel:onMouseDown(x, y)
    for _, rr in ipairs(self.rowRects or {}) do
        if inRect(x, y, rr.rect) and y >= 0 and y < self:getHeight() then
            if not rr.entry.locked then
                self.rowPress = {container = rr.entry.container, ms = getTimestampMs()}
                self:select(rr.entry.container, true)
                self:grabAt(rr.entry.container)
            end
            return true
        end
    end
    if self.view then
        for _, b in ipairs(self.header and self.header.buttons or {}) do
            if inRect(x, y, b.rect) then
                self.btnPress = {title = b.title, ms = getTimestampMs()}
                self:actionsChanged()
                if b.id == "take" then
                    KnoxActions.takeAll(self.view, self:player())
                elseif b.id == "sort" then
                    KnoxActions.sort(self.view)
                elseif b.id == "compact" then
                    KnoxOrder.compact(self.view)
                elseif b.id == "ghosts" then
                    KnoxOrder.toggleGhosts()
                else
                    getSoundManager():playUISound("UIActivateButton")
                    -- next frame: the click brings the Knox screen to the top after
                    -- this, over the window the action opens ("Remove all?")
                    self.queuedAction = b.action
                end
                return true
            end
        end
        -- the header itself (not a button): the container may be taken by it
        local H = self.header
        if H and inRect(x, y, {H.x, 0, H.w, H.h}) then
            self:grabAt(self.selected)
            return true
        end
    end
    if self.parent and self.parent.startSelectionBand then self.parent:startSelectionBand() end
    return true
end

--- Right click on the chosen container's header: Sort, its rule, the layout (KnoxOrder).
function KnoxLootPanel:onRightMouseUp(x, y)
    if KnoxDrag.isActive() then return true end
    local H = self.header
    if self.view and H and self.selected and inRect(x, y, {H.x, 0, H.w, H.h}) then
        local menu = ISContextMenu.get(self:player():getPlayerNum(), self:getAbsoluteX() + x, self:getAbsoluteY() + y)
        KnoxOrder.addMenu(menu, self.view)
    end
    return true
end

--- A press on a container's name: if it is a thing to carry, a drag may start (see onMouseMove).
function KnoxLootPanel:grabAt(container)
    local item = KnoxLootPanel.takeable(container, self:player())
    self.grab = item and {container = container, item = item, x = getMouseX(), y = getMouseY()} or nil
end
