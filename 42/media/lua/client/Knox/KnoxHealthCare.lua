-- Treating from the health tab (KnoxHealthPanel), with the game's own means:
--   * a body part's menu: the game's (ISHealthPanel.doBodyPartContextMenu - other
--     mods' entries in it stay), filtered to what helps - the whole part, or one of
--     its statuses - with why a treatment it calls for can't be done ("Disinfect:
--     take the bandage off first"), under a header naming the part and its state;
--   * quick treatment (Shift + click): everything the part needs that the
--     character has things for, queued in medical order;
--   * a step of the table (the health tab, its mockup health_v3): one game action, C.doStep
--     (things are no longer dropped on the body - the author, 2026-11-10);
--   * the kit: available supplies carried by the character. KnoxHealthPanel
--     checks each wound's steps while highlighting a hovered supply.
-- The menus go through the game's own health panel of the player
-- (the character window's health view): its handlers are local to its file, and
-- the progress of a treatment is reported to it (setBodyPartActionForPlayer).
-- Taken over from the author's Grid Character Hub (Treatment, ItemHighlight).

require "Knox/KnoxTheme"
require "Knox/KnoxHealthCU"
require "Knox/KnoxHealthData"
require "Knox/KnoxNestedTransfer"

KnoxHealthCare = KnoxHealthCare or {}
local C = KnoxHealthCare
local H = KnoxHealthData
local CU = KnoxHealthCU
local T = H.T

-- The game's health panel ----------------------------------------------------------

local own = {}   -- [playerNum] = a health panel of Knox's own (no character window)

--- The player's health panel the game's handlers run on: the character window's.
function C.carePanel(player)
    local n = player:getPlayerNum()
    local info = getPlayerInfoPanel and getPlayerInfoPanel(n)
    local hv = info and info.healthView
    if hv and hv.character == player then return hv end
    local p = own[n]
    if not p or p.character ~= player then
        -- (ISHealthPanel:new takes the place of the game's "the" health panel: put back)
        local was = ISHealthPanel.instance
        p = ISHealthPanel:new(player, 0, 0, 10, 10)
        p:initialise()
        p:instantiate()
        ISHealthPanel.instance = was
        own[n] = p
    end
    return p
end

--- A treatment going on on this body part: its progress 0..1 and its name.
function C.partProgress(player, bp)
    local p = C.carePanel(player)
    local act = p and p.bodyPartAction and p.bodyPartAction[bp]
    if act and act.delta then return act.delta, act.jobType end
    local q = ISTimedActionQueue.getTimedActionQueue(player)
    local a = q and q.queue and q.queue[1]
    -- B42 can put the action at the front before creating its Java timer.
    if a and a.action and a.getJobDelta and (a.bodyPart == bp or (p and p.actions and p.actions[a] == bp)) then
        return a:getJobDelta(), a.jobType
    end
    return nil
end

--- Is any treatment going on (the character busy with a body part)?
function C.busy(player)
    local q = ISTimedActionQueue.getTimedActionQueue(player)
    local a = q and q.queue and q.queue[1]
    return a ~= nil and a.bodyPart ~= nil
end

-- Item checks, by the game's menu label key of the treatment -------------------------
-- (the same tests as the game's handlers: an item is one when its handler would list it)

local function hasTag(item, tag)
    if tag == nil then return false end
    local ok, res = pcall(item.hasTag, item, tag)
    return ok and res == true
end

local function alcoholPower(item)
    if ComponentType and item:hasComponent(ComponentType.FluidContainer) then
        local fc = item:getFluidContainer()
        local amount = fc and fc:getAmount() or 0
        return amount > 0.15 and (fc:getProperties():getAlcohol() / amount + 0.001 >= 0.4)
    end
    return item:IsDrainable() and item:getAlcoholPower() == 4.0
end

local function isDisinfectant(item)
    local ok, res = pcall(alcoholPower, item)
    return ok and res == true
end

local function isDirty(item)
    return string.find(string.lower(item:getType() or ""), "dirty") ~= nil
end

local function isGlassTool(item)
    local t = item:getType()
    return t == "Tweezers" or t == "SutureNeedleHolder" or hasTag(item, ItemTag and ItemTag.REMOVE_GLASS)
end

local function isBulletTool(item)
    local t = item:getType()
    return t == "Tweezers" or t == "SutureNeedleHolder" or hasTag(item, ItemTag and ItemTag.REMOVE_BULLET)
end

local SPLINT_PLANKS = {Plank = true, TreeBranch2 = true, WoodenStick2 = true, TreeBranch = true, WoodenStick = true}

C.CHECK = {
    ContextMenu_Bandage   = function(item) return item:getBandagePower() > 0 end,
    ContextMenu_Disinfect = isDisinfectant,
    ContextMenu_Stitch    = function(item)
        local t = item:getType()
        return t == "Needle" or t == "Thread" or t == "SutureNeedle"
            or hasTag(item, ItemTag and ItemTag.SEWING_NEEDLE) or hasTag(item, ItemTag and ItemTag.THREAD)
    end,
    ContextMenu_Remove_Glass  = isGlassTool,
    ContextMenu_Remove_Bullet = isBulletTool,
    ContextMenu_Splint = function(item)
        local t = item:getType()
        return t == "Splint" or SPLINT_PLANKS[t] == true or t == "RippedSheets"
    end,
    ContextMenu_Clean_Burn        = function(item) return item:getBandagePower() >= 2 end,
    ContextMenu_PlantainCataplasm = function(item) return item:getType() == "PlantainCataplasm" end,
    ContextMenu_ComfreyCataplasm  = function(item) return item:getType() == "ComfreyCataplasm" end,
    ContextMenu_GarlicCataplasm   = function(item) return item:getType() == "WildGarlicCataplasm" end,
}

--- Does this treatment apply to the body part now (the handlers' addToMenu tests)?
function C.applies(bp, key)
    local injured = (bp:HasInjury() or bp:stitched() or bp:getSplintFactor() > 0) and not bp:bandaged()
    if key == "ContextMenu_Bandage" or key == "ContextMenu_Disinfect" then return injured end
    if key == "ContextMenu_Stitch" then return injured and bp:isDeepWounded() and not bp:haveGlass() end
    if key == "ContextMenu_Remove_Glass" then return injured and bp:haveGlass() end
    if key == "ContextMenu_Remove_Bullet" then return injured and bp:haveBullet() end
    if key == "ContextMenu_Clean_Burn" then return injured and bp:isNeedBurnWash() end
    if key == "ContextMenu_Splint" then
        local t = bp:getType()
        if t == BodyPartType.Head or t == BodyPartType.Torso_Upper or t == BodyPartType.Torso_Lower then return false end
        return bp:HasInjury() and not bp:stitched() and bp:getSplintFactor() == 0 and bp:getFractureTime() > 0
    end
    if key == "ContextMenu_PlantainCataplasm" or key == "ContextMenu_ComfreyCataplasm" or key == "ContextMenu_GarlicCataplasm" then
        return injured and bp:getPlantainFactor() == 0 and bp:getComfreyFactor() == 0 and bp:getGarlicFactor() == 0
    end
    return false   -- the removals take nothing
end

--- The treatments (keys) that take a thing and would help this body part now -
--- for one status (kind), or the whole part (nil): {[key] = true}.
function C.keysFor(player, bp, kind)
    local keys = {}
    local function addKind(k)
        for _, key in ipairs(H.TREAT[k] or {}) do
            if C.CHECK[key] and C.applies(bp, key) then keys[key] = true end
        end
    end
    if kind then
        addKind(kind)
    else
        for _, c in ipairs(H.partInfo(player, bp).chips) do addKind(c.kind) end
    end
    if CU then CU.treatmentKeys(player, bp, kind, keys) end
    return keys
end

-- Author, 2026-12-30. These types and tags are the union of CHECK,
-- except loose splint materials. Check each property only once per item.
local kitTypes = {Needle=true, Thread=true, SutureNeedle=true, Tweezers=true,
    SutureNeedleHolder=true, Splint=true, PlantainCataplasm=true,
    ComfreyCataplasm=true, WildGarlicCataplasm=true}

--- Is this a thing for the kit (anything that treats, pills, first aid)?
function C.isMedical(item)
    if instanceof(item, "InventoryContainer") then return false end
    local dc = item:getDisplayCategory()
    if dc == "FirstAid" then return true end
    if CU and CU.isMedical(item) then return true end
    if kitTypes[item:getType()] or item:getBandagePower() > 0 or isDisinfectant(item) then return true end
    return ItemTag ~= nil and (hasTag(item, ItemTag.SEWING_NEEDLE) or hasTag(item, ItemTag.THREAD)
        or hasTag(item, ItemTag.REMOVE_GLASS) or hasTag(item, ItemTag.REMOVE_BULLET))
end

-- The kit ----------------------------------------------------------------------------
-- The order of its tiles: what stops bleeding first, then cleaning, closing,
-- setting, removing, the pills, the rest.
local KIT_ORDER = {
    {"ContextMenu_Bandage"}, {"ContextMenu_Disinfect"}, {"ContextMenu_Stitch"}, {"ContextMenu_Splint"},
    {"ContextMenu_Remove_Glass"}, {"ContextMenu_PlantainCataplasm", "ContextMenu_ComfreyCataplasm", "ContextMenu_GarlicCataplasm"},
}

local function kitRank(item)
    for i, keys in ipairs(KIT_ORDER) do
        for _, key in ipairs(keys) do
            local ok, res = pcall(C.CHECK[key], item)
            if ok and res then return i end
        end
    end
    if string.find(item:getType() or "", "Pills") then return #KIT_ORDER + 1 end
    return #KIT_ORDER + 2
end

--- The things the character carries for the kit, a group per kind of thing:
--- {{type, item (the first), items, count, name, rank}}. (Cached a moment: the
--- tab asks every frame.)
local kitCache = {}
local function searching(container)
    return KnoxSearch and (KnoxSearch.container == container or KnoxSearch.needs(container))
end

local function available(item, checkSearch, pending)
    return not (pending and pending[item]) and not item:getIsCraftingConsumed()
        and not item:isHidden() and not (checkSearch and KnoxSearch.unseen(item))
end

-- Author, 2026-12-30. An item in the cached kit may still point at an
-- old bag after MP replaces it. Check exact membership all the way up.
function C.inKit(player, item)
    local inv, pending = player:getInventory(), KnoxGrid and KnoxGrid.pending
    for _ = 0, 12 do
        local c = item and item:getContainer()
        if not c or not available(item, KnoxSearch, pending) or not c:contains(item)
                or not c:isRemoveItemAllowed(item) then return false end
        if c == inv then return true end
        item = c:getContainingItem()
        if not item or not item:IsInventoryContainer() or item:getInventory() ~= c then return false end
    end
    return false
end

local function kitOrder(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.name < b.name
end

function C.kit(player)
    local n = player:getPlayerNum()
    local now = getTimestampMs()
    local c = kitCache[n]
    local epoch = KnoxGrid and KnoxGrid.pendingEpoch
    if c and c.player == player and c.epoch == epoch and now >= c.ms and now - c.ms < 250 then return c.list end
    local pending = KnoxGrid and KnoxGrid.pending
    local by, list = {}, {}
    local function scan(container, depth)
        local items, checkSearch = container:getItems(), searching(container)
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it:IsInventoryContainer() then
                if depth < 12 and it:getContainer() == container and available(it, checkSearch, pending)
                        and container:isRemoveItemAllowed(it) then
                    scan(it:getInventory(), depth + 1)
                end
            elseif C.isMedical(it) and it:getContainer() == container and available(it, checkSearch, pending)
                    and container:isRemoveItemAllowed(it) then
                local key = it:getFullType()
                local g = by[key]
                if not g then
                    g = {type = key, item = it, items = {}, count = 0, name = it:getName(), rank = kitRank(it)}
                    by[key] = g
                    table.insert(list, g)
                end
                table.insert(g.items, it)
                g.count = g.count + 1
            end
        end
    end
    scan(player:getInventory(), 0)
    KnoxSort(list, kitOrder)
    kitCache[n] = {player = player, ms = now, epoch = epoch, list = list}
    return list
end

function C.dropKitCache(player)
    kitCache[player:getPlayerNum()] = nil
end

function C.forget(player)
    local n = player:getPlayerNum()
    if kitCache[n] and kitCache[n].player == player then kitCache[n] = nil end
    if own[n] and own[n].character == player then own[n] = nil end
    H.forget(player)
end

-- Menus ------------------------------------------------------------------------------

-- Why a treatment a status calls for isn't offered (a translation key), or nil when it
-- just doesn't apply; past the handlers' own tests the reason is a missing thing.
local function unavailableReason(key, bp)
    local bandaged = bp:bandaged()
    if key == "ContextMenu_Bandage" then
        if bandaged then return nil end
        return "IGUI_KnoxHP_NeedBandage"
    elseif key == "ContextMenu_Disinfect" then
        if bandaged then return "IGUI_KnoxHP_RemoveBandageFirst" end
        return "IGUI_KnoxHP_NeedDisinfectant"
    elseif key == "ContextMenu_Stitch" then
        if not bp:isDeepWounded() or bp:stitched() then return nil end
        if bandaged then return "IGUI_KnoxHP_RemoveBandageFirst" end
        if bp:haveGlass() then return "IGUI_KnoxHP_RemoveGlassFirst" end
        return "IGUI_KnoxHP_NeedNeedle"
    elseif key == "ContextMenu_Splint" then
        local t = bp:getType()
        if t == BodyPartType.Head or t == BodyPartType.Torso_Upper or t == BodyPartType.Torso_Lower then return nil end
        if bp:getFractureTime() <= 0 or bp:getSplintFactor() > 0 or bp:stitched() then return nil end
        return "IGUI_KnoxHP_NeedSplint"
    elseif key == "ContextMenu_Remove_Glass" then
        if bandaged then return "IGUI_KnoxHP_RemoveBandageFirst" end
        return nil                                   -- by hand is always possible
    elseif key == "ContextMenu_Remove_Bullet" then
        if bandaged then return "IGUI_KnoxHP_RemoveBandageFirst" end
        return "IGUI_KnoxHP_NeedTweezers"
    elseif key == "ContextMenu_Clean_Burn" then
        if not bp:isNeedBurnWash() then return nil end
        if bandaged then return "IGUI_KnoxHP_RemoveBandageFirst" end
        return "IGUI_KnoxHP_NeedBandage"
    end
    return nil
end
C.unavailableReason = unavailableReason

-- Knox's icon for each treatment of the game's menus
local ICON = {
    ContextMenu_Bandage = "bandage", ContextMenu_Remove_Bandage = "unbandage",
    ContextMenu_Disinfect = "disinfect", ContextMenu_Stitch = "sew", ContextMenu_Remove_Stitch = "unstitch",
    ContextMenu_Remove_Glass = "tweezers", ContextMenu_Remove_Bullet = "tweezers",
    ContextMenu_Splint = "splint", ContextMenu_Remove_Splint = "unsplint", ContextMenu_Clean_Burn = "burn",
    ContextMenu_PlantainCataplasm = "poultice", ContextMenu_ComfreyCataplasm = "poultice",
    ContextMenu_GarlicCataplasm = "poultice",
}

local function startsWith(name, label)
    return name == label or string.sub(name, 1, #label + 2) == label .. " ("
end

local function keyOfOption(name)
    for key in pairs(ICON) do
        if startsWith(name, T(key)) then return key end
    end
    return nil
end

local function reasonTip(text)
    local tip = ISWorldObjectContextMenu.addToolTip and ISWorldObjectContextMenu.addToolTip() or ISToolTip:new()
    tip.description = text
    return tip
end

-- Adds the treatments of `keys` the menu doesn't offer, greyed out with the reason under them.
local function addUnavailable(context, bp, keys)
    local seen = {}
    for _, key in ipairs(keys) do
        if not seen[key] then
            seen[key] = true
            local label = T(key)
            local shown = false
            for _, opt in ipairs(context.options) do
                if startsWith(opt.name, label) then shown = true break end
            end
            local why = not shown and unavailableReason(key, bp)
            if why then
                local opt = context:addOption(label, nil)
                opt.notAvailable = true
                opt.toolTip = reasonTip(T(why))
                opt.knoxIconKey = ICON[key]
            end
        end
    end
end
C.addUnavailable = addUnavailable

local function vanillaLabels()
    local v = {[T("ContextMenu_Cheat")] = true}
    for _, keys in pairs(H.TREAT) do
        for _, k in ipairs(keys) do v[T(k)] = true end
    end
    return v
end

local function partTitle(player, bp)
    local z = H.zoneOfPart[H.indexOf(bp)]
    local hp = math.max(0, math.floor(bp:getHealth() + 0.5))
    local info = H.partInfo(player, bp)
    local names = {}
    for _, c in ipairs(info.chips) do
        if not c.passive then table.insert(names, c.text) end
        if #names >= 3 then break end
    end
    local sub = getText("IGUI_KnoxHP_HpOf", hp)
    if #names > 0 then sub = sub .. "  " .. string.char(183) .. "  " .. table.concat(names, ", ") end
    local icon = "zone_" .. ((z and (z.id == "larm" or z.id == "rarm") and "arm")
        or (z and (z.id == "lleg" or z.id == "rleg") and "leg") or (z and z.id) or "thorax")
    return H.partName(bp), sub, icon, H.hpColor(hp)
end

--- Opens a body part's menu at the screen point sx, sy: the whole part (kind nil)
--- or one of its statuses (kind); returns the menu (nil: nothing to do there).
function C.openMenu(player, bp, sx, sy, kind)
    local n = player:getPlayerNum()
    local panel = C.carePanel(player)
    if not panel then return nil end
    if KnoxContextMenu and KnoxContextMenu.setTitle then
        local title, sub, icon, color = partTitle(player, bp)
        if kind then
            for _, c in ipairs(H.partInfo(player, bp).chips) do
                if c.kind == kind then sub = c.label break end
            end
        end
        KnoxContextMenu.setTitle(n, title, sub, icon, color)
    end
    -- (the game's panel puts the menu at x, y of itself)
    panel:doBodyPartContextMenu(bp, sx - panel:getAbsoluteX(), sy - panel:getAbsoluteY())
    local context = getPlayerContextMenu(n)
    if not context then return nil end
    local other = kind and string.sub(kind, 1, 3) == "cu_"
    local vanilla = vanillaLabels()
    local remove = {}
    local keys = {}
    if other then
        -- a status of another mod: only the other mods' entries
        for _, opt in ipairs(context.options) do
            if vanilla[opt.name] then table.insert(remove, opt.name) end
        end
    elseif kind then
        local allowed = {}
        for _, k in ipairs(H.TREAT[kind] or {}) do
            allowed[T(k)] = true
            table.insert(keys, k)
        end
        for _, opt in ipairs(context.options) do
            if not allowed[opt.name] and not (CU and CU.menuEntryFor(kind, opt.name)) then table.insert(remove, opt.name) end
        end
    else
        -- the whole part: the game's treatments that help one of its statuses, each
        -- once with the statuses it treats in brackets; other mods' entries stay
        local treats, kinds, seenKind = {}, 0, {}
        for _, c in ipairs(H.partInfo(player, bp).chips) do
            if H.TREAT[c.kind] and not seenKind[c.kind] then
                seenKind[c.kind] = true
                kinds = kinds + 1
                local name = c.text
                local cut = string.find(name, " %(") or string.find(name, " %- ")
                if cut then name = string.sub(name, 1, cut - 1) end
                for _, k in ipairs(H.TREAT[c.kind]) do
                    local label = T(k)
                    treats[label] = treats[label] or {}
                    table.insert(treats[label], name)
                    table.insert(keys, k)
                end
            end
        end
        for _, opt in ipairs(context.options) do
            if vanilla[opt.name] and not treats[opt.name] then table.insert(remove, opt.name) end
        end
        if kinds > 1 then
            for _, opt in ipairs(context.options) do
                local names = treats[opt.name]
                if names then opt.name = opt.name .. " (" .. table.concat(names, ", ") .. ")" end
            end
        end
    end
    for _, name in ipairs(remove) do context:removeOptionByName(name) end
    if not other then addUnavailable(context, bp, keys) end
    -- quick treatment on top, when there's something it can do (and the click on the
    -- model with Shift does the same - said on its row)
    if not other then
        local steps = C.quickTreat(player, bp, true)
        if #steps > 0 then
            local opt = context:addOptionOnTop(getText("IGUI_KnoxHP_QuickTreat"), player, function(p) C.quickTreat(p, bp) end)
            opt.knoxIconKey = "heal"
            local names = {}
            for _, s in ipairs(steps) do table.insert(names, s) end
            opt.toolTip = ISWorldObjectContextMenu.addToolTip and ISWorldObjectContextMenu.addToolTip() or ISToolTip:new()
            opt.toolTip.description = table.concat(names, " " .. string.char(187) .. " ")
            opt.knoxQuick = true
        end
    end
    for _, opt in ipairs(context.options) do
        if not opt.knoxIconKey then
            local key = keyOfOption(opt.name)
            if key then opt.knoxIconKey = ICON[key] end
        end
    end
    if context:isEmpty() then
        if other then
            context:setVisible(false)
            return nil
        end
        local opt = context:addOption(T("IGUI_KnoxHP_NoTreatment"), nil)
        opt.notAvailable = true
    end
    if CU then CU.addRisks(context, player) end
    context:calcHeight()
    context:setWidth(context:calcWidth())
    context:setVisible(true)
    return context
end

-- Quick treatment ------------------------------------------------------------------------
-- In medical order, everything the part needs that the character has things for:
--   dirty bandage off -> glass out -> bullet out -> clean the burn -> disinfect an
--   infection -> the best bandage -> splint a fracture.
-- Things picked the way the game's handlers pick them, the best first (sterile over
-- plain, bandage over rag; never a dirty one). The game's timed actions, as its
-- handlers queue them (theirs are local to their file), with the step that brings a
-- thing to the main inventory first. With Casualties Undead every one of them is a
-- minigame: only the first step goes (the next click does the next).

-- The floor is a temporary list. After a pickup it may still show the old
-- object; validate its real square as for transfers (author, 2026-12-30).
local function canTake(player, c, item)
    if not c:isRemoveItemAllowed(item) then return false end
    return c:getType() ~= "floor" or (player and KnoxNestedTransfer.onGround(player, item))
end

local function reachableItems(player)
    local items = {}
    local containers = ISInventoryPaneContextMenu.getContainers(player)
    if not containers then return items end
    local done = {}
    items.containers, items.player = done, player
    local inv = player:getInventory()
    local pending = KnoxGrid and KnoxGrid.pending
    local n = 0
    local function scan(container, depth)
        if not container or done[container] then return end
        done[container] = true
        local list, checkSearch = container:getItems(), searching(container)
        for i = 0, list:size() - 1 do
            local item = list:get(i)
            if available(item, checkSearch, pending) then
                if item:IsInventoryContainer() then
                    if depth > 0 and item:getContainer() == container and canTake(player, container, item) then
                        scan(item:getInventory(), depth - 1)
                    end
                else
                    n = n + 1
                    items[n] = item
                end
            end
        end
    end
    for i = 0, containers:size() - 1 do
        local c = containers:get(i)
        if c and not done[c] then
            -- Worn and vehicle bags are also listed separately after their
            -- root. Don't walk back into a hidden or replaced bag. Floor
            -- bags can precede their root in the game's list.
            local bag = c:getContainingItem()
            if not bag then
                scan(c, c == inv and 12 or 1)
            elseif bag:getInventory() == c and not done[bag:getContainer()] then
                if KnoxNestedTransfer.onGround(player, bag) and available(bag, KnoxSearch, pending) then scan(c, 1)
                elseif C.inKit(player, bag) then scan(c, 1) end
            end
        end
    end
    return items
end

local function bandageScore(item)
    if item:getBandagePower() <= 0 or isDirty(item) then return nil end
    local ok, sterile = pcall(item.isAlcoholic, item)
    return ((ok and sterile) and 100 or 0) + item:getBandagePower()
end

-- Ask B42 about removal only for actual treatment candidates. Most of
-- the nearby inventory has no medical use (author's audit, 2026-12-30).
local function removable(items, item)
    local c = item:getContainer()
    -- B42 transferIfNeeded also requires the container on a floor item.
    return c and (not items.containers or items.containers[c]) and c:contains(item) and canTake(items.player, c, item)
end

local function pick(items, used, score)
    local best, bestS
    for _, item in ipairs(items) do
        if not used[item] then
            local s = score(item)
            if s and (not bestS or s > bestS) and removable(items, item) then best, bestS = item, s end
        end
    end
    if best then used[best] = true end
    return best
end

local function bool(f) return function(item) return f(item) and 0 or nil end end

--- Queues the quick treatment of a body part (dry: only says what it would do).
--- Returns the names of the steps.
function C.quickTreat(player, bp, dry)
    local doctor, patient = player, player
    local items = reachableItems(doctor)
    local used, steps = {}, {}
    local requested
    local single = CU and CU.active()
    local function more() return not (single and #steps > 0) end
    local function step(key, make, ...)
        if not more() then return end
        table.insert(steps, T(key))
        if dry then return end
        -- Audit, 2026-12-30. Tweezers can serve two steps. While building
        -- the queue they're still in the bag; a second transfer would fail
        -- after the first one and cancel all remaining treatment.
        for i = 1, select("#", ...) do
            local it = select(i, ...)
            if it and not (requested and requested[it]) then
                requested = requested or {}
                requested[it] = true
                ISInventoryPaneContextMenu.transferIfNeeded(doctor, it)
            end
        end
        ISTimedActionQueue.add(make())
    end

    local dirty = bp:bandaged() and bp:getBandageLife() <= 0
    local open = not bp:bandaged() or dirty
    if dirty then step("ContextMenu_Remove_Bandage", function() return ISApplyBandage:new(doctor, patient, nil, bp, false) end) end
    if open and bp:haveGlass() then
        local tool = pick(items, used, bool(isGlassTool))
        if tool then
            step("ContextMenu_Remove_Glass", function() return ISRemoveGlass:new(doctor, patient, bp, false) end, tool)
            used[tool] = nil -- B42 keeps the tweezers for the bullet.
        end
    end
    if open and bp:haveBullet() then
        local tool = pick(items, used, bool(isBulletTool))
        if tool then step("ContextMenu_Remove_Bullet", function() return ISRemoveBullet:new(doctor, patient, bp) end, tool) end
    end
    if open and bp:getBurnTime() > 0 and bp:isNeedBurnWash() then
        local cloth = pick(items, used, function(i)
            local s = bandageScore(i)
            return s and i:getBandagePower() >= 2 and -s or nil
        end)
        if cloth then step("ContextMenu_Clean_Burn", function() return ISCleanBurn:new(doctor, patient, cloth, bp) end, cloth) end
    end
    if open and bp:isInfectedWound() then
        local alcohol = pick(items, used, bool(isDisinfectant))
        if alcohol then step("ContextMenu_Disinfect", function() return ISDisinfect:new(doctor, patient, alcohol, bp) end, alcohol) end
    end
    if open and bp:HasInjury() then
        local bandage = pick(items, used, bandageScore)
        if bandage then step("ContextMenu_Bandage", function() return ISApplyBandage:new(doctor, patient, bandage, bp, true) end, bandage) end
    end
    local t = bp:getType()
    local splintable = t ~= BodyPartType.Head and t ~= BodyPartType.Torso_Upper and t ~= BodyPartType.Torso_Lower
    if splintable and bp:getFractureTime() > 0 and bp:getSplintFactor() == 0 then
        local splint = pick(items, used, function(i) return i:getType() == "Splint" and 0 or nil end)
        if splint then
            step("ContextMenu_Splint", function() return ISSplint:new(doctor, patient, nil, splint, bp, true) end, splint)
        else
            local plank = pick(items, used, function(i) return SPLINT_PLANKS[i:getType()] and 0 or nil end)
            local sheet = plank and pick(items, used, function(i) return i:getType() == "RippedSheets" and 0 or nil end)
            if plank and sheet then
                step("ContextMenu_Splint", function() return ISSplint:new(doctor, patient, sheet, plank, bp, true) end, sheet, plank)
            end
        end
    end
    if not dry and #steps > 0 then C.dropKitCache(player) end
    return steps
end

-- Steps (the health tab's table, its mockup health_v3 - the author, 2026-11-10) -------------------
-- One step of a part's treatment (KnoxHealthWounds.STEPS) as the game's own timed action, with
-- the thing for it brought to the main inventory first, picked the way the game's handlers pick
-- (or the one the player clicked in the kit). Things are no longer dropped on the body (the
-- author: a click, the right button, a double click on pills instead).

C.reachable = reachableItems

-- the best thing among `items` for a step (prefer: the player's choice, when it fits)
local STEP_SCORE = {
    tw = bool(isGlassTool),
    bullet = bool(isBulletTool),
    burn = function(i)
        local s = bandageScore(i)
        return s and i:getBandagePower() >= 2 and -s or nil
    end,
    clean = bool(isDisinfectant),
    bandage = bandageScore,
    stitch = function(i) return i:getType() == "SutureNeedle" and 1 or nil end,
    splint = function(i) return i:getType() == "Splint" and 0 or nil end,
}

--- The thing a step would use: an item, or nil (unb: always nil - by hand; tw: nil by hand too).
--- For stitches with a needle and thread apart: the thread (the needle goes along).
local function stepItem(items, stepId, prefer)
    local score = STEP_SCORE[stepId]
    if not score then return nil end
    if prefer then
        local ok, res = pcall(score, prefer)
        if ok and res then return prefer end
        if stepId == "stitch" and (prefer:getType() == "Needle" or prefer:getType() == "Thread") then
            return prefer
        end
    end
    local used = {}
    local best = pick(items, used, score)
    if best or stepId ~= "stitch" then return best end
    -- (a needle and thread apart: the game stitches with the thread, the needle in the bag)
    local needle = pick(items, used, function(i)
        return (i:getType() == "Needle" or hasTag(i, ItemTag and ItemTag.SEWING_NEEDLE)) and 0 or nil
    end)
    local thread = needle and pick(items, used, function(i)
        return (i:getType() == "Thread" or hasTag(i, ItemTag and ItemTag.THREAD)) and 0 or nil
    end)
    return thread
end

-- Only within one panel refresh. Clicks always use a fresh inventory.
function C.stepItem(items, stepId, prefer)
    local best = items.choices
    if not best or prefer then return stepItem(items, stepId, prefer) end
    if best[stepId] == nil then best[stepId] = stepItem(items, stepId) or false end
    return best[stepId] or nil
end

--- Can the step be done now with what is carried? (unb, glass by hand: always)
function C.stepCan(items, bp, stepId)
    if stepId == "unb" then return bp:bandaged() end
    if stepId == "tw" then return bp:haveGlass() and not bp:bandaged() end
    if bp:bandaged() and stepId ~= "splint" then return false end
    if stepId == "bullet" and not bp:haveBullet() then return false end
    if stepId == "stitch" and (not bp:isDeepWounded() or bp:haveGlass() or bp:stitched()) then return false end
    if stepId == "burn" and not bp:isNeedBurnWash() then return false end
    if stepId == "splint" then
        if not C.applies(bp, "ContextMenu_Splint") then return false end
        if C.stepItem(items, "splint") then return true end
        local used = {}
        local plank = pick(items, used, function(i) return SPLINT_PLANKS[i:getType()] and 0 or nil end)
        return plank ~= nil and pick(items, used, function(i) return i:getType() == "RippedSheets" and 0 or nil end) ~= nil
    end
    return C.stepItem(items, stepId) ~= nil
end

--- Queues one step on the player's own body part; returns the step's timed action (nil: it
--- could not be done). prefer: the kit's thing the player clicked.
function C.doStep(player, bp, stepId, prefer)
    if player:isDead() then return nil end
    if string.sub(stepId, 1, 1) == "x" then
        return C.undoStep(player, bp, string.sub(stepId, 2))
    end
    if prefer and not C.inKit(player, prefer) then return nil end
    local p = player
    local items = reachableItems(p)
    items.choices = {}
    if not C.stepCan(items, bp, stepId) then return nil end
    local function bring(...)
        for _, it in ipairs({...}) do
            if it then ISInventoryPaneContextMenu.transferIfNeeded(p, it) end
        end
    end
    local action
    if stepId == "unb" then
        action = ISApplyBandage:new(p, p, nil, bp, false)
    elseif stepId == "tw" then
        local tool = C.stepItem(items, "tw", prefer)
        bring(tool)
        action = ISRemoveGlass:new(p, p, bp, tool == nil)
    elseif stepId == "bullet" then
        local tool = C.stepItem(items, "bullet", prefer)
        if not tool then return nil end
        bring(tool)
        action = ISRemoveBullet:new(p, p, bp)
    elseif stepId == "burn" then
        local cloth = C.stepItem(items, "burn", prefer)
        if not cloth then return nil end
        bring(cloth)
        action = ISCleanBurn:new(p, p, cloth, bp)
    elseif stepId == "clean" then
        local alcohol = C.stepItem(items, "clean", prefer)
        if not alcohol then return nil end
        bring(alcohol)
        action = ISDisinfect:new(p, p, alcohol, bp)
    elseif stepId == "stitch" then
        local it = C.stepItem(items, "stitch", prefer)
        if not it then return nil end
        if it:getType() == "SutureNeedle" then
            bring(it)
            action = ISStitch:new(p, p, it, bp, true)
        else
            -- a needle and thread: both to hand, the game stitches with the thread
            local used = {[it] = true}
            local isNeedle = it:getType() == "Needle" or hasTag(it, ItemTag and ItemTag.SEWING_NEEDLE)
            local other = pick(items, used, function(i)
                local t = i:getType()
                if isNeedle then return (t == "Thread" or hasTag(i, ItemTag and ItemTag.THREAD)) and 0 or nil end
                return (t == "Needle" or hasTag(i, ItemTag and ItemTag.SEWING_NEEDLE)) and 0 or nil
            end)
            if not other then return nil end
            local needle, thread = it, other
            if not isNeedle then needle, thread = other, it end
            bring(needle, thread)
            action = ISStitch:new(p, p, thread, bp, true)
        end
    elseif stepId == "bandage" then
        local bandage = C.stepItem(items, "bandage", prefer)
        if not bandage then return nil end
        bring(bandage)
        action = ISApplyBandage:new(p, p, bandage, bp, true)
    elseif stepId == "splint" then
        local splint = C.stepItem(items, "splint", prefer)
        if splint then
            bring(splint)
            action = ISSplint:new(p, p, nil, splint, bp, true)
        else
            local used = {}
            local plank = pick(items, used, function(i) return SPLINT_PLANKS[i:getType()] and 0 or nil end)
            local sheet = plank and pick(items, used, function(i) return i:getType() == "RippedSheets" and 0 or nil end)
            if not (plank and sheet) then return nil end
            bring(sheet, plank)
            action = ISSplint:new(p, p, sheet, plank, bp, true)
        end
    end
    if not action then return nil end
    ISTimedActionQueue.add(action)
    C.dropKitCache(p)
    return action
end

--- A done step the game can take back (the author 2026-11-11: a click on a done step's tile
--- undoes it - the bandage, the stitches or the splint comes off, as the game's own menu does).
function C.undoable(bp, stepId)
    if stepId == "bandage" then return bp:bandaged() end
    if stepId == "stitch" then return bp:stitched() end
    if stepId == "splint" then return bp:getSplintFactor() > 0 end
    return false
end

--- Queues the undo of a done step (the game's own actions); returns it (nil: nothing to undo).
function C.undoStep(player, bp, stepId)
    if not C.undoable(bp, stepId) then return nil end
    local p = player
    local action
    if stepId == "bandage" then action = ISApplyBandage:new(p, p, nil, bp, false)
    elseif stepId == "stitch" then action = ISStitch:new(p, p, nil, bp, false)
    elseif stepId == "splint" then action = ISSplint:new(p, p, nil, nil, bp, false) end
    if not action then return nil end
    ISTimedActionQueue.add(action)
    C.dropKitCache(p)
    return action
end

--- Takes a pill or smokes (the kit's double click): the game's own ways.
function C.take(player, item)
    if not C.inKit(player, item) or player:isDead() then return false end
    local n = player:getPlayerNum()
    local t = item:getType() or ""
    if string.find(t, "Cigar") and ISInventoryPaneContextMenu.eatItem then
        ISInventoryPaneContextMenu.eatItem(item, 1, n)
    else
        ISInventoryPaneContextMenu.takePill(item, n)
    end
    C.dropKitCache(player)
    return true
end

return KnoxHealthCare
