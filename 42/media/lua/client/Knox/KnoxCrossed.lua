-- Project Crossed 0.1.30 and CrossedMPFix 4.6.1 (author, 2026-12-27).
-- Read their flags, never clear them or apply infection. MP checks a different
-- blood threshold and only Clothing. Neither the name nor blood alone is a tag.
require "Knox/KnoxTheme"

KnoxCrossed = KnoxCrossed or {}
local X = KnoxCrossed
X.color = {r=0.48, g=0.115, b=0.095, lo={r=0.185, g=0.065, b=0.065}, hi={r=0.52, g=0.11, b=0.095}}
X.revision = X.revision or 0

local function enabled()
    local vars = SandboxVars and SandboxVars.Crossed
    if vars and vars.InfectionClothingEnabled == false then return false end
    local cfg = rawget(_G, "CrossedInfectionConfig")
    return X.mp or not cfg or cfg.enabled ~= false
end

local function candidate(item)
    return instanceof(item, "Clothing") or (not X.mp and instanceof(item, "InventoryContainer"))
end

local function blood(item)
    if not item.hasModData or not item:hasModData() then return nil end
    local md = item:getModData()
    if X.mp then
        if md.CrossedContaminated or md.CrossedCorpseBlood then return item:getBloodlevel() or 0 end
    elseif md.CrossedCorpseBlood then
        local parts = item:getBloodClothingType()
        if parts and not parts:isEmpty() then return item:getBloodLevel() end
    end
    return nil
end

local function marked(item)
    return X.active and (blood(item) or 0) > X.limit or false
end

function X.risk(item)
    return X.active and item and candidate(item) and marked(item) or false
end

-- A quiet tile can live in a Java display list through a whole wash. Recheck
-- only drawn clothing / bags, even if the same item was cleaned in place.
function X.refresh(view, layout)
    if view.crossRevision == X.revision and view.crossLayout == layout then return end
    view.crossRevision, view.crossLayout = X.revision, layout
    for _, e in ipairs(layout.placed) do
        local d = e.draw
        if d and d.crossWatch then
            local unsafe = marked(e.item)
            if unsafe ~= d.crossed then
                d.crossed = unsafe
                if view.tileRun then view.tileRun.ok = false end
            end
        end
    end
end

-- Author, 2026-12-29: the loot panel also watches clean clothing. nil
-- means the item can never acquire this mark in the current game mode.
function X.tileRisk(item)
    if candidate(item) then return marked(item) end
end

function X.tile(d, item)
    local risk = X.tileRisk(item)
    if risk ~= nil then
        d.crossWatch = true
        d.crossed = risk
    end
end

-- The two approved raster sizes keep the narrow ends of the brush strokes.
local small, large
function X.draw(ui, x, y, size, alpha)
    if size <= 28 then
        small = small or getTexture("media/ui/knox_crossed_22.png")
        if small then ui:drawTextureScaledAspect(small, x, y, size, size, alpha, 1, 1, 1) end
    else
        large = large or getTexture("media/ui/knox_crossed_44.png")
        if large then ui:drawTextureScaledAspect(large, x, y, size, size, alpha, 1, 1, 1) end
    end
end

-- The client log is deliberately local. A move requested in Knox, the actual
-- container and a worn slot are separate observations. Crossed reports a route,
-- never a culprit item ID, so keep all candidates rather than guessing one.
local states, deferred = {}, false
local function state(p)
    local n = p:getPlayerNum()
    local s = states[n]
    if not s or s.player ~= p then
        s = {player=p, worn={}, moves={}}
        states[n] = s
    end
    return s
end

local function log(p, text)
    print("[Knox/Crossed] " .. X.mode .. " p=" .. p:getPlayerNum() .. " hour="
        .. tostring(getGameTime():getWorldAgeHours()) .. " " .. text)
end

local function describe(p, item)
    local c = item:getContainer()
    local where = c and (c == p:getInventory() and "inventory" or c:getType()) or "none"
    local level = blood(item)
    return item:getFullType() .. " id=" .. tostring(item:getID()) .. " container=" .. tostring(where)
        .. " worn=" .. tostring(p:getWornItems():contains(item))
        .. " hands=" .. tostring(p:getPrimaryHandItem() == item or p:getSecondaryHandItem() == item)
        .. " taggedBlood=" .. tostring(level) .. " risk=" .. tostring(X.active and (level or 0) > X.limit)
end

