-- Magazines, rounds and guns (the author, 2026-10-30; the mockup
-- .claude/mockups/magazine_v2.html): the mouse on one of them lights up green, in
-- the grids, what fits it - a magazine: its rounds, their boxes and the guns it goes
-- in; a gun: its magazines (rounds and boxes when it takes them itself) and the
-- parts that go on it; rounds or a box: the magazines and guns they go in; a part:
-- the guns it goes on. A magazine or a gun also gets the battery panel's kin
-- (KnoxSlotPicker.wantLoad): what is in it, then what may go in - loading,
-- unloading, a magazine in, out or swapped, the gun racked - all by the game's own
-- actions, as its menus do them (a magazine is loaded in the main inventory; a
-- magazine goes in and out with the gun in hand - the game's menu takes it in hand,
-- and so it stays: the author's answer).
--
-- What fits what is read once, the first time a thing is hovered: the game keeps a
-- gun's magazine and its box of rounds, and a part's guns, only on the item, so one
-- of each kind is made and read (instanceItem; KnoxPerf "load: index").

require "Knox/KnoxTheme"
require "Knox/KnoxSlotPicker"
require "TimedActions/ISLoadBulletsInMagazine"

KnoxLoad = KnoxLoad or {}
local L = KnoxLoad
local T = KnoxTheme

local HOVER_MS = 120     -- (not for a mouse just passing over the grid: as a stack's kinds)
local GRACE_MS = 220     -- the mouse on its way from the thing to its panel
local REFRESH_MS = 500   -- what fits and what may go in, looked for again (containers change)
L.SHELLS = "Base.ShotgunShells"
-- the game's recipes that open a box of rounds (recipes_ammunition.txt)
local OPEN_BOX = {"OpenBoxOfBullets50", "OpenBoxOfBullets20", "OpenBoxOfShotgunShells"}

local EMPTY = {}
L.lit = EMPTY        -- item -> true: what fits the thing under the mouse (green in the grids)
L.picking = false    -- the mouse on a cell of the panel: the grids point at that one only (sand)
-- (the author, 2026-10-30: "появляются слишком резко" - they fade in and out)
L.shown = EMPTY      -- what the grids draw green: L.lit, or the last of it while it fades out
L.litA = 0           -- how strongly (0..1)
local FADE_MS = 200

--- Is the quick items' key held (Shift by default)?
function L.held()
    return KnoxControls ~= nil and KnoxControls.isHeld("quickItems")
end

-- The quick items' key switches (the author, 2026-10-30): the tooltip by default;
-- pressed over a thing with a panel - its panel; pressed again - the tooltip back.
L.panelFor = nil   -- the thing the key asked the panel for
L.opened = false   -- the thing whose magazine panel is up (L.sync)
local keyWas, keyMs, keyHit = false, -1, false
local KEY_GAP_MS = 250   -- not asked this long: the mouse has only just come onto a thing
--- Was the key pressed down just now? (the same answer to every caller in a frame)
function L.keyHit()
    local now = getTimestampMs()
    if now ~= keyMs then
        local down = L.held()
        -- (a key already held as the mouse comes onto the thing is no press over it: Shift+click
        -- along a row, a run past the hotbar - QA, 2026-11-04; the author 2026-10-30: "pressed over it")
        keyHit = down and not keyWas and now - keyMs < KEY_GAP_MS
        keyMs = now
        keyWas = down
    end
    return keyHit
end

-- What fits what -------------------------------------------------------------------

local idx = nil
local fitCache = {}
local indexing, staleAmmo = false, false

-- Gunworks packs can register more rounds after the first hover. Drop
-- old samples but never clear the table underneath an item constructor
-- or a panel being built (author's audit, 2026-12-30).
function L.invalidateAmmo()
    if not idx or staleAmmo then return end
    staleAmmo = true
    fitCache = {}
    if not indexing then idx.sample = {} end
end

local function none(s)
    if s == nil or s == "" then return nil end
    return s
end

local function ammoEntry(key)
    local a = idx.ammo[key]
    if not a then
        a = {mags = {}, guns = {}, boxes = {}}
        idx.ammo[key] = a
    end
    return a
end

--- One of each gun, magazine and part made and read (once; the samples kept for
--- the panel's pictures).
local function buildIndex()
    local Pf = KnoxPerf
    local pt = Pf and Pf.detail and Pf.now()
    idx = {gun = {}, mag = {}, part = {}, ammo = {}, box = {}, sample = {}, anyPart = {}}
    local openers = {}   -- item type -> the recipe its double click runs
    local all = getScriptManager():getAllItems()
    for i = 0, all:size() - 1 do
        local s = all:get(i)
        pcall(function()
            local ft = s:getFullName()
            openers[ft] = s:getDoubleClickRecipe()
            if s:isRanged() then
                local it = instanceItem(ft)
                local at = it and instanceof(it, "HandWeapon") and it:getAmmoType()
                if at then
                    local g = {mag = none(it:getMagazineType()), ammo = at:getItemKey(), box = none(it:getAmmoBox())}
                    idx.gun[ft] = g
                    local a = ammoEntry(g.ammo)
                    a.guns[ft] = true
                    if g.box then
                        a.boxes[g.box] = true
                        idx.box[g.box] = g.ammo
                    end
                end
            elseif tostring(s:getItemType()) == "base:weaponpart" then
                local it = instanceItem(ft)
                if it and instanceof(it, "WeaponPart") then
                    local on = {}
                    local list = it:getMountOn()
                    local n = list and list:size() or 0
                    for k = 0, n - 1 do on[list:get(k)] = true end
                    idx.part[ft] = {type = it:getPartType(), on = n > 0 and on or false}
                    if n == 0 then idx.anyPart[ft] = true end
                    -- (a part that holds rounds is a magazine too: Escape From Zomboid's are
                    -- parts of the Clip place, with rounds of their own, and got no panel;
                    -- the author 2026-11-06. It stays a part: that is how a gun finds all
                    -- the sizes it takes.)
                    local at = s:getAmmoType() or it:getAmmoType()
                    if at and (it:getMaxAmmo() or 0) > 0 then
                        idx.mag[ft] = {ammo = at:getItemKey(), guns = on}
                        idx.sample[ft] = it
                    end
                end
            elseif s:getAmmoType() then
                local it = instanceItem(ft)
                if it and not instanceof(it, "HandWeapon") and (it:getMaxAmmo() or 0) > 0 then
                    idx.mag[ft] = {ammo = s:getAmmoType():getItemKey(), guns = {}}
                    idx.sample[ft] = it
                end
            end
        end)
    end
    for gft, g in pairs(idx.gun) do
        local m = g.mag and idx.mag[g.mag]
        if m then m.guns[gft] = true end
    end
    for mft, m in pairs(idx.mag) do ammoEntry(m.ammo).mags[mft] = true end
    -- (a Gunworks family: all its rounds go in, the thing's own first - the author 2026-11-06)
    local function family(ft, own)
        local rounds = KnoxCompat and KnoxCompat.roundsOfType(ft)
        if not rounds then return nil end
        local list = {own}
        for _, key in ipairs(rounds) do
            if key ~= own then table.insert(list, key) end
        end
        return list
    end
    for mft, m in pairs(idx.mag) do
        m.rounds = family(mft, m.ammo)
        for _, key in ipairs(m.rounds or EMPTY) do ammoEntry(key).mags[mft] = true end
    end
    for gft, g in pairs(idx.gun) do
        g.rounds = family(gft, g.ammo)
        for _, key in ipairs(g.rounds or EMPTY) do ammoEntry(key).guns[gft] = true end
    end
    -- (a box no gun names, as a pack's boxes of its other rounds: its opening recipe says what
    -- comes out, if only one thing does - the author 2026-11-06)
    for ft, name in pairs(openers) do
        if not idx.box[ft] then
            pcall(function()
                local recipe = getScriptManager():getCraftRecipe(name)
                local outs = recipe and recipe:getOutputs()
                local made = outs and outs:size() == 1 and outs:get(0):getPossibleResultItems()
                if made and made:size() == 1 then
                    local key = made:get(0):getFullName()
                    if idx.ammo[key] then
                        idx.ammo[key].boxes[ft] = true
                        idx.box[ft] = key
                    end
                end
            end)
        end
    end
    if pt then Pf.part("load: index", pt) end
end

function L.index()
    if indexing or (idx and not staleAmmo) then return idx end
    indexing, staleAmmo = true, false
    local ok, err = pcall(buildIndex)
    indexing = false
    if not ok then
        idx, fitCache = nil, {}
        error(err, 0)
    end
    return idx
end

--- The box types of the rounds this gun takes; with no gun, all there are.
function L.boxTypes(gun)
    local x = L.index()
    local out, seen = {}, {}
    local function add(key)
        local a = x.ammo[key]
        for b in pairs(a and a.boxes or EMPTY) do
            if not seen[b] then
                seen[b] = true
                table.insert(out, b)
            end
        end
    end
    if not gun then
        for b in pairs(x.box) do table.insert(out, b) end
        return out
    end
    local g = x.gun[gun:getFullType()]
    if not g then return out end
    add(g.ammo)
    for _, key in ipairs(g.rounds or EMPTY) do add(key) end
    local m = g.mag and x.mag[g.mag]
    for _, key in ipairs(m and m.rounds or EMPTY) do add(key) end
    return out
end

--- What the item is here: "gun", "mag", "ammo", "box", "part", or nil.
function L.kindOf(ft)
    local x = L.index()
    if x.gun[ft] then return "gun" end
    if x.mag[ft] then return "mag" end
    if x.ammo[ft] then return "ammo" end
    if x.box[ft] then return "box" end
    if x.part[ft] then return "part" end
    return nil
end

-- a flashlight, a radio on batteries (as KnoxGridView.batteryOf found it): its
-- batteries light up too, the panel open or not (the author, 2026-10-30)
local batteryFt = {}
local BATTERY_FITS = {["Base.Battery"] = true}
--- The types that fit a thing of type `ft`: type -> true (made once a type).
function L.fitsOf(ft)
    if batteryFt[ft] then return BATTERY_FITS end
    local f = fitCache[ft]
    if f then return f end
    local x = L.index()
    f = {}
    local function addAmmo(key)
        local a = x.ammo[key]
        if not a then return end
        f[key] = true
        for b in pairs(a.boxes) do f[b] = true end
    end
    local function intoOf(key)   -- the magazines and guns rounds of `key` go in
        local a = x.ammo[key]
        if not a then return end
        for m in pairs(a.mags) do f[m] = true end
        for g in pairs(a.guns) do f[g] = true end
    end
    local g, m, p = x.gun[ft], x.mag[ft], x.part[ft]
    if g then
        if g.mag then f[g.mag] = true else addAmmo(g.ammo) end
        if not g.mag then
            for _, key in ipairs(g.rounds or EMPTY) do addAmmo(key) end
        end
        for pft, part in pairs(x.part) do
            if not part.on or part.on[ft] then f[pft] = true end
        end
    elseif m then
        addAmmo(m.ammo)
        for _, key in ipairs(m.rounds or EMPTY) do addAmmo(key) end
        for gft in pairs(m.guns) do f[gft] = true end
    elseif x.ammo[ft] then
        intoOf(ft)
    elseif x.box[ft] then
        intoOf(x.box[ft])
    elseif p then
        if p.on then
            for gft in pairs(p.on) do f[gft] = true end
        else
            for gft in pairs(x.gun) do f[gft] = true end
        end
    end
    if not staleAmmo then fitCache[ft] = f end
    return f
end

--- Does `other` (type `oft`) fit `item` (type `ft`) right now? The types say so; a
--- part also needs its place on the gun free and itself whole (as the game's menu).
local function fitsNow(item, ft, other, oft)
    local x = idx
    if x.mag[oft] or x.mag[ft] then return true end   -- (a magazine swaps for the one in the gun)
    local part = x.part[oft]
    if part and x.gun[ft] then
        return not other:isBroken() and item:getWeaponPart(part.type) == nil
    end
    part = x.part[ft]
    if part and x.gun[oft] then
        return not item:isBroken() and other:getWeaponPart(part.type) == nil
    end
    return true
end

-- What is lit up ------------------------------------------------------------------

local want = nil       -- the thing hovered this frame (L.hover)
local cur = nil        -- the thing the lit ones are for
local curFt = nil
local sinceMs, lastMs, litMs = 0, 0, 0

--- The thing under the mouse (a grid's tile, a hand or hotbar slot): asked for
--- every frame while it is hovered.
function L.hover(item)
    want = item
end

local function rebuild(now)
    litMs = now
    local fits = curFt and L.fitsOf(curFt)
    if not fits then
        L.lit = EMPTY
        return
    end
    local Pf = KnoxPerf
    local pt = Pf and Pf.detail and Pf.now()
    local lit, n = {}, 0
    local views = KnoxActions and KnoxActions.allViews() or {}
    for _, v in ipairs(views) do
        local placed = v.layout and v.layout.placed
        for _, e in ipairs(placed or EMPTY) do
            local it = e.item
            if it and it ~= cur and not e.ghost then
                local ft = it:getFullType()
                if fits[ft] and fitsNow(cur, curFt, it, ft) then
                    for _, x in ipairs(e.items) do lit[x] = true end
                    n = n + 1
                end
            end
        end
    end
    -- what the characters hold and carry on them (hands, back...): their slots light up too
    -- (the author 2026-11-14: rounds hovered, the gun in hand or on the back stayed unlit)
    for i = 0, (getNumActivePlayers and getNumActivePlayers() or 0) - 1 do   -- (none outside the game: the offline tests)
        local p = getSpecificPlayer(i)
        if p and not p:isDead() then
            local function try(it)
                if it and it ~= cur and not lit[it] then
                    local ft = it:getFullType()
                    if fits[ft] and fitsNow(cur, curFt, it, ft) then
                        lit[it] = true
                        n = n + 1
                    end
                end
            end
            try(p:getPrimaryHandItem())
            try(p:getSecondaryHandItem())
            local att = p:getAttachedItems()
            for k = 0, (att and att:size() or 0) - 1 do
                local a = att:get(k)
                try(a and a:getItem())
            end
        end
    end
    -- (the same ones as before: the same table - a calm grid keeps its ready list while it stays,
    -- KnoxGridView renderGrid)
    local old, same = L.lit, n > 0
    if same then
        local m = 0
        for x in pairs(old) do
            if not lit[x] then same = false break end
            m = m + 1
        end
        local k = 0
        for _ in pairs(lit) do k = k + 1 end
        same = same and m == k
    end
    if not same then L.lit = n > 0 and lit or EMPTY end
    if pt then Pf.part("load: lit", pt, n) end
end

--- What is lit up follows the mouse (L.sync).
local function track(now)
    local item = want
    want = nil
    if item then
        lastMs = now
        if item ~= cur then
            cur, curFt, sinceMs = item, nil, now
            L.lit = EMPTY
            local ok, ft = pcall(function() return item:getFullType() end)
            if ok and ft and L.kindOf(ft) then
                curFt = ft
            elseif ok and ft and KnoxGridView and KnoxGridView.batteryOf(item) then
                batteryFt[ft] = true
                curFt = ft
            end
        end
        if curFt and now - sinceMs >= HOVER_MS and (litMs < sinceMs or now - litMs > REFRESH_MS) then rebuild(now) end
        return
    end
    if not cur then return end
    -- (the mouse gone on to the thing's panel: they stay lit while it is open)
    local p = KnoxSlotPicker.instance
    if p and (p.load or p.battery) and p.owner and p.owner.item == cur then
        if now - litMs > REFRESH_MS then rebuild(now) end
        return
    end
    if now - lastMs > GRACE_MS then
        cur, curFt = nil, nil
        L.lit = EMPTY
    end
end

local fadeMs = 0
--- Once a frame, by the screen (its prerender): the lit ones follow the mouse,
--- fading in and out.
function L.sync()
    local now = getTimestampMs()
    local p = KnoxSlotPicker.instance
    L.opened = p ~= nil and p.load ~= nil and p.owner ~= nil and p.owner.item or false
    track(now)
    local on = L.lit ~= EMPTY and not L.picking
    if on then L.shown = L.lit end
    -- (the animations off: at once - overhaul, 2026-11-04)
    local step = T.animOn("anim.tips") and math.max(0, math.min(100, now - fadeMs)) / FADE_MS or 1
    fadeMs = now
    if on then
        L.litA = math.min(1, L.litA + step)
    else
        L.litA = math.max(0, L.litA - step)
        if L.litA == 0 then L.shown = EMPTY end
    end
end

-- The panel -----------------------------------------------------------------------

local function sampleOf(ft)
    local s = idx.sample[ft]
    if s == nil then
        local ok, it = pcall(instanceItem, ft)
        s = ok and it or false
        idx.sample[ft] = s
    end
    return s or nil
end

--- One of this type, to read and show its picture (the menu on R).
function L.sample(ft)
    L.index()
    return sampleOf(ft)
end

-- the containers to look in: the character's (and all inside), and the ones
-- around while the Knox screen is open (not a locked one)
local function sources(player)
    local out = {player:getInventory()}
    local s = KnoxScreen and KnoxScreen.instance
    if s and s.loot and s.loot.containers and s.playerNum == player:getPlayerNum() then
        for _, c in ipairs(s.loot.containers) do
            if c.container and not c.locked then table.insert(out, c.container) end
        end
    end
    return out
end

local function inMain(player, it)
    return it:getContainer() == player:getInventory()
end

--- Piles of rounds of `key` and boxes of them: one per container and type, the
--- main inventory's first, then the bags', then those around; boxes last.
local function piles(player, key)
    local out, boxes, seen = {}, {}, {}
    local types = {key}
    for b in pairs(idx.ammo[key] and idx.ammo[key].boxes or EMPTY) do table.insert(types, b) end
    KnoxSort(types, function(a, b)
        if a == key or b == key then return a == key end
        return a < b
    end)
    for order, c in ipairs(sources(player)) do
        for _, t in ipairs(types) do
            local list = c:getAllTypeRecurse(t)
            local byBox = {}
            for i = 0, list:size() - 1 do
                local it = list:get(i)
                if not seen[it] then
                    seen[it] = true
                    local where = it:getContainer()
                    local g = byBox[where]
                    if not g then
                        g = {item = it, items = {}, box = t ~= key, order = order + (inMain(player, it) and 0 or 0.5)}
                        byBox[where] = g
                        table.insert(t ~= key and boxes or out, g)
                    end
                    table.insert(g.items, it)
                end
            end
        end
    end
    for _, g in ipairs(out) do g.count = #g.items end
    for _, g in ipairs(boxes) do g.count = #g.items end
    KnoxSort(out, function(a, b) return a.order < b.order end)
    for _, g in ipairs(boxes) do table.insert(out, g) end
    return out
end

--- The piles of all these kinds of round, kind by kind; boxes last.
local function pilesOf(player, keys)
    local out, boxes = {}, {}
    for _, key in ipairs(keys) do
        for _, g in ipairs(piles(player, key)) do table.insert(g.box and boxes or out, g) end
    end
    for _, g in ipairs(boxes) do table.insert(out, g) end
    return out
end

--- Magazines of type `mt`, one cell each, the fullest first.
local function magazines(player, mt, except)
    local out, seen = {}, {}
    for _, c in ipairs(sources(player)) do
        local list = c:getAllTypeRecurse(mt)
        for i = 0, list:size() - 1 do
            local it = list:get(i)
            if it ~= except and not seen[it] then
                seen[it] = true
                local n = it:getCurrentAmmoCount()
                -- (hidden rounds: the order must not tell - known fuller first, not known last)
                local rank = n
                if KnoxMagKnown and KnoxMagKnown.hide then rank = KnoxMagKnown.is(it) and n + 1 or 0 end
                table.insert(out, {item = it, items = {it}, n = n, max = it:getMaxAmmo(), rank = rank, id = it:getID()})
            end
        end
    end
    KnoxSort(out, function(a, b)
        if a.rank ~= b.rank then return a.rank > b.rank end
        return a.id < b.id
    end)
    return out
end

local function dirty()
    for _, v in ipairs(KnoxActions and KnoxActions.allViews() or EMPTY) do v:markDirty() end
end

--- Into the main inventory. Out of a bag on the character at once, no progress bar (the
--- author 2026-11-14: a magazine in the backpack - "сначала тратится время ... и только потом
--- зарядка"); off the floor or a container around, the game's time.
local function toMain(player, it)
    local inv = player:getInventory()
    local c = it:getContainer()
    if c ~= inv then
        local fast = c and c:isInCharacterInventory(player) and 1 or nil
        ISTimedActionQueue.add(ISInventoryTransferUtil.newInventoryTransferAction(player, it, c, inv, fast))
    end
end
L.toMain = toMain

--- The game's transferBullets with L.toMain: as many rounds of `key` as go in, brought to the
--- main inventory; how many.
function L.bringRounds(player, key, current, max)
    local inv = player:getInventory()
    local n = math.min(inv:getItemCountRecurse(key), max - current)
    if n <= 0 then return 0 end
    local items = inv:getSomeTypeRecurse(key, n)
    for i = 0, items:size() - 1 do toMain(player, items:get(i)) end
    return n
end

-- The game's actions -----------------------------------------------------------------

--- The rounds to load into this magazine by themselves: the magazine's own, or with a
--- Gunworks family the ones it would choose (KnoxCompat).
function L.roundFor(player, mag)
    local at = mag:getAmmoType()
    local key = KnoxCompat and KnoxCompat.nextRound(player, mag)
    return key or (at and at:getItemKey())
end

--- The game's action. Rounds of a Gunworks family are named to it, or it would load the
--- magazine's own type.
function L.queueLoad(player, mag, count, key)
    if key and KnoxCompat and KnoxCompat.roundFits(mag, key) then
        ISTimedActionQueue.add(ISLoadBulletsInMagazine:new(player, mag, count, count, key))
    else
        ISTimedActionQueue.add(ISLoadBulletsInMagazine:new(player, mag, count))
    end
end

--- Rounds of `pile` into the magazine (as the game's "Load": in the main inventory,
--- as many as go in; those already in the main inventory go in too).
function L.loadMagazine(player, mag, pile)
    local key = mag:getAmmoType():getItemKey()
    local first = pile.items[1]
    if first and KnoxCompat and KnoxCompat.roundFits(mag, first:getFullType()) then key = first:getFullType() end
    local need = mag:getMaxAmmo() - mag:getCurrentAmmoCount()
    -- (a full one not known: one round tried, the try is how it is found out - nothing done
    -- at all would tell it free; QA 2026-10-31)
    local K = KnoxMagKnown
    if need <= 0 and K and K.hide and not K.is(mag) then need = 1 end
    if need <= 0 then return end
    toMain(player, mag)
    local moved, there = 0, 0
    for _, it in ipairs(pile.items) do
        if moved >= need then break end
        if inMain(player, it) then there = there + 1 end
        toMain(player, it)
        moved = moved + 1
    end
    local count = math.min(need, moved + player:getInventory():getCountType(key) - there)
    if count > 0 then L.queueLoad(player, mag, count, key) end
end

function L.unloadMagazine(player, mag)
    toMain(player, mag)
    ISTimedActionQueue.add(ISUnloadBulletsFromMagazine:new(player, mag))
end

-- Magazines back from the pockets (the author, 2026-11-04): a magazine is loaded in the
-- main inventory, and stayed there - with a rig on, each had to be carried back by hand.
-- Whatever asked for the loading (the menu on R, the Shift panel, the game's menus), once
-- the character has nothing left to do, a magazine still in the pockets goes to the rig,
-- no room or none: to the container chosen by a click on its header (KnoxActions, the one
-- quick moves go to), then to where it was taken from. One the game went on to put in the
-- gun is not in the pockets by then, so it stays out of this.
local LOOK_MS = 150
local TRIES = 2          -- (asked to wait by what the player did next: tried again)
local waiting = {}       -- magazine -> {player =, from = where it was, tries =}
local looking = false
local nextLook = 0

--- Where a magazine of `from` goes: first the one that has room.
local function homesFor(player, from)
    local out = {}
    -- (where it was taken from first: the author 2026-11-14 - "должны туда, откуда они были
    -- взяты изначально"; then the rig, then the chosen container)
    if from and from ~= player:getInventory() and from:isInCharacterInventory(player) then
        table.insert(out, from)
    end
    local E = KnoxEquip
    local worn = player:getWornItems()
    for i = 0, worn and worn:size() - 1 or -1 do
        local w = worn:get(i)
        local at = E.locOf(E.norm(w:getLocation()))
        local item = w:getItem()
        if at and at.slot == "rig" and item and instanceof(item, "InventoryContainer") then
            table.insert(out, item:getInventory())
        end
    end
    local chosen = KnoxActions and KnoxActions.activeBag(player)
    if chosen then table.insert(out, chosen) end
    return out
end

--- Into the first of `homes` with a place for it, as a quick move (cells and pouches
--- counted, `layouts`: the grids of this go, with what is on its way there held).
local function sendHome(player, mag, homes, layouts)
    local D = KnoxDrag
    local w, h = KnoxFootprint.get(mag, mag:getFullType())
    local e = {item = mag, items = {mag}, w = w, h = h, fast = true}   -- (at once: the author 2026-11-14)
    for _, c in ipairs(homes) do
        if D.allowedIn(mag, c, player) then
            local layout = layouts[c] or KnoxGrid.build(c, player)
            layouts[c] = layout
            local x, y, r, joined = D.settle(layout, e, player)
            if x then
                D.moveTo(player, e, nil, layout, x, y, r)
                if not joined then
                    local tw, th = KnoxGrid.dims(e, r)
                    layout:occupy({item = mag, items = e.items, w = tw, h = th, reserved = true}, x, y, 0)
                end
                return true
            end
        end
    end
    return false
end

--- Anything in the queue of actions?
local function isBusy(player)
    local q = ISTimedActionQueue.queues and ISTimedActionQueue.queues[player]
    return q ~= nil and q.queue ~= nil and #q.queue > 0
end

--- Nothing to do and not aiming or running (those stop a transfer)?
local function isFree(player)
    if isBusy(player) then return false end
    return not (player:isAiming() or player:isRunning() or player:isSprinting())
end

--- Where it goes back to, and off it goes (both inside the one guard: a homes' look failing
--- stopped the whole tick - QA, 2026-11-04).
local function sendBack(player, mag, from, layouts)
    return sendHome(player, mag, homesFor(player, from), layouts)
end

local function bagOf(player, c)
    local bag = c and c ~= player:getInventory() and c:isInCharacterInventory(player) and c:getContainingItem()
    return bag and bag:getID() or nil
end

local function bagById(player, id)
    if not id then return nil end
    local it = player:getInventory():getItemWithIDRecursiv(id)
    return it and instanceof(it, "InventoryContainer") and it:getInventory() or nil
end

-- B42 can replace the object in a move. On a client follow its ID, never
-- the last other magazine of the same kind (author, 2026-12-30).
local function watchKey(mag)
    return isClient and isClient() and mag:getID() or mag
end

-- A busy queue alone doesn't mean this magazine is still on its way.
-- B42's direct ID search misses a manual move to another bag (MP audit,
-- 2026-12-30). Allow a replacement in transit, not a second trip home.
local function stillComing(key, w, mag, inv)
    if w.arrived or not isBusy(w.player) then return false end
    if not mag then mag = inv:getItemWithIDRecursiv(key) end
    if not mag then return true end
    local c = mag:getContainer()
    return c == w.from or (w.bag and bagOf(w.player, c) == w.bag)
end

local function lookBack()
    local now = getTimestampMs()
    if now < nextLook then return end
    nextLook = now + LOOK_MS
    local layouts, free, askedOf
    for key, w in pairs(waiting) do
        local player = w.player
        local n = player:getPlayerNum()
        if player:isDead() or not T.on("inventory") or n < 0 or n >= 4 or getSpecificPlayer(n) ~= player then
            waiting[key] = nil
        else
            local inv = player:getInventory()
            local mag = key
            if type(key) == "number" then mag = inv:getItemWithID(key) end
            if not mag or mag:getContainer() ~= inv then
                -- The move to the pockets may still be queued. On ejection
                -- the notification can also arrive before the item does.
                local queued = not w.untilMs and stillComing(key, w, mag, inv)
                if not queued and (not w.untilMs or now >= w.untilMs) then waiting[key] = nil end
            elseif w.kind and mag:getFullType() ~= w.kind then
                waiting[key] = nil
            else
                w.untilMs, w.arrived = nil, true
                if askedOf ~= player then askedOf, free = player, isFree(player) end
                if free then
                    layouts = layouts or {}
                    w.tries = w.tries + 1
                    local from = w.from
                    if w.bag then from = bagById(player, w.bag) end
                    local ok, sent = pcall(sendBack, player, mag, from, layouts)
                    if not ok then print("[Knox] a magazine back: " .. tostring(sent)) end
                    if not ok or not sent or w.tries >= TRIES then waiting[key] = nil end
                end
            end
        end
    end
    for _ in pairs(waiting) do return end
    looking = false
    Events.OnTick.Remove(lookBack)
end
L.lookBack = lookBack

local function watchBack(key, entry)
    waiting[key] = entry
    if not looking then
        looking = true
        Events.OnTick.Add(lookBack)
    end
end

-- The game sends the new item. Knox sends only which one it was.
function L.serverMagOut(a)
    if not T.on("inventory") or type(a.id) ~= "number" or type(a.kind) ~= "string" then return end
    local player = getSpecificPlayer(0)
    if not player or player:isDead() then return end
    local w = waiting[a.id]
    if w and w.player == player then
        -- Loading can start in the pockets before the ejection hint arrives.
        if w.kind == a.kind and not w.bag and w.tries == 0 and w.from == player:getInventory() then w.bag = a.bag end
        return
    end
    watchBack(a.id, {player = player, bag = a.bag, kind = a.kind, tries = 0, untilMs = getTimestampMs() + 3000})
end

function L.magOut(player, mag, from)
    if T.on("inventory") and instanceof(player, "IsoPlayer") then
        watchBack(mag, {player = player, bag = from, tries = 0})
    end
end

local function noteLoading(player, mag)
    if not T.on("inventory") or not mag or not instanceof(player, "IsoPlayer") then return end
    local key = watchKey(mag)
    local w, from = waiting[key], mag:getContainer()
    if not w or w.player ~= player or (from and from ~= player:getInventory() and (w.arrived or from ~= w.from)) then
        local bag = type(key) == "number" and bagOf(player, from) or nil
        watchBack(key, {player = player, from = from, bag = bag, kind = mag:getFullType(), tries = 0})
    end
end

-- The gun can still contain the *previous* magazine when the next
-- insertion is queued. A cancelled insert must not change its destination.
local function sourceBag(character, magazine)
    if not T.on("inventory") or not magazine or not instanceof(character, "IsoPlayer") then return end
    local id = bagOf(character, magazine:getContainer())
    if id then return id end
    local w = waiting[watchKey(magazine)]
    if w and w.player == character then
        id = w.bag or bagOf(character, w.from)
        if id then return id end
    end
    local hp = magazine:getModData().knoxH
    if type(hp) == "table" and type(hp.k) == "string" and string.sub(hp.k, 1, 1) == "i" then
        return tonumber(string.sub(hp.k, 2))
    end
end

if ISInsertMagazine then
    local new = ISInsertMagazine.new
    function ISInsertMagazine:new(character, gun, magazine, ...)
        local action = new(self, character, gun, magazine, ...)
        if action and gun and magazine then
            local ok, id = pcall(sourceBag, character, magazine)
            if ok then action.knoxMagFrom = id end
        end
        return action
    end

    local perform = ISInsertMagazine.perform
    if perform then
        function ISInsertMagazine:perform(...)
            local p, gun, mag = self.character, self.gun, self.magazine
            if self.knoxMagFrom and isClient() and p and gun and mag and gun:isContainsClip() then
                sendClientCommand(p, "Knox", "magBag",
                    {gun = gun:getID(), mag = mag:getID(), bag = self.knoxMagFrom})
            end
            return perform(self, ...)
        end
    end
end

-- Rounds and magazines between the pockets and a bag on the character: at once while a gun or
-- a magazine is being loaded (the author 2026-11-14, the game's own reload in his trace: the
-- magazine out of the backpack 48, each round 8, all of it back 3-19 - the bar and the hands'
-- animation before the loading). Only then (the author the same day: moved by hand in the
-- inventory - the game's time); off the floor or a container around - the game's time too.
-- L.ctx: inside one of the game's loading functions (below); what such a move takes out of a
-- bag goes back as fast (KnoxHome.fast).
L.ctx = 0

-- (no "wrapped once" flag: run again by the DEV reloader the game's own is wrapped anew -
-- with a flag the old wrapper stayed, 2026-11-14)
if ISInventoryTransferAction then
    local new = ISInventoryTransferAction.new
    function ISInventoryTransferAction:new(character, item, src, dst, time, ...)
        local o = new(self, character, item, src, dst, time, ...)
        -- One hook for all inventory transfers, including transfers queued
        -- by the game's Wear, Equip and context menus (Ryen, 2026-12-26).
        if o and self == ISInventoryTransferAction and isClient and isClient()
                and KnoxNestedTransfer and KnoxNestedTransfer.wrap then
            KnoxNestedTransfer.wrap(o)
        end
        if L.ctx > 0 and time == nil and o and item and src and dst and (o.maxTime or 0) > 1 then
            pcall(function()
                if not T.on("inventory") or not instanceof(character, "IsoPlayer") then return end
                local inv = character:getInventory()
                if src ~= inv and dst ~= inv then return end
                local function mine(c) return c == inv or c:isInCharacterInventory(character) end
                if not mine(src) or not mine(dst) then return end
                local kind = L.kindOf(item:getFullType())
                if kind == "mag" or kind == "ammo" then
                    o.maxTime = 1
                    if KnoxHome and KnoxHome.fast then KnoxHome.fast[item] = true end
                end
            end)
        end
        return o
    end
end

--- The game's loading function `name` of `tbl`, its moves made at once (L.ctx).
local function loading(tbl, name)
    local orig = tbl and tbl[name]
    if not orig then return end
    tbl[name] = function(...)
        L.ctx = L.ctx + 1
        local ok, r1, r2 = pcall(orig, ...)
        L.ctx = L.ctx - 1
        if not ok then error(r1, 0) end
        return r1, r2
    end
end
local CM = ISInventoryPaneContextMenu
for _, n in ipairs({"transferBullets", "onLoadBulletsInMagazine", "onUnloadBulletsFromMagazine",
                    "onInsertMagazine", "onLoadBulletsIntoFirearm"}) do
    loading(CM, n)
end
loading(ISReloadWeaponAction, "BeginAutomaticReload")
loading(ISReloadWeaponAction, "ReloadBestMagazine")

if ISLoadBulletsInMagazine and not L.loadWrapped then
    L.loadWrapped = true
    local new = ISLoadBulletsInMagazine.new
    -- (all its arguments: Gunworks' limit and kind of round came after these three and were
    -- lost here, so its packs' own menus loaded the plain round; the author 2026-11-06)
    function ISLoadBulletsInMagazine:new(character, magazine, ammoCount, ...)
        noteLoading(character, magazine)
        return new(self, character, magazine, ammoCount, ...)
    end
end

--- A box opened (its recipe, as the game's menu on the box: its own first, as its double
--- click; a pack's boxes have one each - the author 2026-11-06).
function L.openBox(player, box)
    local names = {box:getDoubleClickRecipe()}
    for _, name in ipairs(OPEN_BOX) do table.insert(names, name) end
    for _, name in ipairs(names) do
        local recipe = getScriptManager():getCraftRecipe(name)
        -- (a plain answer: an error() caught by pcall is still logged by the game
        -- as an error - the author's bench, 2026-10-30, two for a box of shells)
        local ok, fits = false, false
        if recipe then
            ok, fits = pcall(function()
                local inputs = recipe:getInputs()
                for i = 0, inputs:size() - 1 do
                    if inputs:get(i):canUseItem(box, player) then return true end
                end
                return false
            end)
        end
        if ok and fits then
            ISInventoryPaneContextMenu.OnNewCraft(box, recipe, player:getPlayerNum(), false)
            return true
        end
    end
    return false
end

--- A magazine into the gun, in hand (the one in it out first).
function L.insertMagazine(player, gun, mag)
    toMain(player, mag)
    ISInventoryPaneContextMenu.equipWeapon(gun, true, false, player:getPlayerNum())
    if gun:isContainsClip() then ISTimedActionQueue.add(ISEjectMagazine:new(player, gun)) end
    ISTimedActionQueue.add(ISInsertMagazine:new(player, gun, mag))
end

--- Rounds of `pile` into a gun that takes them itself (in hand; those of the pile
--- around brought to the main inventory first, the rest as the game's menu does).
function L.loadGun(player, gun, pile)
    local need = gun:getMaxAmmo() - gun:getCurrentAmmoCount()
    local inv, moved = player:getInventory(), 0
    for _, it in ipairs(pile.items) do
        if moved >= need then break end
        local c = it:getContainer()
        if c ~= inv and not (c and c:isInCharacterInventory(player)) then toMain(player, it) end
        moved = moved + 1
    end
    -- (a Gunworks family: its own way, it sets the gun to these rounds - the plain one loads the
    -- gun's own kind; the author 2026-11-06)
    local first = pile.items[1]
    local key = first and first:getFullType()
    local diff = ISInventoryPaneContextMenu.onLoadBulletsIntoFirearmFromDiffAmmoType
    if diff and key and KnoxCompat and KnoxCompat.roundFits(gun, key) then
        diff(player, gun, key)
    else
        ISInventoryPaneContextMenu.onLoadBulletsIntoFirearm(player, gun)
    end
end

-- What the panel's cells say and do ------------------------------------------------

--- What a click on cell `i` (1: what is in it, k + 1: the k-th past the line) does.
local function hintOf(l, i)
    local inner, sp = l.inner, i > 1 and l.spares[i - 1] or nil
    if i > 1 and not sp then return nil end
    if l.kind == "mag" then
        if i == 1 then
            if inner.jam then return "rack" end
            if not inner.empty then return "take" end
            return #l.spares > 0 and "insert" or nil
        end
        return inner.empty and "insert" or "swap"
    end
    -- a magazine, or a gun that takes rounds itself
    if i == 1 then
        if l.gun and inner.jam then return "rack" end
        return (inner.masked or (inner.n or 0) > 0) and "unload" or nil
    end
    if sp.box then return "open" end
    return (inner.masked or (inner.n or 0) < (inner.max or 0)) and "load" or nil
end

local function actOn(l, i)
    local player, item = l.player, l.item
    local sp = i > 1 and l.spares[i - 1] or nil
    local what = hintOf(l, i)
    if what == "rack" then
        ISInventoryPaneContextMenu.onRackGun(player, item)
    elseif what == "take" then
        ISInventoryPaneContextMenu.onEjectMagazine(player, item)
    elseif what == "insert" or what == "swap" then
        sp = sp or l.spares[1]
        if sp then L.insertMagazine(player, item, sp.item) end
    elseif what == "unload" then
        if l.gun then ISInventoryPaneContextMenu.onUnloadBulletsFromFirearm(player, item)
        else L.unloadMagazine(player, item) end
    elseif what == "open" then
        L.openBox(player, sp.item)
    elseif what == "load" then
        if l.gun then L.loadGun(player, item, sp) else L.loadMagazine(player, item, sp) end
    end
    l.sparesMs = nil
    dirty()
end

local roundsWide = {}   -- "15/15", made once a capacity
local totals = {}       -- "7/15", made once each

local function total(n, max)
    local key = n * 1000 + max
    local s = totals[key]
    if not s then
        s = n .. "/" .. max
        totals[key] = s
    end
    return s
end

--- The panel's `load` for this magazine or gun (nil: none - not one, or nothing to
--- load it with known), made once for the owner and kept up to date: what is in it
--- every frame, what may go in twice a second.
local function loadOf(ref, item, player)
    local x = L.index()
    local ft = ref.ft
    if not ft then
        ft = item:getFullType()
        ref.ft = ft
    end
    local g, m = x.gun[ft], x.mag[ft]
    if not g and not m then return nil end
    local l = ref.load
    if not l then
        l = {inner = {}, spares = EMPTY, item = item, player = player, gun = g ~= nil}
        l.hint = function(i) return hintOf(l, i) end
        l.act = function(i) actOn(l, i) end
        if g and g.mag then
            l.kind = "mag"
            l.title = getText("IGUI_Knox_LoadMag")
            l.inner.item = sampleOf(g.mag) or item
        else
            local key = g and g.ammo or m.ammo
            l.kind = "rounds"
            l.key = key
            l.title = getText(key == L.SHELLS and "IGUI_Knox_LoadShells" or "IGUI_Knox_LoadRounds")
            l.inner.item = g and (sampleOf(key) or item) or item
        end
        ref.load = l
    end
    local inner = l.inner
    inner.max = item:getMaxAmmo()
    local cap = inner.max
    local hide = KnoxMagKnown and KnoxMagKnown.hide
    l.widest = roundsWide[cap]
    if not l.widest then
        l.widest = cap .. "/" .. cap
        roundsWide[cap] = l.widest
    end
    if hide then l.widest = "" end
    inner.busy = KnoxGrid.useNow[item]
    if g then
        inner.jam = item:isJammed()
        inner.plus = item:haveChamber() and item:isRoundChambered()
        inner.empty = g.mag ~= nil and not item:isContainsClip()
        inner.n = (not inner.empty) and item:getCurrentAmmoCount() or nil
    else
        inner.jam, inner.plus, inner.empty = false, false, false
        inner.n = item:getCurrentAmmoCount()
    end
    l.jam = inner.jam
    -- (hidden rounds: no number; a magazine not known takes either click, none going out
    -- tells how many it holds)
    inner.masked = hide and not g and not KnoxMagKnown.is(item) or false
    l.total = inner.empty and getText("IGUI_Knox_LoadNone") or (hide and "" or total(inner.n or 0, cap))
    local now = getTimestampMs()
    if not l.sparesMs or now - l.sparesMs > REFRESH_MS then
        l.sparesMs = now
        local Pf = KnoxPerf
        local pt = Pf and Pf.detail and Pf.now()
        if l.kind == "mag" then l.spares = magazines(player, g.mag, nil)
        elseif (m or g).rounds then l.spares = pilesOf(player, (m or g).rounds)
        else l.spares = piles(player, l.key) end
        if pt then Pf.part("load: spares", pt, #l.spares) end
    end
    return l
end

local loadFailed = false

--- The tile under the mouse now holds `ref`'s thing, but another leads it: a magazine just
--- told (its rounds no secret any more) joined its like. The key's press and the open panel
--- go with the tile; asked for the old leader they were lost (the author 2026-11-06).
function L.follow(ref, e)
    local was = ref and ref.item
    if not was or was == e.item or (L.panelFor ~= was and not KnoxSlotPicker.isOpenFor(ref)) then return end
    for _, it in ipairs(e.items) do
        if it == was then
            if L.panelFor == was then L.panelFor = e.item end
            ref.item, ref.ft, ref.load = e.item, nil, nil
            return
        end
    end
end

--- A thing under the mouse that may be a magazine or a gun: its panel next to
--- `ref` (a table placed on the screen as a UI element: getAbsoluteX/Y,
--- getWidth/Height; `ref.item` the thing), once the mouse has rested on it.
--- `side`: where the panel opens (KnoxSlotPicker.want's).
function L.offer(ref, item, player, playerNum, side)
    if not item or not player then return end
    local now = getTimestampMs()
    if ref.item ~= item then
        ref.item, ref.ft, ref.load, ref.sinceMs = item, nil, nil, now
    end
    ref.sinceMs = ref.sinceMs or now
    -- (only once the quick items' key asked for it; open, it stays while the mouse
    -- is on the thing or the panel, or until the key is pressed again)
    if not KnoxSlotPicker.isOpenFor(ref) and (L.panelFor ~= item or now - ref.sinceMs < HOVER_MS) then return end
    local ok, l = pcall(loadOf, ref, item, player)
    if not ok and not loadFailed then
        -- (said once: this pcall kept a failure out of console.txt - the author 2026-11-06)
        loadFailed = true
        print("[Knox] magazine panel failed: " .. tostring(l))
    end
    if not ok or not l then return end
    KnoxSlotPicker.wantLoad(ref, l.title, l, playerNum, side)
end

-- a slot placed on the screen (a hand, a quick slot, the game's hotbar): its
-- panel's owner, apart from the slot's own quick pick panel
local SlotRef = {}
SlotRef.__index = SlotRef
function SlotRef:getAbsoluteX() return self.ui:getAbsoluteX() end
function SlotRef:getAbsoluteY() return self.ui:getAbsoluteY() end
function SlotRef:getWidth() return self.ui:getWidth() end
function SlotRef:getHeight() return self.ui:getHeight() end

--- The panel's owner for slot `ui` (kept on it).
function L.refOf(ui)
    local r = ui.knoxLoadRef
    if not r then
        r = setmetatable({ui = ui}, SlotRef)
        ui.knoxLoadRef = r
    end
    return r
end

--- A slot holding `item` under the mouse: what fits lights up, a gun's panel opens.
function L.slotHover(ui, item, player, playerNum, side)
    if not item or not player then return end
    L.hover(item)
    if instanceof(item, "HandWeapon") then L.offer(L.refOf(ui), item, player, playerNum, side) end
end

local panelItem, panelKind = nil, nil
--- Does the item get the panel ("gun" / "mag", else nil)? (the last item asked
--- kept: asked every frame the mouse rests on it)
function L.panelOf(item)
    if item ~= panelItem then
        panelItem, panelKind = item, nil
        local ok, k = pcall(function() return L.kindOf(item:getFullType()) end)
        if ok and (k == "gun" or k == "mag") then panelKind = k end
    end
    return panelKind
end

--- Are this magazine's rounds told? From the key's press over it, as its panel opens, for
--- as long as the panel stays (the author 2026-11-06: not while the key is held).
function L.counting(item)
    return L.opened == item or L.panelFor == item
end

--- Is the panel open for this item?
local function openOn(item)
    local p = KnoxSlotPicker.instance
    return p ~= nil and p.owner ~= nil and p.owner.item == item
end

--- The item's own tooltip left out? With its panel up, or asked for by the key:
--- it lay over the panel's cells - each cell has its own tooltip (the author,
--- 2026-10-30). The key pressed over it switches between the two. Asked every
--- frame for the thing under the mouse; `has`: it gets a panel here.
function L.tipQuiet(item, has)
    -- (the key pressed over another thing that never got its panel: forgotten)
    if L.panelFor and L.panelFor ~= item and not openOn(L.panelFor) then L.panelFor = nil end
    -- (asked over any thing: the key's state followed while the mouse goes from one to the next)
    local hit = L.keyHit()
    if not has then return false end
    if hit then
        if L.panelFor == item or openOn(item) then
            L.panelFor = nil
            if openOn(item) then KnoxSlotPicker.dismiss() end
        else
            L.panelFor = item
        end
    end
    return L.panelFor == item or openOn(item)
end

return KnoxLoad