function X.request(p, items, target)
    if not p or not p:isLocalPlayer() then return end
    for _, item in ipairs(items) do
        if X.risk(item) then
            local dest = target and (target.id or target.kind) or "unequip"
            log(p, "request=" .. tostring(dest) .. " " .. describe(p, item))
            state(p).moves[item] = {from=item:getContainer(), dest=target and target.container,
                untilMs=getTimestampMs()+60000}
        end
    end
end

local function moves(s)
    for it, move in pairs(s.moves) do
        local now = it:getContainer()
        -- MP may replace the object during a container sync.
        local fresh = move.dest and move.dest ~= move.from and move.dest:getItemWithID(it:getID())
        if fresh or (now and now ~= move.from) then
            log(s.player, "container-changed " .. describe(s.player, fresh or it))
            s.moves[it] = nil
        elseif getTimestampMs() >= move.untilMs or not KnoxGrid.pending[it] then
            s.moves[it] = nil
        end
    end
end

local function observe(p, info)
    local s = state(p)
    local inf = info or p:getModData().CrossedInfection
    local report = inf and (info or inf.active) and (s.hour ~= inf.startHour or s.source ~= inf.source)
    if report then
        s.hour, s.source = inf.startHour, inf.source
        log(p, "infection source=" .. tostring(inf.source) .. " face=" .. tostring(inf.facePart)
            .. " start=" .. tostring(inf.startHour) .. " durationMin=" .. tostring(inf.durationMinutes))
    end
    local worn, count = p:getWornItems(), 0
    for i = 0, worn:size() - 1 do
        local wi = worn:get(i)
        local it = wi:getItem()
        if X.risk(it) then
            count = count + 1
            if report or not s.worn[it] then
                log(p, "worn slot=" .. tostring(wi:getLocation()) .. " " .. describe(p, it))
            end
            s.worn[it] = true
        end
    end
    for it in pairs(s.worn) do
        if not worn:contains(it) or not X.risk(it) then
            log(p, "left-marked-worn-set " .. describe(p, it))
            s.worn[it] = nil
        end
    end
    if report then log(p, "worn-candidates=" .. count) end
end

local function clothing(p)
    if not X.mode or not p or not instanceof(p, "IsoPlayer") or not p:isLocalPlayer() then return end
    observe(p)
    -- B42 can raise OnClothingUpdated before the action commits its slot.
    state(p).again, deferred = true, true
end

local function server(module, command, args)
    if not X.mp or module ~= "CrossedMPFix" or command ~= "crossedInfected" or not args then return end
    local p = getSpecificPlayer(0)
    if p then observe(p, args) end
end

local ticks = 0
local function tick()
    ticks = ticks + 1
    if deferred then
        deferred = false
        for _, s in pairs(states) do
            if s.again then
                s.again = false
                observe(s.player)
            end
        end
    end
    if ticks % 15 ~= 0 then return end
    X.active = enabled()
    X.revision = X.revision + 1
    for i = 0, getNumActivePlayers() - 1 do
        local p = getSpecificPlayer(i)
        if p then
            local s = state(p)
            moves(s)
            local inf = p:getModData().CrossedInfection
            if inf and inf.active and (s.hour ~= inf.startHour or s.source ~= inf.source) then observe(p) end
        end
    end
end

local function activate()
    X.mode, X.active, X.mp = nil, false, false
    local mods = getActivatedMods and getActivatedMods()
    if not mods or not (KnoxTheme.on("inventory") or KnoxTheme.on("tooltips")) then return end
    if isClient() then
        if not (mods:contains("CrossedMPFix") or mods:contains("\\CrossedMPFix")) then return end
        X.mp = true
    elseif not (mods:contains("Crossed") or mods:contains("\\Crossed")) then
        return
    end
    X.mode = X.mp and "MP" or "SP"
    X.limit = X.mp and 5 or 0
    X.active = enabled()
    X.revision = X.revision + 1
    for i = 0, getNumActivePlayers() - 1 do
        local p = getSpecificPlayer(i)
        if p then observe(p) end
    end
end

function X.knoxHotReload()
    activate()
    if not X.mode then
        Events.OnTick.Remove(tick)
        Events.OnClothingUpdated.Remove(clothing)
        Events.OnServerCommand.Remove(server)
    end
end

Events.OnTick.Add(tick)
KnoxTheme.offInGame(Events.OnTick, tick, "inventory", "tooltips")
Events.OnGameStart.Add(X.knoxHotReload)
Events.OnClothingUpdated.Add(clothing)
Events.OnServerCommand.Add(server)
return X
