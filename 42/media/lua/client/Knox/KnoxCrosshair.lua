-- Knox's crosshair panel: what is looked at in Viewpoint's first or third
-- person view (a cupboard, the ground, a body, a door) and what can be done
-- with it, drawn in Knox's style in place of Viewpoint's own panel (the author,
-- 2026-10-24..25: the mockup .claude/mockups/vp_panel_v1.html, approved).
--
-- Viewpoint still picks what is looked at, rolls its loot, gathers its actions
-- and reads its keys - the player's own, set in its options (take, take all,
-- open the window; the wheel chooses). Knox keeps the rows and the choice and
-- draws (the Java part: KnoxViewpoint, knoxVpPanel*):
--   * one short prompt on the target and an inspection grid on request
--     (author, 2026-12-29, vp_concepts 05). Up to five tiles across, two rows;
--   * Knox's search inside the panel: "Searching..." while a thing is looked
--     for, the things found open into the list one by one after inspection
--     starts (author, 2026-12-30). The classic list is open from the start;
--   * a bag looked into right in the list: a short press of the take key opens
--     or folds it, a held one takes the bag (the author, 2026-10-25);
--   * world actions after the items, dangerous ones marked in red;
--   * the keys at the foot, as the player has bound them.
-- The outgoing inspection stays with its object across a brief gap.
-- A switch in the settings (T.switch("vp.panel")); off - or anything amiss, one
-- line in console.txt - Viewpoint's own panel is back.

if not KnoxStorage then require "Knox/KnoxStorage" end
require "Knox/KnoxTheme"
require "Knox/KnoxSearch"
if not KnoxCrosshairLook then require "Knox/KnoxCrosshairLook" end

KnoxCrosshair = KnoxCrosshair or {}
local P = KnoxCrosshair
local T, M = KnoxTheme, KnoxCrosshairLook
local Classic = {}   -- Steam side panel. Both styles use the same targets, transfers and input owner.
local GRP_MAX = 6   -- a group's rows shown at most; more scroll between two strips (as Knox's menu)
local WRAP_MIN = 6  -- Author 2026-12-30. Stop at the ends of short menus.

local TIMES = string.char(215)   -- (the game reads Lua as single bytes)

local SEARCH_MS = 170
local IN_MS, SWITCH_MS, SETTLE_MS, LINGER_MS, OUT_MS = 120, 82, 62, 85, 105
local WORLD_IN_MS = 220   -- author 2026-12-31: ease in at each new world anchor
local LEAVE_MS, BAG_MS = 220, 200
local HOLD_MS = 180
-- Sizes at 1080p (a cell of 48), scaled with the cell -------------------------------

local Z = {}
P.Z = Z   -- (its sizes, for the tests)
local function sizes(fitScale)
    if P.classic then return Classic.sizes(fitScale) end
    -- (the panel's own size in the settings, Viewpoint's Loot Menu: the author 2026-11-13 -
    -- the live panel only, the news' demo of it keeps its frame)
    local k = fitScale or (P.src and P.src.fitScale) or ((P.src and P.src.live and T.look) and T.look("vp.scale") / 100 or 1)
    local c = T.cell * k
    if Z.cell == c and Z.java == T.javaFonts and Z.font == T.fontText and Z.unified and Z.look and Z.look.itemSide then return end
    Z.cell, Z.java, Z.font, Z.unified = c, T.javaFonts, T.fontText, true
    local s = c / 48
    Z.look = Z.look or {}
    local z = Z.look
    M.sizes(z, s)
    z.worldScale = k
    z.surfaceH = z.extra + 2 * (z.itemSide + z.two) + z.vignetteH + z.head
    Z.fText, Z.fTile, Z.DOT_G = z.name, z.count, z.four
    Z.MAXW, Z.MAXV, Z.ROW, Z.PH = z.width, 2, z.row, z.head
    Z.KH, Z.SRC = z.cap, z.sight
    P.dirty = true   -- (a new size: the rows and the width measured again)
end

-- Strings, once a game --------------------------------------------------------------

local STR
local function strings()
    if STR then return STR end
    STR = {
        take = getText("IGUI_Knox_VPTake"), all = getText("IGUI_Knox_VPTakeAll"), open = getText("IGUI_Knox_VPOpen"),
        place = getText("IGUI_Knox_VPPlace"), peek = getText("IGUI_Knox_VPPeek"),
        searching = getText("IGUI_Knox_VPSearching"), unsearched = getText("IGUI_Knox_VPUnsearched"),
        scan = getText("IGUI_Knox_VPScan"), inspect = getText("IGUI_Knox_VPInspect"),
        use = getText("IGUI_Knox_VPUse"), fold = getText("IGUI_Knox_VPFold"),
        useItem = getText("IGUI_Knox_MenuUse"),
        unfold = getText("IGUI_Knox_VPUnfold"),
        empty = getText("IGUI_Knox_VPEmpty"), locked = getText("IGUI_Knox_VPLocked"),
        keyHere = getText("IGUI_Knox_VPKeyHere"),
        mechanics = getText("ContextMenu_VehicleMechanics"), disassemble = getText("ContextMenu_Disassemble"),
        rest = getText("ContextMenu_Rest"), sleep = getText("ContextMenu_Sleep"), wash = getText("ContextMenu_Wash"),
        inside = getText("IGUI_Knox_VPInside"), actions = getText("IGUI_Knox_MenuActions"),
        kg = getText("IGUI_Knox_Kg"), plural = getText("IGUI_Knox_VPPlural"),
        thing1 = getText("IGUI_Knox_VPThing1"), thing2 = getText("IGUI_Knox_VPThing2"), thing5 = getText("IGUI_Knox_VPThing5"),
        dot = "  " .. string.char(183) .. "  ", dot1 = string.char(183),
        needs = getText("IGUI_Knox_VPNeeds"),
        -- (what Viewpoint adds to a locked door's action: Viewpoint_Interact, " [" .. EC_Locked .. "]")
        lockedTail = " [" .. getText("EC_Locked") .. "]",
    }
    STR.lockedCaps = T.upper(STR.locked)
    if Translator and Translator.getMoveableDisplayName then
        STR.moveable = Translator.getMoveableDisplayName("Moveable object")
        STR.scrapable = Translator.getMoveableDisplayName("Scrapable object")
    end
    -- Viewpoint's use key (0.1.7-rc3): what it does, by the game's text key it gives - Knox's
    -- own short words, the plate keeps its width (the author 2026-11-08, variant C)
    local hands = getText("IGUI_Knox_VPUseHands")
    STR.useOf = {ContextMenu_Eat = getText("IGUI_Knox_VPUseEat"), ContextMenu_Drink = getText("IGUI_Knox_VPUseDrink"),
                 ContextMenu_Wear = getText("IGUI_Knox_VPUseWear"), ContextMenu_Apply_Bandage = getText("IGUI_Knox_VPUseBandage"),
                 ContextMenu_Equip_Primary = hands, ContextMenu_Equip_Secondary = hands, ContextMenu_Equip_Two_Hands = hands}
    STR.other = getText("IGUI_Knox_MenuOther")
    STR.titles = {use = getText("IGUI_Knox_MenuUse"), act = getText("IGUI_Knox_MenuActions"),
                  move = getText("IGUI_Knox_MenuMove"), build = getText("IGUI_Knox_MenuBuild")}
    return STR
end

local function thingsWord(n)
    local s = strings()
    if s.plural == "ru" then
        local a, b = n % 10, n % 100
        if a == 1 and b ~= 11 then return s.thing1 end
        if a >= 2 and a <= 4 and (b < 12 or b > 14) then return s.thing2 end
        return s.thing5
    end
    return n == 1 and s.thing1 or s.thing5
end

local function round2(v) return math.floor(v * 100 + 0.5) / 100 end
local function kgText(w) return round2(w) .. " " .. strings().kg end

-- The keys, as the player has bound them in Viewpoint's options (asked now and
-- then: they may be changed with the game running)
local KEYS = {take = "F", all = "R", open = "Tab", place = "Z", use = "G"}
local keysMs = -1e9
local function keyName(id, fallback)
    local k = KnoxControls and KnoxControls.vpKeys and KnoxControls.vpKeys() or (Viewpoint and Viewpoint.Keys)
    if not k or not k.get or not k.display then return fallback end
    -- (the value first: a key Viewpoint could not give comes back as nothing at all, and
    -- display() with no argument is an error of its own - players' reports, 2026-11-05)
    local ok, s = pcall(function()
        local v = k.get(id)
        if v == nil or v == "" then return nil end
        return k.display(v)
    end)
    if not ok or type(s) ~= "string" or s == "" or s == "NONE" then return fallback end
    -- (the game's names are in capitals: "TAB" as "Tab", as the mockup has it)
    if #s > 1 and string.find(s, "^%u+$") then s = string.sub(s, 1, 1) .. string.lower(string.sub(s, 2)) end
    return s
end
local function keys(now)
    if now - keysMs < 1000 then return end
    keysMs = now
    KEYS.take = keyName("keys.lootTake", "F")
    KEYS.all = keyName("keys.lootTakeAll", "R")
    KEYS.open = keyName("keys.lootWindow", "Tab")
    -- (only a Viewpoint that has it, 0.1.7: asked of 0.1.6, its Java throws, and the game logs
    -- that past any pcall - an error every second for the players, 2026-11-05)
    if knoxVpPanelPlaceKey and knoxVpPanelPlaceKey() == true then
        KEYS.place = keyName("keys.lootPlace", "Z")
    end
    KEYS.hasUse = knoxVpPanelUseKey and knoxVpPanelUseKey() == true
    if KEYS.hasUse then
        KEYS.use = keyName("keys.lootUse", "G")
    end
end

--- The keys as bound now (the first run window's picture of the panel, 2026-11-17).
function KnoxCrosshair.keysNow() keys(getTimestampMs()) return KEYS end

-- Where its world comes from ---------------------------------------------------------
--
-- Everything the panel asks of the world goes through P.src: LIVE below - Viewpoint
-- (the Java part's knoxVpPanel*), the game's things, Knox's search and transfers - or
-- a news post's pretend cupboard (KnoxCrosshairDemo: the panel live in the news, the
-- author 2026-10-25: "an interactive window, as the posts before").

local LIVE = {}
LIVE.live = true   -- (the real one: the panel's size setting is for it - sizes)
P.LIVE = LIVE
P.src = LIVE

function LIVE.kind() return knoxVpPanelKind() end
function LIVE.containers() return knoxVpPanelContainers() end
function LIVE.loot() return knoxVpPanelLoot() end
function LIVE.locked() return knoxVpPanelLocked() end
function LIVE.square() return knoxVpPanelSquare() end
function LIVE.actions() return knoxVpPanelActions() end
function LIVE.actionLabel(i) return knoxVpPanelActionLabel(i) end
function LIVE.actionOn(i) return knoxVpPanelActionOn(i) end
function LIVE.actionsTitle() return knoxVpPanelActionsTitle() end
function LIVE.actionsVersion() return knoxVpPanelActionsVersion() end
-- (the function behind action i: Viewpoint keeps its actions in the order of its labels -
-- for the action's icon; nil with another Viewpoint)
local function vpAction(i)
    local list = ViewpointInteract and ViewpointInteract.actions
    local act = type(list) == "table" and list[i + 1] or nil
    return type(act) == "table" and act or nil
end
function LIVE.actionFn(i)
    local act = vpAction(i)
    return act and act.fn or nil
end
-- (Viewpoint's own first ones - "Enter Vehicle", "Open Door": on top, chosen at once)
function LIVE.actionFirst(i)
    local act = vpAction(i)
    return act ~= nil and act.first == true
end
-- (what Viewpoint never chooses by itself - knocking a wall down: only with the wheel; 0.1.7)
function LIVE.actionDeliberate(i)
    local act = vpAction(i)
    return act ~= nil and act.deliberate == true
end
-- (the sub menu it came from: Viewpoint leaves its name off the options of the one it
-- names the panel by - a TV's "Disassemble" read as the TV's name alone, the author 2026-10-29)
function LIVE.actionGroup(i)
    local act = vpAction(i)
    return act and type(act.group) == "string" and act.group or nil
end
-- (the car looked at at one of its seats' doors - its own panel with "Enter Vehicle":
-- Viewpoint's ViewpointInteract.harvestVehicle; nil for anything else. The trunk and the
-- hood make the same panel of the car, without "Enter Vehicle" - no key there: the
-- author's bench 2026-11-13, "на багажнике ключ не показывался")
function LIVE.vehicle()
    local V = ISVehicleMenu
    if not (V and V.onEnter) then return nil end
    for i = 0, knoxVpPanelActions() - 1 do
        local act = vpAction(i)
        if act and act.fn == V.onEnter and type(act.args) == "table" then
            local v = act.args[2]
            if v and instanceof(v, "BaseVehicle") then return v end
        end
    end
    return nil
end
-- (the car's key anywhere on the character - KnoxDashboard.carriedKey, bags and key rings too)
function LIVE.hasKey(player, v)
    local D = KnoxDashboard
    return D ~= nil and D.carriedKey ~= nil and D.carriedKey(player, v) ~= nil
end
-- (a locked door tried, as the game's interact key does: it rattles, the character finds it locked)
function LIVE.rattle()
    local obj = knoxVpPanelObject()
    local p = getSpecificPlayer(0)
    if not p or not obj then return end
    if instanceof(obj, "IsoDoor") or (instanceof(obj, "IsoThumpable") and obj:isDoor()) then obj:ToggleDoor(p) end
end
-- (what "Disassemble" needs, as the game's tooltip on it lists it - the skill "now/needed", the
-- tools, the parts, what stands in the way ("- Items on the surface"): {s, bad} each, its own
-- colours telling which is missing; nil when there is nothing to say. The author, 2026-10-29:
-- "as our right-click menu has it")
function LIVE.scrapNeeds(i)
    local act = vpAction(i)
    local v = act and act.args and act.args[2]
    local p = getSpecificPlayer(0)
    if type(v) ~= "table" or not v.moveProps or not p or not ISMoveableSpriteProps then return nil end
    local ok, info = pcall(function() return v.moveProps:getInfoPanelDescription(v.square, v.object, p, "scrap") end)
    if not ok or type(info) ~= "table" then return nil end
    local bhc = ISMoveableSpriteProps.bhc
    local br, bg, bb = bhc:getR() * 255, bhc:getG() * 255, bhc:getB() * 255
    local function isBad(c) return math.abs(c.r - br) < 2 and math.abs(c.g - bg) < 2 and math.abs(c.b - bb) < 2 end
    local skip = {[getText("IGUI_Name") .. ":"] = true, [getText("Tooltip_item_Weight") .. ":"] = true,
                  [getText("IGUI_ChanceToBreak") .. ":"] = true}
    local none, tool = getText("IGUI_None"), getText("IGUI_Tool") .. ":"
    local out = {}
    -- (the lines under a tool's, with no label, are tools that would do instead - one need, not
    -- "· 3 more"; had - the one the player has, by its name. The author's radio, 2026-10-29)
    local alt, slot = false, 0
    for _, line in ipairs(info) do
        local a, b = line[1], line[2]
        if a and a.txt ~= "" then alt = a.txt == tool end
        if b and a and a.txt == "" and alt then
        elseif b and a and not skip[a.txt] and b.txt ~= none then
            local s = b.txt
            if a.txt == tool then
                slot = slot + 1
                if not isBad(b) then
                    local ok2, it = pcall(function() return v.moveProps:hasScrapTool(p, slot == 2) end)
                    if ok2 and it and instanceof(it, "InventoryItem") then s = it:getDisplayName() end
                end
            end
            table.insert(out, {s = s, bad = isBad(b)})
        elseif not b and a and isBad(a) then
            table.insert(out, {s = string.gsub(a.txt, "^%- ", ""), bad = true})
        end
    end
    return #out > 0 and out or nil
end
-- Author 2026-12-30. Moveables invents these names for *any* unnamed
-- sprite. They can arrive raw, translated or after a group name.
local function realName(name)
    if type(name) ~= "string" or name == "" then return nil end
    local s = strings()
    if string.find(name, "Moveable[ _][Oo]bject") or string.find(name, "Scrapable[ _][Oo]bject")
        or (s.moveable and s.moveable ~= "" and string.find(name, s.moveable, 1, true))
        or (s.scrapable and s.scrapable ~= "" and string.find(name, s.scrapable, 1, true)) then return nil end
    return name
end

local function containerName(c)
    if not c then return nil end
    local name = c.getCustomName and realName(c:getCustomName())
    if name then return name end
    local kind = c:getType()
    name = kind and realName(getTextOrNull("IGUI_ContainerTitle_" .. kind))
    if name then return name end
    local display = c.getDisplayType and c:getDisplayType()
    if display and display ~= kind then return realName(getTextOrNull("IGUI_ContainerTitle_" .. display)) end
end

local function moveProps(obj)
    if not obj or not ISMoveableSpriteProps then return nil end
    local ok, props = pcall(ISMoveableSpriteProps.fromObject, obj)
    return ok and props or nil
end

-- Author 2026-12-30. Only beds default to sleep. BedType also describes
-- seats, so match the untranslated furniture name (including bunk beds).
function LIVE.isBed()
    local obj = knoxVpPanelObject()
    local sprite = obj and obj.getProperties and obj:getProperties()
    local name = sprite and sprite:has("CustomName") and sprite:get("CustomName")
    if not name then
        local props = moveProps(obj)
        name = props and props.name
    end
    if type(name) ~= "string" then return false end
    local kind = string.match(name, "([^ _]+)$")
    return kind == "Bed" or kind == "Beds"
end

-- Author 2026-12-30. Viewpoint can switch from a submenu title to the
-- current sprite's English name on opening. Use one sprite in both states
-- and the game's localized "Door" when that model has no translation.
local function doorName(obj)
    if not obj or not (instanceof(obj, "IsoDoor") or (instanceof(obj, "IsoThumpable") and obj:isDoor())) then return nil end
    local sprite = obj.getOpenSprite and obj:getOpenSprite()
    local props = sprite and sprite:getProperties()
    local raw
    if props and props:has("CustomName") then
        raw = props:get("CustomName")
        if props:has("GroupName") then raw = props:get("GroupName") .. " " .. raw end
    elseif not sprite then
        local move = moveProps(obj)
        raw = move and move.name
    end
    local name = raw and Translator and realName(Translator.getMoveableDisplayName(raw))
    if name and name ~= raw then return name end
    return getText("ContextMenu_Door_option")
end

function LIVE.doorTitle()
    return doorName(knoxVpPanelObject())
end

local function objectName(obj)
    local door = doorName(obj)
    if door then return door end
    local props = moveProps(obj)
    local raw = props and props.name
    local name = raw and raw ~= "" and Translator and realName(Translator.getMoveableDisplayName(raw))
    if name then return name end
    -- Check openings before the wall or fence flags on the same sprite.
    if instanceof(obj, "IsoWindowFrame") then
        return getText(obj:hasWindow() and "ContextMenu_Window" or "ContextMenu_Windows_Frame")
    end
    if instanceof(obj, "IsoWindow") or (obj.isWindow and obj:isWindow()) then return getText("ContextMenu_Window") end
    name = obj.getTileName and realName(obj:getTileName())
    if name then return name end
    if instanceof(obj, "IsoWorldInventoryObject") then
        local item = obj:getItem()
        name = item and realName(item:getName())
        if name then return name end
    end
    if instanceof(obj, "IsoWaveSignal") then
        local data = obj:getDeviceData()
        name = data and realName(data:getDeviceName())
        if name and name ~= "WaveSignalDevice" then return name end
    end
    name = obj.getContainer and containerName(obj:getContainer())
    if name then return name end
    if instanceof(obj, "IsoCurtain") then return getText("ContextMenu_Curtain") end
    if instanceof(obj, "IsoGenerator") then return getText("ContextMenu_Generator") end
    if instanceof(obj, "IsoBarbecue") then return getText("ContextMenu_BBQ") end
    if instanceof(obj, "IsoFireplace") then return getText("ContextMenu_Fireplace") end
    if instanceof(obj, "IsoCompost") then return getText("ContextMenu_Composter") end
    if instanceof(obj, "IsoHutch") then return getText("ContextMenu_Hutch") end
    if instanceof(obj, "IsoTrap") then return getText("ContextMenu_Trap") end
    if instanceof(obj, "IsoMannequin") then return Translator.getMoveableDisplayName("Mannequin") end
    if instanceof(obj, "IsoTelevision") then return getText("IGUI_Knox_VPTV") end
    if instanceof(obj, "IsoRadio") then return getText("IGUI_ItemType_Radio") end
    if instanceof(obj, "IsoLightSwitch") then return Translator.getMoveableDisplayName("Light Switch") end
    if instanceof(obj, "IsoBrokenGlass") then return Translator.getMoveableDisplayName("Broken Glass") end
    if instanceof(obj, "IsoDeadBody") then return getText("IGUI_ItemCat_Corpse") end
    if instanceof(obj, "IsoTree") then return getText("IGUI_Knox_VPTree") end
    if instanceof(obj, "IsoBarricade") then return getText("IGUI_Knox_VPBarricade") end
    local sprite = props and props.spriteProps
    if sprite and sprite:has("fuelAmount") then return getText("IGUI_GasPump") end
    if sprite and IsoFlagType and sprite:has(IsoFlagType.bed) then return getText("ContextMenu_Bed") end
    local fluid = obj.getFluidContainer and obj:getFluidContainer()
    name = fluid and realName(fluid:getTranslatedContainerName())
    if name then return name end
    if props and props.isWaterCollector then return getText("ContextMenu_WaterSource") end
    if props and props.isTable then return getText("IGUI_Knox_VPTable") end
    if obj.isStairsObject and obj:isStairsObject() then return getText("ContextMenu_Stairs") end
    if (obj.isHoppable and obj:isHoppable()) or (obj.isTallHoppable and obj:isTallHoppable()) then
        return getText("ContextMenu_MetalFence")
    end
    if obj.isWall and obj:isWall() then return getText("IGUI_Knox_VPWall") end
    if obj.isFloor and obj:isFloor() then return getText("ContextMenu_Floor") end
end

function LIVE.objectName(obj)
    obj = obj or knoxVpPanelObject()
    if not obj then return nil end
    local ok, name = pcall(objectName, obj)
    return ok and realName(name) or nil
end

-- Used by the header (also when locked) and every compartment in the list.
function LIVE.title(c)
    local title = realName(knoxVpPanelTitle(c))
    if title then return title end
    if not c then return getText("IGUI_ContainerTitle_floor") end
    return containerName(c) or LIVE.objectName(c.getParent and c:getParent()) or getText("IGUI_ItemType_Container")
end
-- (the thing of the player's an action is done to - "Wash: T-Shirt" - for its picture on the
-- row, as the right-click menu shows it; nil when none)
function LIVE.actionItem(i)
    local act = vpAction(i)
    local args = act and act.args or nil
    if type(args) ~= "table" then return nil end
    for j = 1, args.n or #args do
        local v = args[j]
        if v ~= nil and instanceof(v, "InventoryItem") then return v end
    end
    return nil
end
-- What the character is doing (a player's report, 2026-11-05): Viewpoint knows only the row
-- run last and gives it the progress of whatever is first in the queue, so "Wash yourself",
-- "Wash all clothing" one after the other showed the second while the first was being done.
-- Each action queued is remembered with its row, and the row of the first one is lit.
local function queueNow()
    local q = ISTimedActionQueue.getTimedActionQueue(getSpecificPlayer(0))
    return q and q.queue or nil
end
-- Use/equip can go through the game's own queue without a Knox transfer.
-- Read the active item once, independently of the wheel (author 2026-12-30).
function LIVE.currentItem()
    local q = queueNow()
    local cur = q and q[1]
    if not cur then return false end   -- skip walking stacks on idle frames
    if cur.knoxPanelLabel or not cur.action then return nil end
    local it = cur.item or cur.food or cur.clothing or cur.weapon
    if it then return it, KnoxGrid.useDelta(cur) end
end
function LIVE.actionProgress(i)
    local q = queueNow()
    local cur = q and q[1]
    local label = cur and cur.knoxPanelLabel
    if not label then return knoxVpPanelActionProgress(i) end
    if label ~= knoxVpPanelActionLabel(i) then return 0 end
    local p = cur.action and cur.action:getJobDelta() or 0
    return math.max(p, 0.001)   -- (just begun: its row is lit all the same)
end
-- (what the menu adds by "get up first" - all of a sink's washing - is one wait: what it runs is
-- queued when the wait ends, and takes the wait's row)
-- Leave earlier actions alone. Keeping the label on the action also releases
-- it with the queue, including after cancellation (audit, 2026-12-30).
local function queuedBefore()
    local q = queueNow()
    if not q or not q[1] then return nil end
    local before = {}
    for _, a in ipairs(q) do before[a] = true end
    return before
end
local function markQueued(label, before, ...)
    local q = queueNow()
    if not q then return ... end
    for _, a in ipairs(q) do
        if not a.knoxPanelLabel and not (before and before[a]) then
            a.knoxPanelLabel = label
            local after = a.onCompleteFunc
            if type(after) == "function" then
                a.onCompleteFunc = function(...)
                    local waiting = queuedBefore()
                    return markQueued(label, waiting, after(...))
                end
            end
        end
    end
    return ...
end
function LIVE.run(i)
    local label = knoxVpPanelActionLabel(i)
    local before = queuedBefore()
    knoxVpPanelRun(i)
    markQueued(label, before)
end
function LIVE.wheel() return knoxVpPanelWheel() end
function LIVE.pressed() return knoxVpPanelPressed() end
function LIVE.held() return knoxVpPanelHeld() end

function LIVE.isBag(it) return instanceof(it, "InventoryContainer") and it:getInventory() ~= nil end
function LIVE.weight(it) return KnoxGrid.weightOf(it) end
function LIVE.category(it) return T.categoryOf(it) end
-- (frozen, cooking, hot: the tile's colour as the inventory's - the author 2026-11-14)
function LIVE.color(it, c) return T.itemColor(it, c) end
function LIVE.icon(ui, it, x, y, a, s)
    if not P.classic then return T.itemIcon(ui, it, x, y, s, a) end
    ISInventoryItem.renderItemIcon(ui, it, x, y, a, s, s)
end
function LIVE.appearance(r)
    KnoxGridView.itemAppearance(r, r.item, r.items)
end

function LIVE.containerIcon(c)
    if not c then return (ContainerButtonIcons and ContainerButtonIcons.floor) or getTexture("media/ui/Container_Floor.png") end
    local t = ContainerButtonIcons and ContainerButtonIcons[c:getType()]
    return t or getTexture("media/ui/Container_Shelf.png")
end

function LIVE.groundItems(sq)
    local list = ArrayList.new()
    local objs = sq and sq:getWorldObjects()
    for i = 0, (objs and objs:size() or 0) - 1 do
        local it = objs:get(i):getItem()
        if it then list:add(it) end
    end
    return list
end

--- (the ground's things, counted for the signature: cheap)
function LIVE.groundCount(sq)
    local objs = sq and sq:getWorldObjects()
    return objs and objs:size() or 0
end

-- Knox's search (KnoxSearch): not seen yet, being searched, waiting its turn
function LIVE.unseen(it) return KnoxSearch ~= nil and T.on("inventory") and KnoxSearch.unseen(it) == true end
function LIVE.busy(c) return KnoxSearch ~= nil and T.on("inventory") and KnoxSearch.busy(c) end
function LIVE.needs(c)
    return KnoxSearch ~= nil and T.on("inventory") and KnoxSearch.needs(c)
        and (P.classic or c:getItems():size() > 0)
end
--- How far the thing being looked for in c is found (0..1).
function LIVE.searchFrac(c)
    local q = KnoxSearch.queue[KnoxSearch.done + 1]
    return (q and KnoxSearch.busy(c)) and math.min(1, KnoxSearch.spent / q.ms) or 1
end
function LIVE.searchSig()
    return KnoxSearch and (KnoxSearch.done + (KnoxSearch.container and 17 or 0)) or 0
end

local searchLayout, searchFor = nil, nil
local function leaveSearch()
    if searchFor and KnoxSearch and KnoxSearch.container == searchFor and not (KnoxScreen and KnoxScreen.instance) then
        KnoxSearch.leave()
    end
    searchLayout, searchFor = nil, nil
end

--- One container at a time, as Knox's: a bag looked into first, then what is
--- looked at, its containers in turn. Left (looked away), it waits, and goes
--- on from there (KnoxSearch keeps what it found).
function LIVE.search(player)
    if not KnoxSearch or not T.on("inventory") or not KnoxSearch.on() or KnoxSearch.waiting() then
        if searchFor then leaveSearch() end
        return
    end
    local want = nil
    for bag, st in pairs(P.bags) do
        if st.to and bag:getInventory() and LIVE.needs(bag:getInventory()) then want = bag:getInventory() break end
    end
    if not want then
        for _, c in ipairs(P.containers) do
            if LIVE.needs(c) then want = c break end
        end
    end
    if not want then
        if searchFor then leaveSearch() end
        return
    end
    if want ~= KnoxSearch.container or searchFor ~= want then
        -- (its grid, for the order things are found in: built once, when it starts)
        searchLayout, searchFor = KnoxGrid.build(want, player), want
    end
    if not P.classic and not P.scanItem and KnoxSearch.container == want then
        -- Resuming a paused search must not charge time spent folded.
        KnoxSearch.lastMs = getTimestampMs()
    end
    KnoxSearch.tick(want, searchLayout)
    local q = KnoxSearch.queue[KnoxSearch.done + 1]
    if not P.classic and KnoxSearch.busy(want) and q then
        return LIVE.searchFrac(want), q.lead or q.items[1], want
    end
end

-- Knox's transfers: a thing on its way (0..1), taken, stopped
function LIVE.pending(it)
    local _, p = KnoxGrid.pendingOf(it)
    return p
end

function LIVE.grab(player, items)
    if Knox and Knox.viewpointGrab then
        Knox.viewpointGrab(player, items)
    elseif ViewpointLoot and ViewpointLoot.take then
        for _, it in ipairs(items) do ViewpointLoot.take(player, it) end
    end
end

--- Viewpoint's place key (0.1.7): set the thing chosen down where it is aimed.
function LIVE.placeKey() return knoxVpPanelPlaceKey ~= nil and knoxVpPanelPlaceKey() == true end
function LIVE.placeable(it) return knoxVpPanelPlaceable ~= nil and knoxVpPanelPlaceable(it) == true end
function LIVE.place(player, it)
    if ViewpointLoot and ViewpointLoot.place then ViewpointLoot.place(player, it) end
end

--- Viewpoint's use key (0.1.7-rc3): eat, drink, wear, bandage or take in hand the thing
--- chosen - what it would do is the game's text key (nil: nothing).
function LIVE.useKey() return knoxVpPanelUseKey ~= nil and knoxVpPanelUseKey() == true end
function LIVE.useWords(it) return knoxVpPanelUseWords ~= nil and knoxVpPanelUseWords(getSpecificPlayer(0), it) or nil end
function LIVE.use(player, it, words)
    if ViewpointLoot and ViewpointLoot.use then ViewpointLoot.use(player, it, words) end
end

--- Stop a held take let go early: its transfer comes off the queue.
function LIVE.cancel(player, item)
    local rec = KnoxGrid.pending[item]
    if not rec then return end
    local q = ISTimedActionQueue.getTimedActionQueue(player)
    for _, step in ipairs(rec.steps) do
        local a = step.action
        if q and q.queue and q.queue[1] == a then
            pcall(a.forceStop, a)
        elseif q and q.removeFromQueue then
            pcall(q.removeFromQueue, q, a)
        end
    end
end

-- What is looked at -----------------------------------------------------------------

-- (the panel's state; made anew for each thing looked at)
P.rows = {}      -- the rows, top down (see build)
P.pick = {}      -- the rows the wheel can stop on
P.sel = 0        -- index into P.pick
P.bags = {}      -- a bag (its item) -> {to = open or not, k = 0..1}
P.groups = {}    -- a group of actions (its row's key) -> {to, k}
P.seen = {}      -- row key -> true: in the list before (a key new to it enters)
P.L = {}         -- the layout of this frame (heights, the list's window, the plate)

local function selectable(r)
    -- A washed item may already be in another row before the first fade frame.
    if r.kind == "item" then return not r.leaveMs and not r.closing end
    -- (a group opens whatever is in it, and the wheel goes along its rows, the grey ones too:
    -- it skipped them, out of a sink's list into the rows below, and what lay under the
    -- strips could not be reached - the author, 2026-11-05)
    return r.kind == "act" and (r.on or r.locked or r.grp ~= nil or r.gj ~= nil) and not r.closing
end

local function unseen(item)
    return P.src.unseen(item) == true
end

--- The things of a list, a row per kind (by name, as Viewpoint's), a bag a row
--- of its own. A search keeps the order of reveals for this visit.
--- `parent`: the bag they lie in (depth 1) or nil.
local function itemRows(out, items, container, depth, parent, player)
    local byName, list = {}, {}
    -- Author, 2026-12-29: take/use work on the first available item of a
    -- row. Identically named clean and contaminated items need separate rows.
    local cross = P.src.live and KnoxCrossed and KnoxCrossed.mode and KnoxCrossed
    local marked
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local shown = it and not it:isHidden()
        local unknown = shown and unseen(it)
        if shown and (not unknown or (P.expanded and not P.classic and P.scanSlots + #list < 5)) then
            local bag = depth == 0 and P.src.isBag(it)
            local name = it:getName(player) or "?"
            local risk
            if cross then risk = cross.tileRisk(it) end
            if risk and not bag and not marked then marked = {} end
            local group = risk and marked or byName
            if unknown then
                -- Reserve the final width before the first tick. Count each
                -- stack once, without creating a row the player could pick.
                if bag or group[name] == nil then
                    P.scanSlots = P.scanSlots + 1
                    if not bag then group[name] = false end
                end
            else
                local r = (not bag) and group[name]
                if not r then
                    if not bag and r == false then P.scanSlots = P.scanSlots - 1 end
                    r = {kind = "item", name = name, items = {}, n = 0, w = 0, item = it, depth = depth,
                         container = container, parent = parent, region = "list", lower = string.lower(name)}
                    -- (the key a row is known by while things come and go)
                    r.key = bag and it or ((parent and tostring(parent:getID()) or "") .. "|" .. tostring(container) .. "|" .. name)
                    if bag then
                        r.bag = it
                    else
                        if risk then r.key = "crossed|" .. r.key end
                        group[name] = r
                    end
                    if risk then r.crossed = true end
                    table.insert(list, r)
                end
                if risk ~= nil then r.crossWatch = true end
                table.insert(r.items, it)
                r.n = r.n + 1
                r.w = r.w + P.src.weight(it)
            end
        end
    end
    local order = container and P.findOrder and P.findOrder[container]
    KnoxSort(list, function(a, b)
        if order then
            local ai, bi = order[a.key], order[b.key]
            if ai ~= bi then return bi == nil or (ai ~= nil and ai < bi) end
            -- Two reveals can share a tick. The active cell goes first.
            if a.item ~= b.item and order.current then
                if a.item == order.current then return true end
                if b.item == order.current then return false end
            end
        end
        if a.lower == b.lower then return not a.crossed and b.crossed == true end
        return a.lower < b.lower
    end)
    for _, r in ipairs(list) do
        r.cat = r.crossed and cross.color or (P.classic and Classic.catColor(r.item) or nil)
        r.wtext = kgText(r.w)
        r.ntext = r.n > 1 and (TIMES .. r.n) or nil
        table.insert(out, r)
        if r.bag then
            local st = P.bags[r.bag]
            if st and st.k > 0 then
                local inv = r.bag:getInventory()
                local mark = #out
                itemRows(out, inv:getItems(), inv, 1, r.bag, player)
                -- (a bag closing: its things fold with it and can't be chosen)
                P.searchRows(out, inv, 1, r.bag, #out == mark)
                for j = mark + 1, #out do
                    if not st.to then out[j].closing = true end
                end
            end
        end
    end
end

--- The search's row of a list: being searched (the thing looked for), waiting
--- its turn (not searched yet) - or "empty" when there is nothing at all.
function P.searchRows(out, container, depth, parent, none)
    local key = "search|" .. tostring(container)
    -- An empty compartment is known at a glance, even if it has no
    -- search mark yet or its last item just left (author 2026-12-30).
    local canSearch = container and (P.classic or container:getItems():size() > 0)
    if canSearch and P.src.busy(container) then
        table.insert(out, {kind = "searching", key = key, depth = depth, parent = parent, container = container, region = "list"})
    elseif canSearch and P.src.needs(container) then
        table.insert(out, {kind = "unsearched", key = key .. "|w", depth = depth, parent = parent, container = container, region = "list"})
    else
        if none then
            table.insert(out, {kind = "empty", key = "empty|" .. tostring(container), depth = depth, parent = parent, region = "list"})
        end
        return
    end
    if not P.classic then
        P.findOrder = P.findOrder or {}
        P.findOrder[container] = P.findOrder[container] or {n = 0}
        P.findOrder[container].current = P.scanContainer == container and P.scanItem or nil
    end
end

-- (a world action's icon and group, by its name and the function behind it: kept - its
-- label is asked each build)
local actLook = {}

-- The rows left without an icon, written down while the test bench asks for it (the
-- author, 2026-10-29: find which actions lack Knox's icons) - knox_noicons.txt,
-- "what is looked at | the row", each once.
P.noIconLog = false
local logged = {}
function P.logNoIcons(on)
    P.noIconLog = on == true
    actLook, logged = {}, {}   -- (looked up anew: rows seen before are written too)
end

-- (`name`: looked up by it instead - a group's row by its own name, "Yourself" of "Wash: Yourself")
local function lookOf(label, i, name)
    local key = name and (label .. "|" .. name) or label
    local v = actLook[key]
    if not v then
        local icon, g = nil, nil
        local fn = P.src.actionFn and P.src.actionFn(i)
        if KnoxContextMenu and KnoxContextMenu.worldLook then icon, g = KnoxContextMenu.worldLook(name or label, fn) end
        v = {icon = icon or false, danger = g == "danger", g = g}
        actLook[key] = v
        if not icon and P.noIconLog and not logged[label] then
            logged[label] = true
            local f = KnoxStorage.writer("knox_noicons.txt", true)
            if f then
                f:write(tostring(P.src.actionsTitle() or "") .. " | " .. label .. "\r\n")
                f:close()
            end
        end
    end
    return v
end

local lockTex, lensTex, moreTex, keyTex, emptyTex
local function texOf(name)
    return getTexture("media/ui/knoxicons/menu_" .. name .. ".png")
end

-- The right-click menu's groups of a thing's actions, in its order, and their titles
-- (KnoxContextMenu, OBJECT_GROUPS); anything else is "Other"
local ACT_GROUPS = {"use", "act", "move", "build", "other"}
local IN_GROUP = {use = true, act = true, move = true, build = true}

--- What "Disassemble" needs, as the row shows it (the author approved the mockup
--- .claude/mockups/vp_scrap_v1.html, 2026-10-29): it can't be done - only what is
--- missing, "Needs:" before it (not by colour alone); it can - all it takes.
local function reqParts(needs, on)
    if not needs then return nil end
    local out = {}
    for _, p in ipairs(needs) do
        if on or p.bad then table.insert(out, {s = p.s, bad = p.bad}) end
    end
    if #out == 0 then return nil end
    if out[1].bad then out[1].s = strings().needs .. " " .. out[1].s end
    return out
end

--- A row that unfolds into `kids` (a sub menu's options, or "Other"'s): each of them with
--- the player's thing it is done to as its picture (the author, 2026-10-29: as the right-click
--- menu shows them), else its own icon.
local function groupRow(name, kids, key, icon)
    local look = lookOf(name, kids[1].index)
    local g, on = look.g, false
    for _, k in ipairs(kids) do
        on = on or k.on
        if not g then g = k.g end
        k.item = P.src.actionItem and P.src.actionItem(k.index) or nil
        k.icon = nil
        if not k.item then k.icon = lookOf(k.label, k.index, k.name ~= k.label and k.name or nil).icon or nil end
    end
    return {kind = "act", grp = key, name = name, kids = kids, on = on, icon = icon or look.icon or nil, g = g,
            key = key, region = "acts"}
end

--- A group's row and, while it is unfolded (or folding), its rows under it.
local function addGroup(rows, gr)
    table.insert(rows, gr)
    local st = P.groups[gr.key]
    if not st or (st.k <= 0 and not st.to) then return end
    st.n = #gr.kids
    st.top = math.max(0, math.min(st.top or 0, st.n - GRP_MAX))
    local many = P.classic and st.n > GRP_MAX
    if many then table.insert(rows, {kind = "gstrip", up = true, parent = gr.key, key = gr.key .. "|up", region = "acts"}) end
    for j, k in ipairs(gr.kids) do
        k.parent, k.gj, k.closing = gr.key, j, not st.to
        table.insert(rows, k)
    end
    if many then table.insert(rows, {kind = "gstrip", up = false, parent = gr.key, key = gr.key .. "|down", region = "acts"}) end
end

-- Keep the original label, key and index for selection and execution.
-- A dismantling submenu can refer to several objects on the same square.
local function actionName(r)
    if realName(r.name) then return r.name end
    local head, rest = string.match(r.name, "^(.-): (.+)$")
    if realName(rest) then return rest end
    local act = r.scrap and vpAction(r.index)
    local target = act and act.args and act.args[2]
    local obj = type(target) == "table" and target.object or nil
    local name = P.src.objectName and P.src.objectName(obj)
    if realName(head) then return name and (head .. ": " .. name) or head end
    if r.scrap then
        if r.parent and name then return name end
        return strings().disassemble
    end
    return name or (r.grp and strings().actions or strings().use)
end

-- Author 2026-12-30. Filter before grouping, keeping Viewpoint's original
-- indices. A batch needs enough water for every item, even if the menu
-- allows starting it. Other handlers keep the game's availability check.
local function washBlocked(i, fn, named, on)
    if named and not on then return true end
    local world = ISWorldObjectContextMenu
    if not fn or not world or P.src ~= LIVE then return false end
    local wrapped = ISContextMenu and fn == ISContextMenu.onGetUpAndThen
    if not wrapped and fn ~= world.onWashClothing and fn ~= world.onWashYourself then return false end
    local act = vpAction(i)
    local args = act and act.args
    local offset = wrapped and 2 or 0
    if wrapped then fn = type(args) == "table" and args[2] end
    if not fn then return false end
    if fn == world.onWashYourself then return not on end
    if fn ~= world.onWashClothing then return false end
    if not on then return true end
    if type(args) ~= "table" or not (ISWashClothing and ISWashClothing.GetRequiredWater) then return false end
    local sink, list, item = args[offset + 2], args[offset + 4], args[offset + 5]
    if not sink or not sink.getFluidAmount then return false end
    local water = sink:getFluidAmount()
    if type(list) == "table" then
        for _, it in ipairs(list) do
            water = water - ISWashClothing.GetRequiredWater(it)
            if water < 0 then return true end
        end
    elseif item then
        return water < ISWashClothing.GetRequiredWater(item)
    end
    return false
end

--- The actions' rows, as the right-click menu groups a thing's options (the author,
--- 2026-10-29: the mockup .claude/mockups/vp_groups_v1.html, without counts): titles
--- with two groups or more, "Other" then one row that unfolds, under a line; a sub
--- menu's options (Viewpoint glues them to its name: "Wash: Yourself") under one row
--- that unfolds; the dangerous ones red at the bottom, under a line.
local function actionRows(rows, na, titled)
    local s = strings()
    local firstAct = #rows + 1
    local tops, heads, bad, firsts = {}, {}, {}, {}
    local mechanics, bed, filteredWash
    local title = P.src.actionsTitle()
    P.titleIsGroup = false
    -- (the sub menu is an action - "Disassemble" - not the thing itself: its name back on its
    -- options; a window's own "Window" stays off them - "Window: Close Window", the author 2026-10-29)
    local isAction = nil
    for i = 0, na - 1 do
        local label = P.src.actionLabel(i) or ""
        local grp = P.src.actionGroup and P.src.actionGroup(i)
        if grp and grp == title then
            P.titleIsGroup = true
            if isAction == nil then
                local _, g = nil, nil
                if KnoxContextMenu and KnoxContextMenu.worldLook then _, g = KnoxContextMenu.worldLook(grp) end
                isAction = g ~= nil
            end
            if isAction and label ~= grp and string.sub(label, 1, #grp + 2) ~= grp .. ": " then label = grp .. ": " .. label end
        end
        -- a locked door (a house's, a car's): Viewpoint's "[Locked]" off the name - a red
        -- lock and "LOCKED" at the row's right instead (the author, 2026-10-29: the mockup
        -- .claude/mockups/vp_locked_v1.html, variant B)
        local locked = #label > #s.lockedTail and string.sub(label, -#s.lockedTail) == s.lockedTail
        if locked then label = string.sub(label, 1, #label - #s.lockedTail) end
        local look = lookOf(label, i)
        local r = {kind = "act", name = label, label = label, index = i, on = P.src.actionOn(i), icon = look.icon or nil,
                   danger = look.danger, g = look.g, locked = locked, key = "act|" .. i .. "|" .. label, region = "acts",
                   deliberate = P.src.actionDeliberate and P.src.actionDeliberate(i) or nil}
        local fn = P.src.actionFn and P.src.actionFn(i)
        -- (a car's doors opened or closed: under "Other" - first it is got into, the author 2026-10-29)
        if fn and ISVehicleMenu and (fn == ISVehicleMenu.onOpenDoor or fn == ISVehicleMenu.onCloseDoor) then r.g = "other" end
        -- (a radio's, a TV's "Device Options": what it is there for - on top, chosen at once; the author 2026-10-29)
        local device = fn ~= nil and ISRadioAndTvMenu ~= nil
            and (fn == ISRadioAndTvMenu.openRadioPanel or fn == ISRadioAndTvMenu.openTvPanel)
        r.scrap = fn ~= nil and ISDisassembleMenu ~= nil and fn == ISDisassembleMenu.disassemble
        if r.scrap and P.src.scrapNeeds then r.req = reqParts(P.src.scrapNeeds(i), r.on) end
        local head, rest = string.match(label, "^(.-): (.+)$")
        -- Outside beds leave Sleep to the wheel, even without a Rest row.
        -- A seated player's handler can be wrapped by onGetUpAndThen.
        local world = ISWorldObjectContextMenu
        local isRest = (fn and world and fn == world.onRest) or (rest or label) == s.rest
        local isSleep = (fn and world and fn == world.onSleep) or (rest or label) == s.sleep
        if bed == nil and (isRest or isSleep) then bed = P.src.isBed and P.src.isBed() or false end
        if washBlocked(i, fn, grp == s.wash or head == s.wash, r.on) then
            filteredWash = true
        elseif not mechanics and (label == s.mechanics or (fn and ISVehicleMenu and fn == ISVehicleMenu.onMechanic)) then
            -- Author 2026-12-30. Prefer the door, seat or trunk to mechanics.
            r.deliberate, mechanics = true, r
        elseif r.danger then
            table.insert(bad, r)
        elseif isRest or isSleep then
            r.name = rest or label
            if isSleep and not bed then r.deliberate = true end
            if (bed and isSleep) or (not bed and isRest) then
                table.insert(firsts, 1, r)
            else
                table.insert(firsts, r)
            end
        elseif device or (P.src.actionFirst and P.src.actionFirst(i)) then
            table.insert(firsts, r)
        elseif head then
            local gr = heads[head]
            if not gr then
                gr = {head = head, kids = {}}
                heads[head] = gr
                table.insert(tops, gr)
            end
            r.name = rest
            table.insert(gr.kids, r)
        else
            table.insert(tops, r)
        end
    end
    if #tops == 0 and #firsts == 0 and #bad == 0 and not mechanics then return end
    -- Keep a filtered Wash submenu even with one child. Its open key
    -- must not silently turn into a wash when the water level drops.
    local byGroup, present = {}, 0
    for j, e in ipairs(tops) do
        if e.kids then
            if #e.kids == 1 and not (filteredWash and e.head == s.wash) then
                e = e.kids[1]
                -- ("Disassemble: TV" - the thing looked at itself: "Disassemble", as the menu has it)
                e.name = e.scrap and e.label ~= e.name and string.sub(e.label, 1, #e.label - #e.name - 2) or e.label
            else
                e = groupRow(e.head, e.kids, "grp|" .. e.head)
            end
            tops[j] = e
        end
        local g = IN_GROUP[e.g] and e.g or "other"
        if not byGroup[g] then
            byGroup[g] = {}
            present = present + 1
        end
        table.insert(byGroup[g], e)
    end
    -- (titles as the menu's: two groups, or one under what is on top)
    local labelled = present >= 2 or (#firsts > 0 and present >= 1)
    if titled and not labelled then
        -- (one group under the things: its own title - "Actions" over a shelf's "Disassemble" read as
        -- nothing, the author 2026-10-29)
        local only = nil
        for _, g in ipairs(ACT_GROUPS) do if byGroup[g] then only = g end end
        table.insert(rows, {kind = "label", text = (present == 1 and s.titles[only]) or s.actions, key = "label|acts", region = "acts"})
    end
    for _, r in ipairs(firsts) do table.insert(rows, r) end
    -- (the first one locked - a car: what gets in instead right under it, "Smash Window";
    -- the author, 2026-10-29)
    if firsts[1] and firsts[1].locked and #bad > 0 then
        for _, r in ipairs(bad) do table.insert(rows, r) end
        bad = {}
    end
    for _, g in ipairs(ACT_GROUPS) do
        local list = byGroup[g]
        if list then
            if g == "other" and labelled then
                -- "Other": under a line; two or more in it - one row that unfolds (as the
                -- menu's folded "Other"), one - that row itself
                local flat = {}
                for _, e in ipairs(list) do
                    if e.kids then
                        for _, k in ipairs(e.kids) do
                            k.name = k.label
                            table.insert(flat, k)
                        end
                    else
                        table.insert(flat, e)
                    end
                end
                table.insert(rows, {kind = "sep", key = "sep|other", region = "acts"})
                if #flat > 1 then
                    if moreTex == nil then moreTex = texOf("more") or false end
                    addGroup(rows, groupRow(s.other, flat, "grp||other", moreTex or nil))
                else
                    table.insert(rows, flat[1])
                end
            else
                if labelled then table.insert(rows, {kind = "label", text = s.titles[g], key = "label|" .. g, region = "acts"}) end
                for _, e in ipairs(list) do
                    if e.kids then addGroup(rows, e) else table.insert(rows, e) end
                end
            end
        end
    end
    if mechanics then table.insert(rows, mechanics) end
    if #bad > 0 then
        if #rows >= firstAct then table.insert(rows, {kind = "sep", key = "sep", region = "acts"}) end
        for _, r in ipairs(bad) do table.insert(rows, r) end
    end
    for j = firstAct, #rows do
        local r = rows[j]
        if r.kind == "act" then r.name = actionName(r) end
    end
end

-- Disabled actions stay readable, including in a short inspection grid.
-- None may take the main key away from climbing or another game action.
local function automatic(r)
    return r and not r.deliberate and not r.danger and not r.inspect
end

--- The rows of what is looked at (made anew when what it holds changes - not
--- every frame: P.signature). The rows of the last build that are gone stay,
--- folding away, where they were.
function P.build(player)
    local loot = P.src.loot()
    P.loot = loot
    P.scanSlots = 0
    sizes()
    P.crossRevision = P.src.live and KnoxCrossed and KnoxCrossed.revision
    local old = P.rows
    local rows = {}
    local kind = P.src.kind()
    local cs = P.src.containers()
    local n = cs and cs:size() or 0
    local many = (kind == 0 and 1 or 0) + n > 1
    P.locked = P.src.locked()
    P.containers = {}
    -- the things: the ground's, then each container's (a fridge and its freezer under titles)
    if loot and not P.locked then
        if kind == 0 then
            local sq = P.src.square()
            if many then table.insert(rows, {kind = "label", text = P.src.title(nil) or "", key = "label|ground", region = "list"}) end
            local mark = #rows
            itemRows(rows, P.src.groundItems(sq), nil, 0, nil, player)
            if #rows == mark then table.insert(rows, {kind = "empty", key = "empty|ground", depth = 0, region = "list"}) end
        end
        for i = 0, n - 1 do
            local c = cs:get(i)
            table.insert(P.containers, c)
            if many then table.insert(rows, {kind = "label", text = P.src.title(c) or "", key = "label|" .. tostring(c), region = "list"}) end
            local mark = #rows
            itemRows(rows, c:getItems(), c, 0, nil, player)
            P.searchRows(rows, c, 0, nil, #rows == mark)
        end
    end
    -- A locked container still has a name and a picture, but no searchable contents.
    P.cover = P.containers[1] or (loot and n > 0 and cs:get(0)) or nil
    -- the actions: what can be done to it (Viewpoint's, as the world menu has them)
    local na = P.src.actions()
    P.titleIsGroup = false
    if na > 0 then
        -- "Empty" already sits in the header. Keep the per-container
        -- placeholders only when several compartments share the panel.
        if not P.classic and #rows == 1 and rows[1].kind == "empty" then rows[1] = nil end
        actionRows(rows, na, loot and #rows > 0)
    end
    -- what was in the list and is gone folds away where it was (a thing taken)
    if P.target == P.builtFor and T.animOn("anim.vp") then
        -- A shelf of hundreds used to scan the entire new list for every old
        -- row, again for every preceding row on removal. Link departing rows
        -- to their last live neighbour, then flatten once (audit, 2026-12-30).
        local keep, after, prev = {}, nil, false
        local now = getTimestampMs()
        for _, r in ipairs(rows) do if not keep[r.key] then keep[r.key] = r end end
        for _, r in ipairs(old) do
            local live = keep[r.key]
            -- (a bag's things folded with it are gone already: not folded once more)
            if not live and r.region == "list" and r.kind ~= "label" and not r.closing then
                if not r.leaveMs then r.leaveMs = now end
                if now - r.leaveMs < LEAVE_MS then
                    after = after or {}
                    after[r], after[prev] = after[prev], r
                    keep[r.key], prev = r, r
                end
            elseif live then
                -- A row already entering keeps its clock.
                live.enterMs, prev = r.enterMs, live
            end
        end
        if after then
            local merged = {}
            for i = 0, #rows do
                local r = rows[i] or false
                if r then merged[#merged + 1] = r end
                r = after[r]
                while r do
                    merged[#merged + 1] = r
                    r = after[r]
                end
            end
            rows = merged
        end
        -- a thing found (or put there) opens into the list
        for _, r in ipairs(rows) do
            if r.kind == "item" and not P.seen[r.key] and not r.leaveMs then r.enterMs = now end
        end
    end
    for _, r in ipairs(rows) do P.seen[r.key] = true end
    P.builtFor = P.target
    P.rows = rows
    -- the rows the wheel stops on; the choice stays on its row, or where it was
    local oldChoice = P.pick[P.sel]
    local key = oldChoice and oldChoice.key
    local was = oldChoice and oldChoice.label
    P.pick = {}
    local at = 0
    -- Author 2026-12-30. The current cell follows the finds of its
    -- compartment from the first frame, even before the search starts.
    P.scanAt = nil
    local waiting
    for _, r in ipairs(rows) do
        local active = selectable(r)
        if active and r.kind == "item" and r.container and P.findOrder then
            local order = P.findOrder[r.container]
            if order and not order[r.key] then
                order.n = order.n + 1
                order[r.key] = order.n
            end
        elseif not r.leaveMs and not r.closing and (r.kind == "searching" or r.kind == "unsearched") then
            waiting = waiting or #P.pick + 1
            if r.container == P.scanContainer then P.scanAt = #P.pick + 1 end
        end
        r.inspect = not P.classic and r.kind == "act" and not r.closing and not (r.on or r.grp or r.locked)
        if active or r.inspect then
            table.insert(P.pick, r)
            if r.key == key then at = #P.pick end
        end
    end
    P.scanAt = P.scanAt or waiting
    -- (a row gone from above - "Yourself" once clean: the rest are numbered anew, the choice
    -- stays on its own by the name; the author, 2026-11-05)
    if at == 0 and was then
        for i, r in ipairs(P.pick) do
            if r.label == was then at = i break end
        end
    end
    -- If the previous default becomes unavailable, move to an enabled
    -- neighbour. An explicitly inspected disabled tile stays selected.
    if at > 0 and P.pick[at].inspect and automatic(oldChoice) then at = 0 end
    if at == 0 then
        at = math.min(math.max(P.sel, 1), #P.pick)
        -- (not on what is done only on purpose, as Viewpoint: the nearest other row, or none
        -- chosen till the wheel turns - the take key on a wall knocks nothing down; 2026-11-04)
        local r = P.pick[at]
        if r and not automatic(r) then
            local near = 0
            for i = at + 1, #P.pick do
                if automatic(P.pick[i]) then near = i break end
            end
            for i = at - 1, 1, -1 do
                if near ~= 0 then break end
                if automatic(P.pick[i]) then near = i end
            end
            at = near
        end
    end
    P.sel = at
    if #P.pick < WRAP_MIN then P.L.wrapAt, P.L.wheelWrap, P.L.wrapK = nil, nil, nil end
end

-- (where a text's letters start and end, by their pixels - the dot set between them as the mockup's)
local function inkOf(font, s)
    local l, _, r = T.inkBox(font, s)
    return l, r
end

--- The parts of a row's second line as they fit in `room`: whole ones with a dot between
--- them; what doesn't fit - "· N more" after the last that does (red if anything missing is
--- among them); only a first part too long is cut with "...". Worked out once a build.
local function reqFit(r, room)
    local s = strings()
    local G = Z.DOT_G
    local dl, dr = inkOf(Z.fTile, s.dot1)
    local dotW = G + (dr - dl) + G
    local parts = r.req
    r.reqX, r.dotX = r.reqX or {}, r.dotX or {}
    r.reqN, r.reqCut, r.reqMore, r.reqMoreBad = 0, nil, nil, false
    local x = 0   -- (the first column after the last letters)
    for k, p in ipairs(parts) do
        local pl, pr = inkOf(Z.fTile, p.s)
        local more = #parts - k
        local plus = 0
        if more > 0 then
            local ml, mr = inkOf(Z.fTile, getText("IGUI_Knox_VPMore", more))
            plus = dotW + mr - ml
        end
        local dw = k > 1 and dotW or 0
        if x + dw + (pr - pl) + plus <= room then
            if k > 1 then
                r.dotX[k] = x + G - dl
                x = x + dotW
            end
            r.reqX[k] = x - pl
            x = x + pr - pl
            r.reqN = k
        else
            local from = k
            if k == 1 then
                local cut = T.fit(p.s, Z.fTile, room - plus)
                local cl, cr = inkOf(Z.fTile, cut)
                r.reqCut, r.reqX[1], r.reqN = cut, -cl, 1
                x = cr - cl
                from = 2
            end
            local n = #parts - from + 1
            if n > 0 then
                r.reqMore = getText("IGUI_Knox_VPMore", n)
                local ml = inkOf(Z.fTile, r.reqMore)
                r.moreDotX, r.moreX = x + G - dl, x + dotW - ml
                for j = from, #parts do if parts[j].bad then r.reqMoreBad = true end end
                x = r.moreX + T.measure(Z.fTile, r.reqMore)
            end
            break
        end
    end
    r.reqWidth = x
end

-- Store the parent title with the tile. The same item can belong to
-- the fridge, its freezer, or an unfolded bag inside one of them.
function P.measureNeed()
    if P.classic then return Classic.measureNeed() end
    P.w, P.needW = Z.MAXW, Z.MAXW
    local container, parent, parentName, bagRow
    for _, r in ipairs(P.rows) do
        if not r.leaveMs then
            if r.kind == "label" then container = r.region == "list" and r.text or nil end
            if r.parent then
                if r.parent == parent then r.inside = parentName end
            elseif r.kind == "item" then
                r.inside = container
            end
            if r.bag or r.grp then parent, parentName, bagRow = r.bag or r.grp, r.name, r end
            if r.parent and r.parent == parent and bagRow.bag and (r.kind == "empty" or r.kind == "searching" or r.kind == "unsearched") then
                bagRow.contents = r.kind == "empty" and strings().empty or strings().scan
            end
            if r.req then reqFit(r, P.w - 2 * Z.look.left) end
            if r.locked then
                if lockTex == nil then lockTex = texOf("lock") or false end
                r.icon = lockTex or r.icon
            end
        end
    end
end

-- The first container's icon and name also identify a locked target.
function P.head()
    local s = strings()
    local c1 = P.cover
    P.tex, P.icon = nil, nil
    if P.loot then
        P.title = P.src.title(c1) or (c1 and P.src.title(nil)) or ""
        P.tex = P.src.containerIcon(c1)
    else
        local title = P.src.doorTitle and P.src.doorTitle()
        if not title then
            title = realName(P.src.actionsTitle())
            if title == s.disassemble then title = nil end
            if (P.titleIsGroup or not title) and P.src.objectName then title = P.src.objectName() or title end
        end
        P.title = title or getText("IGUI_Controller_Interact")
        local first = nil
        for _, r in ipairs(P.rows) do if r.kind == "act" then first = r break end end
        P.icon = (first and first.icon) or texOf("here")
    end
    P.caps = T.upper(P.title)
    P.sub, P.badge = nil, nil
    P.keyHere = P.car ~= nil and P.carKey == true
    if P.locked then
        if lockTex == nil then lockTex = texOf("lock") or false end
        P.sub, P.badge = s.locked, lockTex
    elseif P.classic and P.loot then
        P.sub = "0"   -- the classic subheading reserves a line for count and weight
    elseif P.keyHere then
        if keyTex == nil then keyTex = texOf("key") or false end
        P.sub, P.badge = s.keyHere, keyTex
    end
end

-- The car's own panel: its key on the character? (the author 2026-11-13, variant C of
-- .claude/mockups/vp_panel_empty_key.html: "Key on hand" now beside the car's name - on the
-- car itself only, not on each of its containers). Looked for again every tenth of a second
-- with the signature, as the key can come and go while the panel stays.
local function carKey(player)
    local v = (not P.loot) and P.src.vehicle and P.src.vehicle() or nil
    local has = v ~= nil and P.src.hasKey ~= nil and P.src.hasKey(player, v) or false
    local changed = v ~= P.car or has ~= P.carKey
    P.car, P.carKey = v, has
    return changed
end

-- Input --------------------------------------------------------------------------------

P.hold = nil      -- {ms, row, started}: the take key held on a bag

local function chosen()
    return P.pick[P.sel]
end

local function grab(player, items) P.src.grab(player, items) end
local function pendingP(item) return P.src.pending(item) end

--- One thing of the row (not one already on its way).
local function takeOne(player, r)
    for _, it in ipairs(r.items) do
        if not pendingP(it) then
            grab(player, {it})
            return
        end
    end
end

--- Everything of the list the chosen row is in: the container's things, or the bag's.
local function takeAll(player)
    local r = chosen()
    local depth, parent = 0, nil
    if (P.expanded or P.classic) and r and r.kind == "item" then depth, parent = r.depth, r.parent end
    local list = {}
    for _, q in ipairs(P.rows) do
        if q.kind == "item" and not q.leaveMs and not q.closing and q.depth == depth and q.parent == parent then
            for _, it in ipairs(q.items) do
                -- R is still Take all with one item left. A row can contain
                -- both locked and unlocked copies (author's audit, 2026-12-30).
                if not pendingP(it) and (P.src ~= LIVE or KnoxActions.inTakeAll(it, player)) then
                    table.insert(list, it)
                end
            end
        end
    end
    if #list > 0 then grab(player, list) end
end

local function toggleBag(r)
    local st = P.bags[r.bag]
    if not st then
        st = {to = false, k = 0}
        P.bags[r.bag] = st
    end
    st.to = not st.to
    P.dirty = true
end

local function toggleGroup(r)
    local st = P.groups[r.grp]
    if not st then
        st = {to = false, k = 0}
        P.groups[r.grp] = st
    end
    st.to = not st.to
    P.dirty = true
end

local function cancel(player, item) P.src.cancel(player, item) end

--- A window's "Climb through" among the actions, when the chosen row opens or closes that
--- window: the take key held on it climbs, as the game's own key held at a window does - the
--- key is the panel's while it has a row chosen, so the game never sees it held (the author
--- 2026-11-08). The action's index, else nil.
local function climbFor(r)
    local W = ISWorldObjectContextMenu
    if not (W and W.onClimbThroughWindow and P.src.actionFn and r.index) then return nil end
    if P.src.actionFn(r.index) ~= W.onOpenCloseWindow then return nil end
    for i = 0, P.src.actions() - 1 do
        if P.src.actionFn(i) == W.onClimbThroughWindow and P.src.actionOn(i) then return i end
    end
    return nil
end

-- Only explicit inspection changes the level. Never perform a hidden
-- choice (including a deliberate action) when folding the grid.
function P.collapse()
    if P.hold and P.hold.started and pendingP(P.hold.row.bag) then
        cancel(P.src == LIVE and getSpecificPlayer(0) or nil, P.hold.row.bag)
    end
    P.expanded, P.openGridAt, P.hold = false, nil, nil
    P.sel = 0
    for i, r in ipairs(P.pick) do
        if not r.parent and automatic(r) then P.sel = i break end
    end
    P.placeKey(nil)
    P.useKey(nil)
end

local function expand(now)
    P.expanded, P.openGridAt = true, now
    if P.scan then P.dirty = true end
    if P.sel == 0 and #P.pick > 0 then P.sel = 1 end
end

local function input(player, now, wheel, pressed)
    wheel = wheel or P.src.wheel()
    pressed = pressed or P.src.pressed()
    if pressed == 1 or pressed == 2 or pressed == 4 then P.lastPress, P.pressAt = pressed, now end
    if not P.classic and not P.expanded and not P.hold then
        local first = chosen()
        -- Inspect before the first find, even on a stove with actions.
        if wheel ~= 0 and (#P.pick > 0 or P.scan) then
            expand(now)
            return
        elseif pressed == 1 and not P.locked and P.loot and (P.count > 0 or P.scan) then
            expand(now)
            return
        elseif pressed == 3 or pressed == 4 then
            return
        elseif pressed == 1 and first and first.grp then
            expand(now)
            if P.groups[first.grp] and P.groups[first.grp].to then return end
        end
    end
    if wheel ~= 0 and not P.hold and #P.pick > 0 then
        -- Author 2026-12-30. Only wrap at six selectable entries or more.
        -- Zero means no default choice. A search placeholder never counts.
        local before, n = P.sel, #P.pick
        local start = before == 0 and wheel < 0 and n + 1 or before
        if n < WRAP_MIN then
            P.sel = math.max(1, math.min(n, start + wheel))
        else
            P.sel = 1 + (start - 1 + n + (wheel % n)) % n
        end
        if P.sel ~= before then
            P.L.wheelTo = P.sel
            -- Only a real crossing needs the two-edge animation. Ordinary
            -- reverse steps and whole laps keep their usual motion.
            if before > 0 and wheel > 0 and P.sel < before then P.L.wheelWrap = 1
            elseif before > 0 and wheel < 0 and P.sel > before then P.L.wheelWrap = -1 end
        end
    end
    -- the take key held on a bag: past HOLD_MS the bag is taken; let go sooner,
    -- the bag opens (or folds)
    local h = P.hold
    if h and h.act then
        -- (a window's row: let go soon - the row's own action; held - climbed through)
        if not P.src.held() then
            P.hold = nil
            P.src.run(h.act)
        elseif now - h.ms >= HOLD_MS then
            P.hold = nil
            P.src.run(h.climb)
        end
    elseif h then
        if not P.src.held() then
            P.hold = nil
            if not h.started then
                toggleBag(h.row)
            elseif pendingP(h.row.bag) then
                if P.classic then P.retract = {key = h.row.key, p0 = pendingP(h.row.bag) or 0, ms = now} end
                cancel(player, h.row.bag)
            end
        elseif not h.started and now - h.ms >= HOLD_MS then
            h.started = true
            if P.classic then P.hints = nil end
            grab(player, {h.row.bag})
        end
    end
    if pressed == 0 or P.locked then return end
    local r = chosen()
    if pressed == 2 then
        if P.loot then takeAll(player) end
        return
    end
    if not r then return end
    -- (Viewpoint's use key: the same, with what it said it would do - P.useKey)
    if pressed == 4 then
        P.useKey(r)
        if r.kind == "item" and P.src.use and P.useWord and r == P.useRow then
            for _, it in ipairs(r.items) do
                if not pendingP(it) then
                    P.src.use(player, it, P.useWord)
                    break
                end
            end
        end
        return
    end
    -- (Viewpoint's place key: the thing chosen, what the Java part asked Lua about - P.frame)
    if pressed == 3 then
        P.placeKey(r)
        if r.kind == "item" and P.places and P.src.place then
            for _, it in ipairs(r.items) do
                if not pendingP(it) then
                    P.src.place(player, it)
                    break
                end
            end
        end
        return
    end
    if r.kind == "act" then
        if r.grp then toggleGroup(r)
        elseif r.on then
            local climb = not P.hold and climbFor(r)
            if climb then P.hold = {ms = now, act = r.index, climb = climb}
            else P.src.run(r.index) end
        elseif r.locked and P.src.rattle then P.src.rattle(r.index) end
    elseif r.kind == "item" then
        if r.bag and r.depth == 0 then
            if not P.hold then P.hold = {ms = now, row = r} end
        else
            takeOne(player, r)
        end
    end
end

--- The container of the chosen row, for Viewpoint's open-window key (KnoxMain):
--- a fridge's freezer when its row is chosen; a bag's thing - the container the bag is in.
function P.chosen()
    if not P.visible or P.pendingAt or not P.loot then return nil end
    local r = chosen()
    if not r or r.kind ~= "item" then return P.containers[1] end
    if r.depth > 0 then
        for _, q in ipairs(P.rows) do
            if q.bag == r.parent then return q.container end
        end
    end
    return r.container
end

-- Open bags and groups keep their search and expansion clocks in both levels.

local function animate(dt)
    -- bags open and close in BAG_MS
    for _, st in pairs(P.bags) do
        local to = st.to and 1 or 0
        if st.k ~= to then
            local step = T.animOn("anim.vp") and dt / BAG_MS or 1
            st.k = st.k + math.max(-step, math.min(step, to - st.k))
            if st.k == 0 then P.dirty = true end   -- (closed: its things leave the list)
        end
    end
    -- groups of actions the same
    for _, st in pairs(P.groups) do
        local to = st.to and 1 or 0
        if st.k ~= to then
            local step = T.animOn("anim.vp") and dt / BAG_MS or 1
            st.k = st.k + math.max(-step, math.min(step, to - st.k))
            if st.k == 0 then P.dirty = true end
        end
    end
end

-- Drawing ---------------------------------------------------------------------------------

-- (stencils one inside another: the list's window, a row opening in it. The game's
-- clips nest - each a level of the stencil inside the last, a clear takes one level
-- off and leaves its box a hole in the one outside: that box is painted back to the
-- outer level (repaintStencilRect, as KnoxDashboard's unclip). Set again instead, a
-- level was left on every frame and all after the list was cut away - the keys at
-- the foot, the first container's name: the author's screenshots, 2026-10-25)
local stencil, depth = {}, 0
local function pushClip(ui, x, y, w, h)
    if depth > 0 then
        local p = stencil[depth]
        local x2, y2 = math.min(x + w, p[1] + p[3]), math.min(y + h, p[2] + p[4])
        x, y = math.max(x, p[1]), math.max(y, p[2])
        w, h = math.max(0, x2 - x), math.max(0, y2 - y)
    end
    depth = depth + 1
    local e = stencil[depth]
    if not e then e = {} stencil[depth] = e end
    e[1], e[2], e[3], e[4] = x, y, w, h
    ui:setStencilRect(x, y, w, h)
end
local function popClip(ui)
    local e = stencil[depth]
    depth = depth - 1
    ui:clearStencilRect()
    if depth > 0 then ui:repaintStencilRect(e[1], e[2], e[3], e[4]) end
end

-- the hints at the foot: {key, label} pairs of this frame (filled in, not made anew)
local hintKeys, hintLabels = {}, {}
P.hintCount = 0

local function addHint(n, k, l)
    hintKeys[n + 1], hintLabels[n + 1] = k, l
    return n + 1
end

local function hints()
    local s = strings()
    local r = chosen()
    local n = 0
    -- Place and use are meaningful only when the player sees the item.
    local shown = P.expanded and r or nil
    P.placeKey(shown)
    P.useKey(shown)
    -- Author 2026-12-30. Keep the controls visible while waiting for
    -- a find. Never bind a key or read a verb from an undiscovered item.
    P.L.searchHints = P.expanded and not P.locked and P.loot and P.scan and not r
    if not P.locked and not P.expanded and P.loot and (P.count > 0 or P.scan) then
        n = addHint(n, KEYS.take, s.inspect)
        if P.count > 0 then n = addHint(n, KEYS.all, s.all) end
    elseif P.L.searchHints then
        n = addHint(n, KEYS.take, s.take)
        if KEYS.hasUse then n = addHint(n, KEYS.use, s.useItem) end
        n = addHint(n, KEYS.all, s.all)
    elseif not P.locked and r and r.kind == "item" and P.expanded then
        if r.bag and r.depth == 0 then
            local st = P.bags[r.bag]
            n = addHint(n, KEYS.take, (P.hold and P.hold.started) and s.take or (st and st.to) and s.fold or s.open)
        else
            n = addHint(n, KEYS.take, s.take)
        end
        if P.useWord then n = addHint(n, KEYS.use, s.useOf[P.useWord] or s.useOf.ContextMenu_Equip_Primary) end
        n = addHint(n, KEYS.all, s.all)
    elseif not P.locked and r and r.kind == "act" and (r.grp or r.on or r.locked) then
        local st = r.grp and P.groups[r.grp]
        local word = not P.expanded and r.name or (not r.grp and s.use) or (st and st.to and s.fold) or s.unfold
        n = addHint(n, KEYS.take, word)
    end
    for i = 1, n do P.shownKeys[i], P.shownLabels[i] = hintKeys[i], hintLabels[i] end
    for i = n + 1, P.hintCount do P.shownKeys[i], P.shownLabels[i] = nil, nil end
    P.hintCount = n
end
P.shownKeys, P.shownLabels, P.hintAt = {}, {}, {}

local function draw(ui, ox, oy, now)
    local L, z, a = P.L, Z.look, P.alpha
    if a <= 0.005 then return end
    if P.changedAt and (now - P.changedAt >= SWITCH_MS or not T.animOn("anim.vp")) then P.changedAt = nil end
    local ink = P.changedAt and 0.74 + 0.26 * M.smooth((now - P.changedAt) / SWITCH_MS) or 1
    -- Author 2026-12-31. Only the live inspection goes into the world.
    -- Its header is the pivot. Use the same projection for the last frame
    -- of the old target while the next pick settles, and during fade-out.
    local b = P.box or P.ghost
    if b and P.worldMode and P.src == LIVE and ui == P.layer and knoxVpSurfaceBegin and knoxVpSurfaceEnd then
        local freeze = P.pendingAt ~= nil or P.ghost ~= nil
        if (not freeze or b.world) and knoxVpSurfaceBegin(not b.world, freeze,
                ox + z.width * 0.5, oy + z.head * 0.5, z.width, z.surfaceH, z.worldScale) then
            b.world = true
            local ok, err = pcall(M.draw, ui, P, z, ox, oy, now, a * ink, T.animOn("anim.vp"), stencil[depth])
            knoxVpSurfaceEnd(ok)
            if not ok then error(err) end
            return
        end
    end
    M.draw(ui, P, z, ox, oy, now, a * ink, T.animOn("anim.vp"), stencil[depth])
end

--- (for a news demo: its clips are a level inside its view's)
P.pushClip, P.popClip = function(ui, x, y, w, h) pushClip(ui, x, y, w, h) end, function(ui) popClip(ui) end
--- (after an error: every level it had on taken off)
function P.clearClips(ui)
    for _ = 1, math.max(1, depth) do pcall(ui.clearStencilRect, ui) end
    depth = 0
end
P.sizes, P.Z, P.keys = sizes, Z, KEYS
P.chosenRow = function() return chosen() end

-- The frame -------------------------------------------------------------------------------

P.visible = false
P.ghost = nil    -- a plate left behind, never an input target
P.box = nil

-- (all a plate's own state: a news demo's plate swaps its own in for its frame - P.swap)
P.STATE = {"rows", "pick", "sel", "bags", "groups", "seen", "L", "w", "hold",
    "hintCount", "shownKeys", "shownLabels", "hintAt",
    "useWord", "useRow", "useMs", "uses", "placeRow", "places", "car", "carKey", "keyHere",
    "expanded", "openGridAt", "lastPress", "pressAt", "scan", "scanFrac", "openMs", "firstAt", "changedAt", "pendingAt", "sigMs", "dirty",
    "scanItem", "scanContainer", "scanAt", "scanSlots", "findOrder",
    "visible", "ghost", "box", "tobj", "tsq", "tkind", "target", "builtFor", "locked", "loot", "titleIsGroup",
    "containers", "cover", "tex", "icon", "badge", "title", "caps", "sub", "count", "countText", "needW", "alpha",
    "classic", "grow", "shownW", "retract", "hintsMs", "prevCount", "prevKeys", "prevLabels", "shownSlots", "prevSlots",
    "footTwo", "footRows", "col2", "roll", "marquee", "scroll", "hiY", "hiH", "hiA", "sumW", "subN", "hints",
    "sig", "ms", "src", "crossRevision", "refreshLoot"}

--- Swap the panel's state with `st`'s (twice: back as it was).
function P.swap(st)
    if st.metrics then
        Z, st.metrics = st.metrics, Z
        P.Z = Z
    end
    for _, k in ipairs(P.STATE) do
        P[k], st[k] = st[k], P[k]
    end
end

local function reset(now)
    P.rows, P.pick, P.sel, P.bags, P.groups, P.seen = {}, {}, 1, {}, {}, {}
    P.L = {}
    P.w, P.hold = nil, nil
    if P.classic then
        P.grow, P.roll, P.marquee = {}, {}, {}
        P.shownW, P.retract, P.hintsMs, P.hints = nil, nil, nil, nil
        P.prevCount, P.prevKeys, P.prevLabels = 0, {}, {}
        P.shownSlots, P.prevSlots, P.footTwo, P.col2, P.footRows = {}, {}, nil, nil, 1
        P.scroll, P.hiY, P.hiH, P.hiA = 0, 0, 0, 0
    end
    P.hintCount = 0
    P.shownKeys, P.shownLabels, P.hintAt = {}, {}, {}
    P.useWord, P.useRow, P.useMs = nil, nil, 0
    P.expanded, P.openGridAt, P.lastPress, P.pressAt, P.scan = false, nil, nil, nil, nil
    P.scanFrac = nil
    P.scanItem, P.scanContainer, P.scanAt, P.scanSlots, P.findOrder = nil, nil, nil, 0, nil
    P.firstAt, P.changedAt, P.pendingAt = now, nil, nil
    P.ghost, P.box = nil, nil
    P.openMs = now
    P.sigMs = 0
    P.refreshLoot = nil
    P.dirty = true
end

local function releaseTarget(now)
    if not P.target then return end
    if P.src == LIVE then leaveSearch() end
    reset(now)
    P.target, P.builtFor, P.cover, P.containers = nil, nil, nil, nil
    P.tobj, P.tsq, P.tkind, P.car, P.carKey = nil, nil, nil, nil, nil
    P.nextObj, P.nextSq, P.nextKind, P.keyHere = nil, nil, nil, nil
    P.firstAt, P.openMs, P.loot, P.locked = nil, nil, nil, nil
end

-- A remote transfer can replace a bag and all of its children while the
-- first and last ids and the item count used by signature() stay unchanged.
function P.contentsChanged()
    if P.visible and P.loot and P.src == LIVE then P.refreshLoot = true end
end

local function refreshBags()
    for _, r in ipairs(P.rows) do
        local c, bag = r.container, r.bag
        if bag and c and c.getItemWithID and not r.leaveMs then
            local current = c:getItemWithID(bag:getID())
            if current ~= bag then
                local st = P.bags[bag]
                P.bags[bag] = nil
                if P.hold and P.hold.row == r then P.hold = nil end
                if current and LIVE.isBag(current) and current:getFullType() == bag:getFullType() then
                    P.bags[current] = st
                    if P.findOrder then P.findOrder[bag:getInventory()] = nil end
                end
            end
        end
    end
end

--- A number that changes when what the panel shows does: the things in its
--- containers and open bags, the search, the actions - gathered anew by Viewpoint
--- (a stove turned on: "Turn on" became "Turn off", as many actions as before; the
--- author, 2026-10-29). (Cheap: sizes and ids.)
local function signature()
    local src = P.src
    local sig = (src.actions() * 7 + (src.locked() and 3 or 0) + (src.loot() and 1 or 0) + src.actionsVersion() * 131) % 1000000007
    local cs = src.containers()
    for i = 0, (cs and cs:size() or 0) - 1 do
        local items = cs:get(i):getItems()
        local n = items:size()
        sig = sig * 31 + n
        -- (an empty container is marked searched with nothing found: "Not searched yet" stood until
        -- the eyes moved away - a player's report, 2026-11-05)
        if src.needs(cs:get(i)) then sig = sig * 31 + 1 end
        if n > 0 then sig = sig * 31 + items:get(0):getID() + items:get(n - 1):getID() * 3 end
        sig = sig % 1000000007
    end
    if src.kind() == 0 then sig = sig * 31 + src.groundCount(src.square()) end
    for bag, st in pairs(P.bags) do
        if st.k > 0 and bag:getInventory() then sig = (sig * 31 + bag:getInventory():getItems():size()) % 1000000007 end
    end
    sig = (sig * 31 + src.searchSig()) % 1000000007
    return sig
end

-- A wash changes neither the container count nor its item IDs. Check the
-- live rows on Crossed's revision, including every copy in a stack.
local function crossedChanged()
    local cross = KnoxCrossed
    if not P.src.live or not cross or not cross.mode or P.crossRevision == cross.revision then return false end
    P.crossRevision = cross.revision
    for _, r in ipairs(P.rows) do
        if r.crossWatch and not r.leaveMs then
            for _, it in ipairs(r.items) do
                if cross.risk(it) ~= (r.crossed == true) then return true end
            end
        end
    end
    return false
end

local function sumUp()
    local n, w, scanning = 0, 0, false
    local pending, busy = false, false
    for _, r in ipairs(P.rows) do
        if not r.leaveMs and not r.closing then
            if r.depth == 0 and r.kind == "item" then n, w = n + r.n, w + r.w
            elseif r.kind == "searching" or r.kind == "unsearched" then
                scanning = true
                -- A bag opened inside a searched cupboard has its own search.
                if r.depth == 0 then
                    pending = true
                    if r.kind == "searching" then busy = true end
                end
            end
        end
    end
    P.count, P.scan = n, scanning
    if P.classic then P.sumW, P.countText = w, tostring(n) return end
    P.L.pendingSearch, P.L.busySearch = pending, busy
    P.countText = P.locked and strings().locked or (n > 0 and (n .. " " .. thingsWord(n)))
        or (scanning and strings().scan or strings().empty)
end

P.failed = false
P.owned = false

local function want()
    return not P.failed and KnoxCompat.vpHas("panel") and T.on("inventory") and T.switch("vp.panel")
end

P.reset = function(now) reset(now) end

-- A brief gap between objects keeps the last drawing, without advancing
-- search or accepting input. A longer look away fades the list in place.
function P.drawGhost(ui, now)
    if P.classic then return Classic.drawGhost(ui, now) end
    local b = P.ghost
    if not b then return end
    local age = now - b.ms
    if not T.animOn("anim.vp") or age >= LINGER_MS + OUT_MS then P.ghost = nil return end
    P.alpha = (b.alpha or 1) * (1 - M.smooth((age - LINGER_MS) / OUT_MS))
    draw(ui, b.x, b.y, now)
end

--- The take key the panel's (true) or the game's; told to the Java part only when it changes.
P.wants = nil
function P.wantKey(on)
    if on == P.wants then return end
    P.wants = on
    if knoxVpPanelWants then knoxVpPanelWants(on) end
end

--- The same for the place key: a thing chosen that Viewpoint can set down - in a bag
--- unfolded in the container too: the game takes it out of the bag (the author 2026-11-08,
--- "why no use and place for things in a bag's list"). Asked once per row chosen.
P.places, P.placeRow = nil, nil
function P.placeKey(r)
    if r ~= P.placeRow or r == nil then
        P.placeRow = r
        local on = r ~= nil and r.kind == "item" and not P.locked and P.src.placeable ~= nil
            and r.items[1] ~= nil and P.src.placeable(r.items[1])
        if on ~= P.places then
            P.places = on
            if P.src == LIVE and knoxVpPanelPlaces then knoxVpPanelPlaces(on) end
        end
    end
end

--- The same for the use key: what it does with the thing chosen (the game's text key, nil:
--- nothing). Asked as the row changes and again twice a second: eating hangs on hunger,
--- a bandage on a wound.
P.useWord, P.useRow, P.useMs, P.uses = nil, nil, 0, nil
function P.useKey(r)
    local now = P.ms or 0   -- (this frame's, P.frame)
    if r == P.useRow and r ~= nil and now - P.useMs < 500 then return end
    P.useRow, P.useMs = r, now
    local w = nil
    if r ~= nil and r.kind == "item" and not P.locked and P.src.useWords ~= nil and r.items[1] ~= nil then
        w = P.src.useWords(r.items[1])
    end
    P.useWord = w
    local on = w ~= nil
    if on ~= P.uses then
        P.uses = on
        if P.src == LIVE and knoxVpPanelUses then knoxVpPanelUses(on) end
    end
end

-- Classic Viewpoint layout (Steam fix3, author 2026-12-29). Keep its own sizes, animation and scrolling
-- in one scope. Shared UI clipping, keys and row data also work in the live settings/news demo.
do

local EDGE = {r = 0x4a / 255, g = 0x4f / 255, b = 0x4f / 255}    -- the plate's frame (as the menus')
local HOVER = {r = 0x23 / 255, g = 0x27 / 255, b = 0x2a / 255}   -- under the chosen row
local RED = {r = 0xd9 / 255, g = 0x8a / 255, b = 0x7c / 255}     -- a dangerous action, "Locked"
local BLACK = {r = 0, g = 0, b = 0}

local UNFOLD_MS, FOLD_MS, SHOW_MS = 170, 130, 110
local ENTER_MS, HINT_MS, RETRACT_MS = 220, 200, 120

function Classic.sizes(fitScale)
    -- (the panel's own size in the settings, Viewpoint's Loot Menu: the author 2026-11-13 -
    -- the live panel only, the news' demo of it keeps its frame)
    local k = fitScale or (P.src and P.src.fitScale) or ((P.src and P.src.live and T.look) and T.look("vp.scale") / 100 or 1)
    local c = T.cell * k
    if Z.cell == c and Z.java == T.javaFonts and Z.font == T.fontText and not Z.unified then return end
    Z.unified = false
    local s = c / 48
    local function px(n) return math.max(1, math.floor(n * s + 0.5)) end
    Z.cell, Z.java, Z.font = c, T.javaFonts, T.fontText
    -- its fonts: Knox's at its size (the game's fonts, without Knox's, stay as they are)
    if k == 1 or not T.javaFonts then
        Z.fText, Z.fHead, Z.fTile = T.fontText, T.fontHeader, T.fontTile
    else
        Z.fText, Z.fHead, Z.fTile = T.makeFont("body", c * 0.31), T.makeFont("title", c * 0.42), T.makeFont("head", c * 0.25)
    end
    Z.GAP, Z.M, Z.ROW, Z.LABEL, Z.SEP = px(8), px(7), px(32), px(32), px(11)
    Z.L = Z.GAP + Z.M
    Z.CELL, Z.IC, Z.AIC = px(26), px(22), px(17)
    Z.TX = Z.L + Z.CELL + px(10)
    Z.MINW, Z.MAXW, Z.MAXV, Z.STRIP = px(260), px(340), 8, px(14)
    Z.KH, Z.HINT_GAP, Z.HINT_ROW = px(20), px(16), px(6)
    Z.GROW_H, Z.GROW_CELL = px(6), px(4)
    Z.IND, Z.CHEV = px(20), px(26)
    Z.AWAY, Z.SRC = px(48), px(18)        -- from the crosshair (as Viewpoint's); the square it unfolds from
    Z.PH_SUB, Z.PH = px(7) * 2 + px(43), px(7) * 2 + px(26)   -- the header with a line under the name, without
    Z.P5, Z.P10, Z.P16, Z.P40 = px(5), px(10), px(16), px(40)   -- a few of the mockup's small gaps
    -- (a row with a line under its name - what "Disassemble" needs: 9 over the capitals, 7 between
    -- the lines, 9 under; the dot between the parts 4 off their letters - .claude/mockups/vp_scrap_v1.html)
    Z.R9, Z.R7, Z.DOT_G = px(9), px(7), px(4)
    -- (the chosen row's name a size up: 15 -> 17)
    Z.big = T.javaFonts and T.makeFont("body", c * 0.31 + 2 * s) or Z.fText
    P.dirty = true   -- (a new size: the rows and the width measured again)
end

local function ease(k)
    if k < 0.5 then return 2 * k * k end
    local v = -2 * k + 2
    return 1 - v * v / 2
end

function Classic.catColor(item)
    local c = T.category[P.src.category(item)] or T.category.misc
    return P.src.color and P.src.color(item, c) or c
end
local frameOf = {}   -- a category's tile frame: its colour, lighter (as a tile's in the mockup)
local function tileEdge(cat)
    local f = frameOf[cat]
    if not f then
        f = T.mix(cat, {r = 1, g = 1, b = 1}, 0.3)
        frameOf[cat] = f
    end
    return f
end

local function capH(font)
    local _, t, _, b = T.inkBox(font, "H")
    return b - t
end

function Classic.measureNeed()
    local s = strings()
    local need = Z.MINW
    local ph = P.hasSub() and Z.PH_SUB or Z.PH
    local cell = ph - 2 * Z.M
    need = math.max(need, Z.GAP * 2 + Z.M * 2 + Z.P10 + cell + T.measure(Z.fHead, P.title or ""))
    local hasItem, hasBag, hasAct, hasGrp = false, false, false, false
    for _, r in ipairs(P.rows) do
        if r.kind == "item" and not r.leaveMs then
            hasItem = true
            if r.bag then hasBag = true end
            local tail = (r.ntext and (Z.P5 + T.measure(Z.fText, r.ntext)) or 0) + Z.P16 + T.measure(Z.fText, r.wtext)
                + (r.bag and Z.CHEV or 0)
            r.tail = math.ceil(tail)
            need = math.max(need, Z.TX + (r.depth > 0 and Z.IND or 0) + math.ceil(T.measure(Z.big, r.name)) + r.tail + Z.L + 1)
            -- (a bag's things count whether it is open or not: the plate doesn't widen as it opens)
            if r.bag and r.depth == 0 then
                local items = r.bag:getInventory():getItems()
                for i = 0, items:size() - 1 do
                    local it = items:get(i)
                    need = math.max(need, Z.TX + Z.IND + math.ceil(T.measure(Z.big, it:getName() or "")) + Z.P16
                        + math.ceil(T.measure(Z.fText, kgText(P.src.weight(it)))) + Z.L + 1)
                end
            end
        elseif r.kind == "act" then
            hasAct = true
            if r.req then
                -- (the line under it whole: the plate takes it, up to its widest)
                local s1 = strings()
                local dl, dr = inkOf(Z.fTile, s1.dot1)
                local w = 0
                for k, p in ipairs(r.req) do
                    local pl, pr = inkOf(Z.fTile, p.s)
                    w = w + (k > 1 and (2 * Z.DOT_G + dr - dl) or 0) + pr - pl
                end
                need = math.max(need, Z.TX + (r.parent and Z.IND or 0) + w + Z.L)
            end
            need = math.max(need, Z.TX + (r.parent and Z.IND or 0) + T.measure(Z.fText, r.name) + Z.L
                + (r.grp and Z.CHEV or 0) + (r.locked and (Z.P10 + T.measure(Z.fTile, s.lockedCaps)) or 0))
            -- (a group's rows count whether it is unfolded or not: the plate doesn't widen as it unfolds)
            if r.grp then
                hasGrp = true
                for _, k in ipairs(r.kids) do
                    need = math.max(need, Z.TX + Z.IND + T.measure(Z.fText, k.name) + Z.L
                        + (k.locked and (Z.P10 + T.measure(Z.fTile, s.lockedCaps)) or 0))
                end
            end
        elseif r.kind == "label" then
            need = math.max(need, Z.L + T.measure(Z.fTile, T.upper(r.text)) + Z.P40 + Z.L)
        elseif r.kind == "searching" or r.kind == "unsearched" or r.kind == "empty" then
            if r.kind ~= "empty" then hasItem = true end
            need = math.max(need, Z.TX + T.measure(Z.fText, s[r.kind]) + Z.L)
        end
    end
    if P.sub then
        -- (the key's picture before "Key on hand")
        local pic = P.keyHere and (math.floor(Z.P10 * 1.5 + 0.5) + Z.P5) or 0
        need = math.max(need, Z.GAP * 2 + Z.M * 2 + Z.P10 + cell + pic + T.measure(Z.fTile, P.sub))
    end
    -- (as wide as the widest hints it can show: the chosen row changes them)
    local win = P.canOpen() and (Z.HINT_GAP + P.hintW(KEYS.open, s.open)) or 0
    -- (a container with things, and Viewpoint's place key: four keys, in two lines and two
    -- columns - they did not fit one line within the plate's width. Always two lines there,
    -- each key in its place: the plate keeps its height as the choice moves; the author's
    -- pick, 2026-11-04, the mockup .claude/mockups/vp_panel_g_variants.png, B)
    -- (and its use key, 0.1.7-rc3: three lines, the thing's keys on the left - take, use,
    -- place - the container's on the right; the author's pick 2026-11-08, the mockup
    -- .claude/mockups/vp_panel_use_variants.png, C)
    local useKey = P.src.useKey ~= nil and P.src.useKey()
    P.footTwo = (hasItem and P.canOpen() and ((P.src.placeKey ~= nil and P.src.placeKey()) or useKey)) and true or false
    P.footRows = P.footTwo and (useKey and 3 or 2) or 1
    if P.footTwo then
        local col1 = math.max(P.hintW(KEYS.take, s.take), P.hintW(KEYS.place, s.place))
        if useKey then
            -- (as wide as its longest word: the plate doesn't widen as the choice moves)
            col1 = math.max(col1, P.hintW(KEYS.use, s.useItem))
            for _, w in pairs(s.useOf) do col1 = math.max(col1, P.hintW(KEYS.use, w)) end
        end
        if hasBag then col1 = math.max(col1, P.hintW(KEYS.take, s.peek), P.hintW(KEYS.take, s.fold)) end
        if hasAct then col1 = math.max(col1, P.hintW(KEYS.take, s.use)) end
        if hasGrp then col1 = math.max(col1, P.hintW(KEYS.take, s.unfold), P.hintW(KEYS.take, s.fold)) end
        P.col2 = math.ceil(col1) + Z.HINT_GAP
        need = math.max(need, Z.L + P.col2 + math.max(P.hintW(KEYS.all, s.all), P.hintW(KEYS.open, s.open)) + Z.L)
    elseif hasItem then
        need = math.max(need, Z.L + P.hintW(KEYS.take, s.take) + Z.HINT_GAP + P.hintW(KEYS.all, s.all) + win + Z.L)
        if hasBag then
            for _, l in ipairs({s.peek, s.fold}) do
                need = math.max(need, Z.L + P.hintW(KEYS.take, l) + Z.HINT_GAP + P.hintW(KEYS.all, s.all) + win + Z.L)
            end
        end
    end
    if hasAct and not P.footTwo then need = math.max(need, Z.L + P.hintW(KEYS.take, s.use) + win + Z.L) end
    if hasGrp and not P.footTwo then
        need = math.max(need, Z.L + P.hintW(KEYS.take, s.unfold) + win + Z.L, Z.L + P.hintW(KEYS.take, s.fold) + win + Z.L)
    end
    P.needW = math.min(Z.MAXW, math.max(Z.MINW, math.ceil(need)))
    Z.CAP1, Z.CAP2 = capH(Z.fText), capH(Z.fTile)
    Z.REQ = Z.R9 + Z.CAP1 + Z.R7 + Z.CAP2 + Z.R9
    for _, r in ipairs(P.rows) do
        if r.req then reqFit(r, P.needW - Z.TX - Z.L - (r.parent and Z.IND or 0)) end
    end
end

function P.hintW(key, label)
    return T.keyW(key, Z.fTile) + 6 + math.ceil(T.measure(Z.fText, label))
end

function P.hasSub()
    return P.sub ~= nil
end

function P.canOpen()
    return P.loot and not P.locked
end

local function bagK(r)
    if r.depth == 0 or not r.parent then return 1 end
    local st = P.bags[r.parent]
    return st and st.k or 0
end

local function rowFull(r)
    if r.kind == "item" then return Z.ROW + Z.GROW_H * (P.grow[r.key] or 0) end
    if r.kind == "label" then return Z.LABEL end
    if r.kind == "sep" then return Z.SEP end
    if r.req then return Z.REQ or Z.ROW end
    return Z.ROW
end

local function layout(now, dt)
    local L = P.L
    local rows = P.rows
    -- heights: a row entering opens to its height, one leaving folds, a bag's
    -- things open and close with it; whole pixels by the running sum (rounded
    -- each on its own, the rows summed to a pixel more or less and the plate
    -- shook - the author's video, 2026-10-25)
    local acc, listH, baseH, labels = 0, 0, 0, false
    for _, r in ipairs(rows) do
        if r.region == "list" then
            local full = rowFull(r)
            local k = ease(bagK(r))
            local hf = full
            if r.leaveMs then
                r.leave = math.min(1, (now - r.leaveMs) / LEAVE_MS)
                hf = full * (1 - ease(r.leave))
            elseif r.enterMs then
                r.enter = math.min(1, (now - r.enterMs) / ENTER_MS)
                if r.enter >= 1 then r.enter, r.enterMs = nil, nil else hf = full * ease(r.enter) end
            end
            hf = hf * k
            r.full = full
            local a = math.floor(acc + 0.5)
            acc = acc + hf
            r.h = math.floor(acc + 0.5) - a
            r.y = a
            listH = listH + r.h
            if r.kind == "label" then labels = true end
            -- (where the rows are going, for the scroll's decision: a row growing,
            -- a bag opening or closing must not flip it)
            if r.closing then
            elseif r.leave then baseH = baseH + math.min(r.h, Z.ROW)
            elseif r.kind == "label" or r.kind == "sep" then baseH = baseH + r.h
            else baseH = baseH + Z.ROW end
        end
    end
    -- scrolled or not; u runs between them so the list opens out smoothly
    local maxList = Z.MAXV * Z.ROW + (labels and Z.LABEL or 0)
    local limit = L.wasClip and ((Z.MAXV - 1) * Z.ROW + 2 * Z.STRIP) or maxList
    local wantClip = baseH > limit
    L.wasClip = wantClip
    local to = wantClip and 0 or 1
    L.u = L.u == nil and to or (L.u + (to - L.u) * (1 - math.exp(-dt / 70)))
    if math.abs(L.u - to) < 0.01 then L.u = to end
    local u = L.u
    local clipped = u < 1
    local strip = math.floor(Z.STRIP * (1 - u) + 0.5)
    local ph = P.hasSub() and Z.PH_SUB or Z.PH
    local first = rows[1]
    local y = Z.GAP + ph + ((first and first.kind == "label") and math.floor(3 * u + Z.GAP * (1 - u) + 0.5) or Z.GAP)
    if not first then y = Z.GAP + ph end
    local CAPR = (Z.MAXV - 1) * Z.ROW + Z.GROW_H + 2 * Z.STRIP
    local goal = baseH + Z.GROW_H
    local regionH
    if not clipped then regionH = listH
    elseif wantClip then regionH = math.min(listH, CAPR)
    else regionH = math.min(listH, math.floor(CAPR + math.max(0, math.min(listH, goal) - CAPR) * u + 0.5)) end
    L.ph, L.cell = ph, ph - 2 * Z.M
    L.clipped, L.strip, L.listH = clipped, strip, listH
    L.regionY, L.regionH = y, regionH
    L.viewY = clipped and (y + strip) or y
    L.viewH = clipped and (regionH - 2 * strip) or listH
    -- (scrolled: whole rows in the window)
    local maxScroll = 0
    if clipped then
        for _, r in ipairs(rows) do
            if r.region == "list" and r.y >= listH - L.viewH then maxScroll = r.y break end
        end
    end
    L.maxScroll = maxScroll
    y = y + regionH
    -- (a group's rows open and close with it, GRP_MAX of them at most - the rest under its
    -- strips, the window following the choice; whole pixels by the running sum, as the list's)
    local r0 = chosen()
    local st0 = r0 and r0.gj and P.groups[r0.parent]
    if st0 then
        if r0.gj <= st0.top then st0.top = r0.gj - 1
        elseif r0.gj > st0.top + GRP_MAX then st0.top = r0.gj - GRP_MAX end
    end
    acc = y
    for _, r in ipairs(rows) do
        if r.region == "acts" then
            local hf = rowFull(r)
            if r.parent then
                local st = P.groups[r.parent]
                local k = st and ease(st.k) or 0
                if r.kind == "gstrip" then hf = Z.STRIP * k
                elseif st and st.n > GRP_MAX and (r.gj <= st.top or r.gj > st.top + GRP_MAX) then hf = 0
                else hf = hf * k end
            end
            local a = math.floor(acc + 0.5)
            acc = acc + hf
            r.y = a
            r.h = math.floor(acc + 0.5) - a
        end
    end
    y = math.floor(acc + 0.5)
    L.hasFoot = P.hintCount > 0
    L.footY = L.hasFoot and (y + Z.GAP) or nil
    -- (+1: the plate's frame takes a pixel of the gap under the keys - 8 over them, 8 under;
    -- the critic's measure, the author's yes 2026-11-08)
    if L.hasFoot then L.H = L.footY + 1 + Z.GAP + Z.KH + Z.GAP + 1 + ((P.footRows or 1) - 1) * (Z.KH + Z.HINT_ROW)
    elseif #rows > 0 then L.H = y + Z.GAP
    else L.H = Z.GAP + ph + Z.GAP end
end

--- The scroll that shows the chosen row (about the middle, on a whole row).
local function scrollFor(r, scroll)
    local L = P.L
    if not r or r.region ~= "list" or not L.clipped then return 0 end
    -- (aimed at the row as it will settle, grown: aimed at rows still growing,
    -- the target jumped and the list jerked back when scrolled fast - 2026-10-25)
    local h = Z.ROW + Z.GROW_H
    local want = r.y - (L.viewH - h) / 2
    local sc = 0
    for _, q in ipairs(P.rows) do
        if q.region == "list" and q.y <= want then sc = q.y end
    end
    sc = math.min(sc, L.maxScroll)
    if r.y + h > sc + L.viewH then
        for _, q in ipairs(P.rows) do
            if q.region == "list" and q.y >= r.y + h - L.viewH then sc = q.y break end
        end
    end
    if r.y < sc then sc = r.y end
    return sc
end

local function grow(dt)
    -- the chosen row grows, the one it left shrinks back (exp, 60 ms); the growth
    -- shared out so it sums to one row's: the list keeps its height
    local kg = T.animOn("anim.vp") and (1 - math.exp(-dt / 60)) or 1
    local r0 = chosen()
    local sum = 0
    for _, r in ipairs(P.rows) do
        if r.kind == "item" then
            local g0 = P.grow[r.key] or 0
            local to = (r == r0 and not r.leaveMs) and 1 or 0
            local g = g0 + (to - g0) * kg
            P.grow[r.key] = g
            sum = sum + g
        end
    end
    if r0 and r0.kind == "item" and sum > 0 then
        for _, r in ipairs(P.rows) do
            if r.kind == "item" then P.grow[r.key] = P.grow[r.key] / sum end
        end
    end
    -- the plate's width eases to the new one (exp, 70 ms)
    local kw = T.animOn("anim.vp") and (1 - math.exp(-dt / 70)) or 1
    P.w = P.w == nil and P.needW or (P.w + (P.needW - P.w) * kw)
    if math.abs(P.w - P.needW) < 0.3 then P.w = P.needW end
    -- the weight in the header runs to the new one
    P.shownW = P.shownW == nil and P.sumW or (P.shownW + (P.sumW - P.shownW) * kw)
    if math.abs(P.shownW - P.sumW) < 0.005 then P.shownW = P.sumW end
end

local band = {0, 0, 0, 0}
local labelOpts = {}
local function label(ui, s, x, y, w, h, c, font, a, align)
    band[1], band[2], band[3], band[4] = x, y, w, h
    labelOpts.font, labelOpts.a, labelOpts.align = font, a, align
    return T.label(ui, s, band, c, labelOpts)
end

local function marqueeBack(ui, x, y, w, h)
    local n = depth
    if n == 0 then return end
    local p = stencil[n]
    local x2, y2 = math.min(x + w, p[1] + p[3]), math.min(y + h, p[2] + p[4])
    x, y = math.max(x, p[1]), math.max(y, p[2])
    if x2 > x and y2 > y then ui:repaintStencilRect(x, y, x2 - x, y2 - y) end
end

-- Chevron of 2 px dots; dir 1 right, 2 up, -2 down. (x, y): the tip's base corner, s the half size.
local function chevron(ui, x, y, s, dir, c, a)
    for i = 0, s do
        if dir == 1 then
            ui:drawRect(x + i, y - s + i, 2, 2, a, c.r, c.g, c.b)
            ui:drawRect(x + i, y + s - i, 2, 2, a, c.r, c.g, c.b)
        elseif dir == 2 then
            ui:drawRect(x - i, y + i, 2, 2, a, c.r, c.g, c.b)
            ui:drawRect(x + i, y + i, 2, 2, a, c.r, c.g, c.b)
        else
            ui:drawRect(x - i, y + s - i, 2, 2, a, c.r, c.g, c.b)
            ui:drawRect(x + i, y + s - i, 2, 2, a, c.r, c.g, c.b)
        end
    end
end

--- One row at x0, y (its own top); W its width; sel chosen; taking 0..1 or nil.
--- `inset`: how far in the row is drawn (a bag's things) - its fill still starts
--- at the plate's edge (the author, 2026-10-25).
local function drawRow(ui, r, x0, y, W, sel, taking, a, inset)
    local C = T.color
    local s = strings()
    local RH = r.kind == "item" and r.full or Z.ROW
    local dx, dy = 0, 0
    if taking and not r.leaveMs and not (P.retract and P.retract.key == r.key) and T.animOn("anim.vp") then
        dx, dy = T.itemShake(getTimestampMs(), r.index or 0, r.y)
    end
    if r.kind == "label" then
        local cap = T.upper(r.text)
        local w = label(ui, cap, x0 + Z.L, y + Z.P10, W, Z.LABEL - Z.P10 * 2 + 2, C.dim, Z.fTile, 0.8 * a)
        local lx = x0 + Z.L + math.floor(w + Z.P10 + 0.5)
        T.rect(ui, lx, y + math.floor(Z.LABEL * 0.69 + 0.5), x0 + W - Z.L - lx, 1, C.border, a)
    elseif r.kind == "sep" then
        T.rect(ui, x0 + Z.L, y + math.floor(Z.SEP / 2), W - 2 * Z.L, 1, C.border, a)
    elseif r.kind == "item" then
        if taking then
            local fw = math.floor((W + inset - 2) * taking + 0.5)
            ui:drawRect(x0 + 1 - inset, y, fw, RH, 0.16 * a, C.accent.r, C.accent.g, C.accent.b)
            ui:drawRect(x0 + math.max(1, fw - 1) - inset, y, 2, RH, 0.9 * a, C.accent.r, C.accent.g, C.accent.b)
        end
        -- the chosen row stands out whole: taller, its tile and picture bigger
        -- about the tile's middle, the name a size up
        local g = P.grow[r.key] or 0
        local cs = math.floor(Z.CELL + Z.GROW_CELL * g + 0.5)
        local is = math.floor(Z.IC + Z.GROW_CELL * g + 0.5)
        local ccx, ccy = x0 + Z.L + Z.CELL / 2, y + RH / 2
        local fx, fy = math.floor(ccx - cs / 2 + 0.5), math.floor(ccy - cs / 2 + 0.5)
        T.glowRect(ui, fx, fy, cs, cs, r.cat, a, 1)   -- (the category's glow, as a tile's - the author 2026-11-14)
        P.src.icon(ui, r.item, math.floor(ccx - is / 2 + 0.5) + dx, math.floor(ccy - is / 2 + 0.5) + dy, a, is)
        -- (the frame over the picture; sand while it is being taken)
        T.border(ui, fx, fy, cs, cs, taking and C.accent or tileEdge(r.cat), a)
        if r.crossed and KnoxCrossed then
            local size = math.max(8, math.floor(cs * 0.48))
            KnoxCrossed.draw(ui, fx + cs - size + 1, fy - 1, size, a)
        end
        local right = x0 + W - Z.L - (r.bag and Z.CHEV or 0)
        if r.bag then
            -- a bag: a chevron at the right, pointing on, turning down as it is looked into
            local st = P.bags[r.bag]
            local open = st and st.k >= 0.5
            local ch = math.max(3, math.floor(Z.P10 * 0.45))
            local cx, cy = x0 + W - Z.L - math.floor(Z.CHEV / 2), math.floor(y + RH / 2)
            if open then chevron(ui, cx - 1, cy - math.floor(ch / 2) - 1, ch, -2, C.dim, a)
            else chevron(ui, cx - math.floor(ch / 2) - 1, cy - 1, ch, 1, C.dim, a) end
        end
        label(ui, r.wtext, x0, y, right - x0, RH, C.dim, Z.fText, a, "right")
        local nf = (g >= 0.5) and Z.big or Z.fText
        local room = W - Z.L - Z.TX - (r.tail or 0)
        local nameW = math.min(T.measure(nf, r.name), room)
        if sel and T.measure(nf, r.name) > room then
            local _, ty = T.inkOrigin(r.name, x0 + Z.TX, y, room, RH, nf)
            T.marquee(ui, P.marquee, r.name, x0 + Z.TX, ty, room, C.bright, nf, a)
            marqueeBack(ui, x0 + Z.TX, ty - 2, room, T.fontH(nf) + 4)   -- (T.marquee's own box)
        else
            label(ui, sel and r.name or T.fit(r.name, nf, room), x0 + Z.TX, y, room, RH, sel and C.bright or C.text, nf, a)
        end
        if r.ntext then label(ui, r.ntext, x0 + Z.TX + math.floor(nameW + Z.P5 + 0.5), y, 0, RH, C.dim, Z.fText, a) end
    elseif r.kind == "act" then
        local tint = (not r.on and C.dim) or (r.danger and RED) or (sel and C.accent) or C.dim
        local ia = r.on and a or a * 0.5
        local ic = r.icon
        if r.locked then
            -- (locked: a red lock in place of its picture, whether it can be done or not)
            if lockTex == nil then lockTex = texOf("lock") or false end
            ic, tint, ia = lockTex or nil, RED, a
        end
        -- (a row with a second line: its picture and name on the first line's capitals)
        -- (its picture in the middle of both lines: on the first one's it stood 10 px above the
        -- row's middle - "why is Disassemble not centred", the author 2026-10-29)
        local ny, nh = y, Z.ROW
        if r.req then ny, nh = y + Z.R9, Z.CAP1 end
        local ix = x0 + Z.L + math.floor((Z.CELL - Z.AIC) / 2) + dx
        local iy = y + math.floor(((r.req and Z.REQ or Z.ROW) - Z.AIC) / 2) + dy
        if ic then
            ui:drawTextureScaledAspect(ic, ix, iy, Z.AIC, Z.AIC, ia, tint.r, tint.g, tint.b)
        elseif r.item then
            -- (a group's row done to a thing of the player's: its picture, as the menu has it)
            P.src.icon(ui, r.item, ix, iy, ia, Z.AIC)
        end
        -- (a locked one can be chosen and tried: as any other - the lock and "LOCKED" say it; the critic, 2026-10-29)
        local col = ((not r.on and not r.locked) and C.dim) or (r.danger and RED) or (sel and C.bright) or C.text
        if taking then
            local fw = math.floor((W + inset - 2) * taking + 0.5)
            ui:drawRect(x0 + 1 - inset, y, fw, r.req and Z.REQ or Z.ROW, 0.16 * a, C.accent.r, C.accent.g, C.accent.b)
        end
        local room = W - Z.L - Z.TX
        if r.req then
            -- what it needs, under the name (worked out by reqFit): what is missing red
            local by, bx = ny + nh + Z.R7, x0 + Z.TX
            local okA = (sel and 1 or 0.9) * a
            for k = 1, r.reqN do
                local p = r.req[k]
                if k > 1 then label(ui, s.dot1, bx + r.dotX[k], by, 0, Z.CAP2, C.dim, Z.fTile, okA) end
                label(ui, (k == 1 and r.reqCut) or p.s, bx + r.reqX[k], by, 0, Z.CAP2, p.bad and RED or C.dim, Z.fTile,
                    p.bad and a or okA)
            end
            if r.reqMore then
                label(ui, s.dot1, bx + r.moreDotX, by, 0, Z.CAP2, C.dim, Z.fTile, okA)
                label(ui, r.reqMore, bx + r.moreX, by, 0, Z.CAP2, r.reqMoreBad and RED or C.dim, Z.fTile, a)
            end
        end
        if r.grp then
            -- a group: a chevron at the right, as a bag's - pointing on, down while unfolded
            local st = P.groups[r.grp]
            local ch = math.max(3, math.floor(Z.P10 * 0.45))
            local cx, cy = x0 + W - Z.L - math.floor(Z.CHEV / 2), math.floor(y + Z.ROW / 2)
            if st and st.k >= 0.5 then chevron(ui, cx - 1, cy - math.floor(ch / 2) - 1, ch, -2, C.dim, a)
            else chevron(ui, cx - math.floor(ch / 2) - 1, cy - 1, ch, 1, C.dim, a) end
            room = room - Z.CHEV
        end
        if r.locked then
            -- (at the right, as the things' weight: "LOCKED" in red)
            local tw = label(ui, s.lockedCaps, x0, y, W - Z.L, Z.ROW, RED, Z.fTile, a, "right")
            room = room - math.ceil(tw) - Z.P10
        end
        label(ui, T.fit(r.name, Z.fText, room), x0 + Z.TX, ny, room, nh, col, Z.fText,
            (r.on or r.locked) and a or a * 0.75)
    elseif r.kind == "searching" then
        -- the thing being looked for: a plate filling with sand from the bottom in a
        -- breathing frame, as on Knox's grid
        local frac = P.src.searchFrac(r.container)
        KnoxSearch.drawCurrent(ui, x0 + Z.L, y + math.floor((Z.ROW - Z.CELL) / 2), Z.CELL, Z.CELL, frac, a)
        label(ui, s.searching, x0 + Z.TX, y, W, Z.ROW, C.dim, Z.fText, a)
    else
        -- (an empty container's row: an empty cell, the author 2026-11-13, variant C)
        local ic = nil
        if r.kind == "unsearched" then
            if lensTex == nil then lensTex = getTexture("media/ui/knox_lens.png") or false end
            ic = lensTex
        elseif r.kind == "empty" then
            if emptyTex == nil then emptyTex = texOf("empty") or false end
            ic = emptyTex
        end
        if ic then
            ui:drawTextureScaledAspect(ic, x0 + Z.L + math.floor((Z.CELL - Z.AIC) / 2), y + math.floor((Z.ROW - Z.AIC) / 2),
                Z.AIC, Z.AIC, a, C.dim.r, C.dim.g, C.dim.b)
        end
        label(ui, s[r.kind], x0 + Z.TX, y, W, Z.ROW, C.dim, Z.fText, a)
    end
end

--- How far the row is being taken (its things on their way), or an action done; nil: neither.
local function takingOf(r, current, delta)
    if r.kind == "act" then
        if not r.index then return nil end   -- (a group's row: done by its rows)
        local p = P.src.actionProgress(r.index)
        return p > 0 and p or nil
    end
    if r.kind ~= "item" then return nil end
    if r.leaveMs then return 1 end
    local best = nil
    for _, it in ipairs(r.items) do
        local p = pendingP(it)
        if not p and it == current then p = delta end
        if p and (not best or p > best) then best = p end
    end
    if not best and P.retract and P.retract.key == r.key then
        local p = P.retract.p0 * (1 - (getTimestampMs() - P.retract.ms) / RETRACT_MS)
        if p > 0 then best = p else P.retract = nil end
    end
    return best
end

-- the hints at the foot: {key, label} pairs of this frame (filled in, not made anew)

local hintSlots = {}

local function classicHints()
    local s = strings()
    local r = chosen()
    local n = 0
    local wasWaiting = P.L.searchHints
    local waiting = P.canOpen() and P.scan and not r
    P.L.searchHints = waiting
    if waiting then
        n = addHint(n, KEYS.take, s.take)
        n = addHint(n, KEYS.all, s.all)
    elseif not P.locked and r and r.kind == "item" then
        if r.bag and r.depth == 0 then
            local st = P.bags[r.bag]
            n = addHint(n, KEYS.take, (P.hold and P.hold.started) and s.take or (st and st.to) and s.fold or s.peek)
        else
            n = addHint(n, KEYS.take, s.take)
        end
        n = addHint(n, KEYS.all, s.all)
    elseif r and r.kind == "act" and (r.grp or r.on or r.locked) then
        local st = r.grp and P.groups[r.grp]
        n = addHint(n, KEYS.take, (not r.grp and s.use) or (st and st.to and s.fold) or s.unfold)
    end
    -- (the place key's: known here, or the hint would come a frame late and fade in twice)
    P.placeKey(r)
    if P.footTwo and P.places then n = addHint(n, KEYS.place, s.place) end
    P.useKey(r)
    local useAt = 0
    if P.footRows == 3 and (P.useWord or waiting) then
        n = addHint(n, KEYS.use, waiting and s.useItem or s.useOf[P.useWord] or s.useOf.ContextMenu_Equip_Primary)
        useAt = n
    end
    if P.canOpen() then n = addHint(n, KEYS.open, s.open) end
    -- (where each stands: 1 2 on the upper line, 3 4 on the next, 5 under 3 - odd on the left,
    -- even on the right; 0: one after another. Two lines: take all / place open; three: take
    -- all / use open / place)
    local placeSlot = P.footRows == 3 and 5 or 3
    for i = 1, n do
        local slot = 0
        if P.footTwo then
            local k = hintLabels[i]
            slot = (i == useAt and 3) or (k == s.all and 2) or (k == s.place and placeSlot) or (k == s.open and 4) or 1
        end
        hintSlots[i] = slot
    end
    -- (changed: the old ones fade out, the new come up into place)
    local same = n == P.hintCount
    for i = 1, n do
        if hintKeys[i] ~= P.shownKeys[i] or hintLabels[i] ~= P.shownLabels[i] or hintSlots[i] ~= P.shownSlots[i] then same = false end
    end
    if not same then
        if waiting or wasWaiting then
            P.hintsMs, P.prevCount = nil, 0
        elseif P.hintCount > 0 or P.hintsMs then
            for i = 1, P.hintCount do P.prevKeys[i], P.prevLabels[i], P.prevSlots[i] = P.shownKeys[i], P.shownLabels[i], P.shownSlots[i] end
            P.prevCount = P.hintCount
            P.hintsMs = getTimestampMs()
        end
        for i = 1, n do P.shownKeys[i], P.shownLabels[i], P.shownSlots[i] = hintKeys[i], hintLabels[i], hintSlots[i] end
        for i = n + 1, #P.shownKeys do P.shownKeys[i], P.shownLabels[i] = nil, nil end
        P.hintCount = n
    end
end

local function drawHints(ui, x, y, ks, ls, n, a)
    local at = ks == P.shownKeys and P.hintAt or nil
    local slots = ks == P.shownKeys and P.shownSlots or P.prevSlots
    local x0 = x
    for i = 1, n do
        local slot, hy = slots[i] or 0, y
        if slot > 0 then
            x = (slot % 2 == 0) and (x0 + P.col2) or x0
            hy = y + math.floor((slot - 1) / 2) * (Z.KH + Z.HINT_ROW)
        end
        local waiting = at and P.L.searchHints and ks[i] ~= KEYS.open
        local x2 = T.keyHint(ui, x, hy, ks[i], ls[i], Z.KH, waiting and a * 0.55 or a, Z.fTile, Z.fText)
        if at then at[i * 2 - 1], at[i * 2] = not waiting and x or nil, x2 end
        x = x2 + Z.HINT_GAP
    end
end

local subText, subW = nil, nil

local function drawHead(ui, ox, oy, W, a)
    local C = T.color
    local L = P.L
    local hx, hy, hw = ox + Z.GAP, oy + Z.GAP, W - 2 * Z.GAP
    T.glowRect(ui, hx, hy, hw, L.ph, C.header, a, 2)   -- (glowing, as the tooltip's header - the author 2026-11-14)
    T.tileFrame(ui, hx, hy, hw, L.ph, C.tileFrame, a)
    local cx, cy, cell = hx + Z.M, hy + Z.M, L.cell
    T.rect(ui, cx, cy, cell, cell, C.cell, a)
    if P.tex then
        local is = math.floor(cell * 0.8 + 0.5)
        ui:drawTextureScaledAspect(P.tex, cx + math.floor((cell - is) / 2), cy + math.floor((cell - is) / 2), is, is, a, 1, 1, 1)
    elseif P.icon then
        local is = math.floor(cell * 0.68 + 0.5)
        local c = C.accent
        ui:drawTextureScaledAspect(P.icon, cx + math.floor((cell - is) / 2), cy + math.floor((cell - is) / 2), is, is, a, c.r, c.g, c.b)
    end
    -- (the picture on a framed plate of its own, as a container's row in the inventory)
    T.tileFrame(ui, cx, cy, cell, cell, C.tileEdge, a)
    local tx = cx + cell + Z.P10
    local tw = hx + hw - Z.M - tx
    if not P.sub then
        label(ui, T.fit(P.title, Z.fHead, tw), tx, cy, tw, cell, C.bright, Z.fHead, a)
        return
    end
    -- the name above, what is in it under it, the two about the picture's middle
    local mid = cy + cell / 2
    local bh = math.floor(Z.KH)
    local ty = math.floor(mid - Z.P10 - bh / 2 + 0.5)
    local sy = math.floor(mid + Z.P10 * 1.27 - bh / 2 + 0.5)
    label(ui, T.fit(P.title, Z.fHead, tw), tx, ty, tw, bh, C.bright, Z.fHead, a)
    if P.locked then
        if lockTex == nil then lockTex = texOf("lock") or false end
        local ls = math.floor(Z.P10 * 1.2 + 0.5)
        if lockTex then ui:drawTextureScaledAspect(lockTex, tx - 2, sy + math.floor((bh - ls) / 2), ls, ls, a, RED.r, RED.g, RED.b) end
        label(ui, P.sub, tx + ls + 2, sy, tw, bh, RED, Z.fTile, a)
        return
    end
    -- the car's key on hand: the key and the words in sand, where the lock and "Locked" go
    if P.keyHere then
        if keyTex == nil then keyTex = texOf("key") or false end
        local ks = math.floor(Z.P10 * 1.5 + 0.5)
        local A = C.accent
        if keyTex then ui:drawTextureScaledAspect(keyTex, tx, sy + math.floor((bh - ks) / 2), ks, ks, a, A.r, A.g, A.b) end
        local gx = ks + Z.P5
        label(ui, P.sub, tx + gx, sy, tw - gx, bh, A, Z.fTile, a)
        return
    end
    -- the count: only the digits that change roll, as on a drum counter; sand while
    -- the container itself is being searched
    local busy = false
    for _, c in ipairs(P.containers) do
        if KnoxSearch and KnoxSearch.busy(c) then busy = true end
    end
    local col = busy and C.accent or C.dim
    local ns = P.countText
    local nw = T.measure(Z.fTile, ns)
    T.rollNumber(ui, P.roll, ns, tx, sy, nw, bh, col.r, col.g, col.b, a, Z.fTile)
    -- (the rest made anew only when the shown weight changes)
    local w2 = round2(P.shownW or 0)
    if subW ~= w2 or P.subN ~= P.count then
        subW, P.subN = w2, P.count
        subText = " " .. thingsWord(P.count) .. strings().dot .. w2 .. " " .. strings().kg
    end
    label(ui, subText, tx + nw, sy, tw - nw, bh, C.dim, Z.fTile, a)
end

-- (as Knox's menu: a strip in the header's colour, a chevron where there is more)
local function scrollStrip(ui, ox, y, W, up, on, a, fa)
    local L = P.L
    local ar = 4
    T.rect(ui, ox + 1, y, W - 2, L.strip, T.color.header, a)
    if L.strip >= 8 then
        chevron(ui, ox + math.floor(W / 2) - 1, y + math.floor(L.strip / 2) - 1 - math.floor(ar / 2), ar,
            up and 2 or -2, T.color.text, (on and 1 or 0.3) * fa)
    end
end

-- (the empty rows under an icon's drawing, of its 17 px: most have 1 or 2 - measured off
-- the PNGs, 2026-10-29; a group's line starts 3 px under the drawing itself, as the mockup's)
local ICON_PAD = {more = 7, attach = 4, hands = 4, inspect = 4, smoke = 4}
local padOf = {}
local function iconPad(tex)
    local p = padOf[tex]
    if p == nil then
        local ok, name = pcall(function() return tex:getName() end)
        local short = ok and type(name) == "string" and string.match(name, "menu_([%w_]+)%.png") or nil
        p = short and ICON_PAD[short] or 2
        padOf[tex] = p
    end
    return math.floor(p * Z.AIC / 17 + 0.5)
end

--- A group unfolded: a thin line down from under its icon, a short one to each of its
--- rows (as a bag's things'), on to the strip under them when there are more.
local function groupLines(ui, ox, oy, j, r, a)
    local C = T.color
    local last, below = nil, nil
    for m = j + 1, #P.rows do
        local q = P.rows[m]
        if q.parent ~= r.grp then break end
        if q.kind == "gstrip" then
            if not q.up and q.h > 0 then below = q end
        elseif q.h > 2 then last = q end
    end
    if not last then return end
    local ka = ease(P.groups[r.grp].k) * a
    local gx = ox + Z.L + math.floor(Z.CELL / 2) - 1
    local top = oy + r.y + math.floor((Z.ROW - Z.AIC) / 2) + Z.AIC - (r.icon and iconPad(r.icon) or 0) + 3
    local bot = below and (oy + below.y) or (oy + math.floor(last.y + last.h / 2 + 0.5))
    T.rect(ui, gx, top, 1, math.max(0, bot - top + 1), C.tileEdge, ka)
    for m = j + 1, #P.rows do
        local q = P.rows[m]
        if q.parent ~= r.grp then break end
        if q.kind == "act" and q.h > 2 then
            local qy = oy + math.floor(q.y + q.h / 2 + 0.5)
            -- (to 2 px before its picture; a row with none: on to 6 px before its name)
            local qx = (q.icon or q.item or q.locked) and (ox + Z.L + Z.IND + math.floor((Z.CELL - Z.AIC) / 2) - 2)
                or (ox + Z.TX + Z.IND - 6)
            T.rect(ui, gx, qy, qx - gx, 1, C.tileEdge, ka)
        end
    end
end

-- (a group's more above or below: a strip in the header's colour, as the list's, under the group)
local function groupStrip(ui, ox, oy, W, r, a)
    local st = P.groups[r.parent]
    local x, w = ox + Z.L + Z.IND, W - 2 * Z.L - Z.IND
    T.rect(ui, x, oy + r.y, w, r.h, T.color.header, a)
    if r.h >= 8 then
        local on = (r.up and st.top > 0) or (not r.up and st.top + GRP_MAX < st.n)
        chevron(ui, ox + math.floor((W + Z.IND) / 2) - 1, oy + r.y + math.floor(r.h / 2) - 3, 4, r.up and 2 or -2,
            T.color.text, (on and 1 or 0.3) * a)
    end
end

-- The classic highlight wraps vertically, within the two end rows.
function Classic.highlight(ui, ox, oy, w, y, h, inList, a)
    if h <= 0 then return end
    local L = P.L
    if inList then pushClip(ui, ox, oy + L.viewY, w, L.viewH) end
    T.rect(ui, ox + 1, oy + y, w - 2, h, HOVER, a)
    T.rect(ui, ox + 1, oy + y, 2, h, T.color.accent, a)
    if inList then popClip(ui) end
end

local function classicDraw(ui, ox, oy, now)
    local C = T.color
    local L = P.L
    local W = math.floor(P.w + 0.5)
    local H = L.H
    -- the plate as Knox's item tooltip: a shadow, the window, a 1 px frame. The plate
    -- itself is there at once - the unfolded one goes over into it (see P.frame); only
    -- what is in it comes up (faded in from nothing, the plate was gone a moment
    -- after it unfolded: the author, 2026-10-25)
    local a = P.alpha
    T.rect(ui, ox + 4, oy + 6, W, H, BLACK, 0.45)
    T.rect(ui, ox, oy, W, H, C.window, 0.97)
    T.border(ui, ox, oy, W, H, EDGE, 1)
    drawHead(ui, ox, oy, W, a)
    -- the highlight under the chosen row (it glides; under the rows)
    local r0 = chosen()
    if r0 and P.hiA > 0.02 then
        local by, bh = math.floor(P.hiY + 0.5), math.floor(P.hiH + 0.5)
        if L.wrapK then
            local out = math.floor(L.exitH * L.wrapK + 0.5)
            local visible = math.floor(bh * L.wrapK + 0.5)
            local y = L.exitY + (L.wrapDir > 0 and out or 0)
            Classic.highlight(ui, ox, oy, W, y, L.exitH - out, L.exitList, P.hiA * a)
            if L.wrapDir < 0 then by = by + bh - visible end
            bh = visible
        end
        Classic.highlight(ui, ox, oy, W, by, bh, r0.region == "list", P.hiA * a)
    end
    -- the list, in its window, scrolled to keep the chosen row in sight
    pushClip(ui, ox, oy + L.viewY, W, L.viewH)
    local ly = oy + L.viewY - math.floor(P.scroll + 0.5)
    -- a bag looked into: a thin line down from its tile, a short one to each of its things
    for j, r in ipairs(P.rows) do
        if r.kind == "item" and r.depth == 0 and r.bag and P.bags[r.bag] and P.bags[r.bag].k > 0 then
            local last = nil
            for m = j + 1, #P.rows do
                local q = P.rows[m]
                if q.region ~= "list" or q.depth == 0 then break end
                if q.h > 2 then last = q end
            end
            if last then
                local ka = ease(P.bags[r.bag].k) * a
                local gx = ox + Z.L + math.floor(Z.CELL / 2) - 1
                local top = ly + math.floor(r.y + r.h / 2 + (Z.CELL + Z.GROW_CELL * (P.grow[r.key] or 0)) / 2 + 0.5) + 3
                local bot = ly + math.floor(last.y + last.h / 2 + 0.5)
                T.rect(ui, gx, top, 1, math.max(0, bot - top + 1), C.tileEdge, ka)
                for m = j + 1, #P.rows do
                    local q = P.rows[m]
                    if q.region ~= "list" or q.depth == 0 then break end
                    if q.h > 2 then
                        local qy = ly + math.floor(q.y + q.h / 2 + 0.5)
                        local qx = ox + Z.L + Z.IND - math.floor(Z.GROW_CELL * (P.grow[q.key] or 0) / 2 + 0.5) - 3
                        T.rect(ui, gx, qy, qx - gx, 1, C.tileEdge, ka)
                    end
                end
            end
        end
    end
    local current, delta
    if P.loot and P.src.currentItem then current, delta = P.src.currentItem() end
    for _, r in ipairs(P.rows) do
        if r.region == "list" and r.h > 0 and ly + r.y + r.h > oy + L.viewY and ly + r.y < oy + L.viewY + L.viewH then
            local inset = r.depth and r.depth > 0 and Z.IND or 0
            local tk = takingOf(r, current, delta)
            local cut = r.enter or r.leave or (r.depth and r.depth > 0 and bagK(r) < 1)
            if cut then
                -- (opening or folding: cut to its height, fading)
                local fa = r.leave and math.max(0, 1 - r.leave * 1.6) or r.enter and math.max(0, r.enter * 1.6 - 0.6)
                    or math.max(0, bagK(r) * 1.6 - 0.6)
                pushClip(ui, ox, ly + r.y, W, r.h)
                drawRow(ui, r, ox + inset, ly + r.y - math.floor((r.full - r.h) / 2), W - inset, false, tk, fa * a, inset)
                popClip(ui)
            else
                drawRow(ui, r, ox + inset, ly + r.y, W - inset, r == r0, tk, a, inset)
            end
        end
    end
    popClip(ui)
    if L.clipped and L.strip > 0 then
        local fa = (1 - L.u) * a
        scrollStrip(ui, ox, oy + L.regionY, W, true, P.scroll > 1, a, fa)
        scrollStrip(ui, ox, oy + L.regionY + L.regionH - L.strip, W, false, P.scroll < L.maxScroll - 1, a, fa)
    end
    for j, r in ipairs(P.rows) do
        if r.grp and P.groups[r.grp] and P.groups[r.grp].k > 0 then groupLines(ui, ox, oy, j, r, a) end
    end
    for _, r in ipairs(P.rows) do
        if r.region ~= "acts" or r.h <= 0 then
        elseif not r.parent then
            drawRow(ui, r, ox, oy + r.y, W, r == r0, takingOf(r), a, 0)
        else
            -- a group's row: in by a step; opening or folding - cut to its height, fading
            local k = P.groups[r.parent] and P.groups[r.parent].k or 0
            local fa = k < 1 and math.max(0, k * 1.6 - 0.6) or 1
            if r.kind == "gstrip" then
                groupStrip(ui, ox, oy, W, r, fa * a)
            elseif r.h < Z.ROW then
                pushClip(ui, ox, oy + r.y, W, r.h)
                drawRow(ui, r, ox + Z.IND, oy + r.y - math.floor((Z.ROW - r.h) / 2), W - Z.IND, false, takingOf(r), fa * a, Z.IND)
                popClip(ui)
            else
                drawRow(ui, r, ox + Z.IND, oy + r.y, W - Z.IND, r == r0, takingOf(r), fa * a, Z.IND)
            end
        end
    end
    -- the foot: the keys under a thin line
    if L.hasFoot then
        T.rect(ui, ox + Z.L, oy + L.footY, W - 2 * Z.L, 1, C.border, a)
        local ky = oy + L.footY + 1 + Z.GAP
        local hk = P.hintsMs and math.min(1, (now - P.hintsMs) / HINT_MS) or 1
        if not T.animOn("anim.vp") then hk = 1 end
        if hk < 1 then
            pushClip(ui, ox, ky - 2, W, Z.KH + 4 + ((P.footRows or 1) - 1) * (Z.KH + Z.HINT_ROW))
            if hk < 0.5 then
                local e = ease(hk * 2)
                drawHints(ui, ox + Z.L, ky - math.floor(e * 3 + 0.5), P.prevKeys, P.prevLabels, P.prevCount, (1 - e) * a)
            else
                local e = ease(hk * 2 - 1)
                drawHints(ui, ox + Z.L, ky + math.floor((1 - e) * 4 + 0.5), P.shownKeys, P.shownLabels, P.hintCount, e * a)
            end
            popClip(ui)
        else
            drawHints(ui, ox + Z.L, ky, P.shownKeys, P.shownLabels, P.hintCount, a)
        end
    end
end

-- The plate unfolding out of the crosshair, folding back into it (T.unfold's);
-- m (1 if not given): how much of it shows - unfolded, it fades over the plate
local function foldPlate(ui, b, k, m)
    local C = T.color
    local sw = Z.SRC
    local sx, sy = b.cx - sw / 2, b.cy - sw / 2
    local x = math.floor(sx + (b.x - sx) * k)
    local y = math.floor(sy + (b.y - sy) * k)
    local fw, fh = math.floor(sw + (b.W - sw) * k), math.floor(sw + (b.H - sw) * k)
    local a = (0.15 + 0.8 * k) * (m or 1)
    T.rect(ui, x, y, fw, fh, C.window, a)
    T.rect(ui, x, y, fw, math.min(fh, math.floor((Z.GAP + b.ph + Z.GAP) * k + 0.5)), C.header, a)
    T.border(ui, x, y, fw, fh, C.accent, a)
end

function Classic.drawGhost(ui, now)
    if not P.ghost then return end
    local t = T.anim((now - P.ghost.ms) / FOLD_MS, "anim.vp")
    local k = (1 - t) * (1 - t)
    if t < 1 and k > 0.01 then foldPlate(ui, P.ghost, k) else P.ghost = nil end
end

function Classic.step(now, dt)
    grow(dt)
    classicHints()
    layout(now, dt)
    -- the scroll aims at the chosen row as it will settle; the highlight follows the row
    local animated = T.animOn("anim.vp")
    local k = animated and (1 - math.exp(-dt / 38)) or 1
    local r0 = chosen()
    local L = P.L
    local dir = animated and r0 and P.hiA >= 0.05 and L.wheelTo == P.sel and L.wheelWrap or nil
    L.wheelTo, L.wheelWrap = nil, nil
    if not animated or not r0 then L.wrapAt = nil end
    L.wrapK = (dir or L.wrapAt) and M.wrapProgress(L, now, dir) or nil
    if r0 then
        if dir then
            L.exitY, L.exitH, L.exitList = math.floor(P.hiY + 0.5), math.floor(P.hiH + 0.5), L.hiList
            k = 1
        end
        L.hiList = r0.region == "list"
        local target = scrollFor(r0, P.scroll)
        P.scroll = P.scroll + (target - P.scroll) * k
        local ty = r0.region == "list" and (L.viewY + r0.y - P.scroll) or r0.y
        if P.hiA < 0.05 then P.hiY, P.hiH = ty, r0.h end
        P.hiY = P.hiY + (ty - P.hiY) * k
        P.hiH = P.hiH + (r0.h - P.hiH) * k
        P.hiA = P.hiA + (1 - P.hiA) * k
    else
        P.hiA = P.hiA * (1 - k)
    end
end

function Classic.heldH()
    local L = P.L
    local extra, folded = 0, 0
    local anyItem = false
    for _, r in ipairs(P.rows) do
        if r.kind == "item" and r.region == "list" then
            anyItem = true
            extra = extra + math.max(0, r.h - Z.ROW)
        elseif r.region == "acts" and r.parent then
            -- (a group unfolding grows the plate down: its top stays - the mockup's)
            folded = folded + r.h
        end
    end
    return ((anyItem and not L.clipped) and (L.H - extra + Z.GROW_H) or L.H) - folded
end

--- The plate at ox, oy, unfolding out of cx, cy (the crosshair) at first.
function Classic.paint(ui, ox, oy, cx, cy, now)
    local L = P.L
    local W = math.floor(P.w + 0.5)
    P.box = P.box or {}
    local b = P.box
    b.x, b.y, b.W, b.H, b.ph, b.cx, b.cy = ox, oy, W, L.H, L.ph, cx, cy
    -- opening: the empty plate unfolds out of the crosshair, then what is in it shows
    local ut = T.anim((now - P.openMs) / UNFOLD_MS, "anim.vp")
    if ut < 1 then
        foldPlate(ui, b, 1 - (1 - ut) * (1 - ut))
        return
    end
    P.alpha = T.animOn("anim.vp") and math.min(1, (now - P.openMs - UNFOLD_MS) / SHOW_MS) or 1
    classicDraw(ui, ox, oy, now)
    if P.alpha < 1 then foldPlate(ui, b, 1, 1 - P.alpha) end
end

end   -- classic layout

function P.frame(ui)
    -- (the bench breaks it once on purpose: the panel must come back by itself - KnoxTestBench vp_recover)
    if P.benchFail then P.benchFail = nil error("bench: a made-up error") end
    local now = getTimestampMs()
    local dt = math.min(100, now - (P.ms or now))
    P.ms = now
    local player = getSpecificPlayer(0)
    local classic = T.switch("vp.classic") == true
    -- Author, 2026-12-31. Placement is independent of the selected item and grid.
    local worldMode = not classic and T.switch("vp.world")
    if P.worldMode ~= worldMode then
        P.worldMode, P.ghost, P.changedAt = worldMode, nil, nil
        if P.box then P.box.world, P.box.fromAlpha = nil, nil end
    end
    if P.classic ~= classic then
        -- A held bag, a pending target and an outgoing plate all belong to the previous style.
        local h = P.hold
        if player and h and h.row and h.started and pendingP(h.row.bag) then cancel(player, h.row.bag) end
        P.classic, P.visible, P.ghost, P.box, P.hold = classic, false, nil, nil, nil
        P.expanded, P.pendingAt, P.foldRequested = false, nil, nil
        P.wantKey(false)
        P.placeKey(nil)
        P.useKey(nil)
    end
    sizes()
    keys(now)
    local own = want()
    if own ~= P.owned then P.owned = knoxVpPanelOwn(own) == true end
    -- (not over OldPoint's overhead camera: it hides Viewpoint's panel there and gives
    -- the wheel to its zoom - the target is what is under the mouse, so the plate
    -- folded as the mouse went to it: the author, 2026-10-25)
    local allowed = P.owned and player ~= nil and not player:isDead()
    local shown = allowed and knoxVpPanelShown()
    if allowed and (shown or P.visible or P.ghost) and (KnoxCompat.windowOpen() or KnoxCompat.topDown()) then
        shown, allowed = false, false
    end
    local wheel, pressed
    if P.foldRequested then
        P.foldRequested = nil
        if P.visible then P.collapse() end
    end
    if shown then
        local obj, sq, kind = knoxVpPanelObject(), P.src.square(), P.src.kind()
        if not P.visible or obj ~= P.tobj or sq ~= P.tsq or kind ~= P.tkind then
            local nearby = (P.visible and P.box) or (P.ghost and now - P.ghost.ms < 175)
            local scan = not P.classic and T.animOn("anim.vp") and nearby
            P.hold = nil   -- never carry a held key into another target
            if scan and P.visible and (P.loot or P.src.loot()) then
                -- Never keep a window's prompt once Viewpoint reports a door
                -- (author 2026-12-30). Keep the debounce for loot. Read the input
                -- just once: an explicit command commits the new target now.
                if not P.pendingAt or obj ~= P.nextObj or sq ~= P.nextSq or kind ~= P.nextKind then
                    P.pendingAt, P.nextObj, P.nextSq, P.nextKind = now, obj, sq, kind
                end
                wheel, pressed = P.src.wheel(), P.src.pressed()
                if now - P.pendingAt < SETTLE_MS and wheel == 0 and pressed == 0 then
                    draw(ui, P.box.x, P.box.y, now)
                    return
                end
            end
            -- A new object starts transparent. When the sight merely
            -- slips off the same object, resume from its fading opacity.
            local first = scan and not worldMode and (P.firstAt or P.openMs or now)
            local resume = scan and worldMode and P.ghost and obj == P.tobj and sq == P.tsq and kind == P.tkind
                and (P.ghost.alpha or 1) * (1 - M.smooth((now - P.ghost.ms - LINGER_MS) / OUT_MS))
            P.tobj, P.tsq, P.tkind = obj, sq, kind
            P.target = {}
            local keepGrid = not P.classic and nearby and P.expanded
            local old = P.classic and (P.box or P.ghost)
            if P.classic and P.box then P.box.ms = now end
            reset(now)
            if old then P.ghost = old end
            if keepGrid then P.expanded = true end
            if first then P.firstAt, P.changedAt = first, now end
            if resume then P.box = {fromAlpha = resume} end
            P.visible = true
        end
        P.pendingAt, P.nextObj, P.nextSq, P.nextKind = nil, nil, nil, nil
    elseif P.visible then
        if allowed and P.box then P.ghost = P.box P.ghost.ms = now end
        P.visible, P.box, P.hold = false, nil, nil
        P.pendingAt, P.nextObj, P.nextSq, P.nextKind = nil, nil, nil, nil
    end
    if not allowed then P.ghost = nil end
    P.drawGhost(ui, now)
    if not P.visible then
        -- (nothing pressed waits for the next thing looked at)
        if P.owned then
            P.src.wheel()
            P.src.pressed()
        end
        P.wantKey(false)
        P.placeKey(nil)
        P.useKey(nil)
        if not P.ghost then releaseTarget(now) end
        return
    end
    P.step(player, now, dt, wheel, pressed)
    -- (the take key the panel's only with a row chosen it runs or takes: else the game's -
    -- F held at a fence with "Disassemble" greyed out climbed nothing, the author 2026-10-29)
    local r = chosen()
    P.wantKey(not P.locked and ((not P.classic and not P.expanded and P.scan) or (r ~= nil and not r.inspect)))
    -- Keep the original screen coordinates for capture, demos and the
    -- fallback when this Viewpoint version has no compatible renderer.
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    local cx, cy = math.floor(sw / 2), math.floor(sh / 2)
    if P.classic then
        local W = math.floor(P.w + 0.5)
        local Hc = P.heldH()
        local ox = knoxVpPanelLeft() and math.max(0, cx - Z.AWAY - W) or math.min(cx + Z.AWAY, sw - W)
        local oy = math.max(0, math.min(math.floor(cy - Hc / 2 + 0.5), sh - P.L.H))
        P.paint(ui, ox, oy, cx, cy, now)
        return
    end
    local ox = math.max(0, math.floor((sw - P.w) / 2))
    local oy = math.max(0, math.min(cy + Z.look.gap, sh - P.L.H - Z.look.left))
    P.paint(ui, ox, oy, cx, cy, now)
end

--- What a frame works out before drawing: the keys, the search, the rows when what
--- they show changed, the hints, the heights, the scroll, the highlight.
function P.step(player, now, dt, wheel, pressed)
    local fresh = P.target ~= P.builtFor
    local refresh = P.refreshLoot
    local previousChoice = refresh and chosen()
    if refresh then
        P.refreshLoot, P.dirty = nil, true
        refreshBags()
    elseif not fresh then input(player, now, wheel, pressed) end
    -- A glance never starts or advances a search (author 2026-12-30).
    local previous = P.scanItem
    if (P.classic or P.expanded) and not fresh and P.loot and not P.locked
            and T.anim((now - (P.openGridAt or P.openMs)) / SEARCH_MS, "anim.vp") >= 1 then
        P.scanFrac, P.scanItem, P.scanContainer = P.src.search(player)
    else
        P.scanFrac, P.scanItem, P.scanContainer = nil, nil, nil
    end
    if previous ~= P.scanItem then P.dirty = true end
    if P.dirty or now - P.sigMs > 100 then
        P.sigMs = now
        local sig = signature()
        -- (rows still folding away: built again once they are gone)
        local leaving = false
        for _, r in ipairs(P.rows) do
            if r.leaveMs and now - r.leaveMs >= LEAVE_MS then leaving = true end
        end
        local keyMoved = carKey(player)
        if P.dirty or sig ~= P.sig or leaving or crossedChanged() then
            P.dirty, P.sig = false, sig
            P.build(player)
            carKey(player)
            P.head()
            P.measureNeed()
            sumUp()
        elseif keyMoved then
            P.head()
            P.measureNeed()
        end
    end
    if fresh or refresh then
        if refresh and previousChoice and previousChoice.kind == "item" then
            local current = chosen()
            if not current or current.kind ~= "item" or current.item:getID() ~= previousChoice.item:getID() then
                -- Do not give a different item the key intended for the one that left.
                pressed = pressed or P.src.pressed()
                if pressed ~= 2 then pressed = 0 end
            end
        end
        input(player, now, wheel, pressed)
    end
    if P.sel > #P.pick then P.sel = #P.pick end
    -- (none chosen where all there is is done only on purpose: P.build)
    if P.sel < 1 and automatic(P.pick[1]) then P.sel = 1 end
    if P.expanded and #P.pick == 0 and not P.scan then P.collapse() end
    animate(dt)
    if P.classic then return Classic.step(now, dt) end
    hints()
    M.layout(P, Z.look, now, T.animOn("anim.vp"))
end

function P.heldH() return P.classic and Classic.heldH() or P.L.H end

function P.paint(ui, ox, oy, cx, cy, now)
    if P.classic then return Classic.paint(ui, ox, oy, cx, cy, now) end
    P.box = P.box or {}
    local b = P.box
    b.x, b.y, b.W, b.H, b.loot = ox, oy, P.w, P.L.H, P.loot
    local duration = P.src == LIVE and P.worldMode and WORLD_IN_MS or IN_MS
    P.alpha = T.animOn("anim.vp") and M.smooth((now - (P.firstAt or P.openMs)) / duration) or 1
    if b.fromAlpha then P.alpha = b.fromAlpha + (1 - b.fromAlpha) * P.alpha end
    b.alpha = P.alpha
    draw(ui, ox, oy, now)
end

-- The element it is drawn on: 0 x 0 at the screen's corner - never takes a click
KnoxCrosshairLayer = ISUIElement:derive("KnoxCrosshairLayer")

function KnoxCrosshairLayer:new()
    local o = ISUIElement:new(0, 0, 0, 0)
    setmetatable(o, self)
    self.__index = self
    return o
end

-- Escape belongs to the grid only. The engine asks isKeyConsumed after
-- onKeyRelease, so defer folding until the next frame (before reading input).
function KnoxCrosshairLayer:isKeyConsumed(key)
    if key ~= Keyboard.KEY_ESCAPE or not P.expanded or not P.owned or not P.visible or P.failed then return false end
    if KnoxCompat.windowOpen() or KnoxCompat.topDown() then return false end
    if MainScreen and MainScreen.instance and MainScreen.instance:isVisible() then return false end
    if getCell and getCell() and getCell():getDrag(0) then return false end
    return true
end

function KnoxCrosshairLayer:onKeyRelease(key)
    if self:isKeyConsumed(key) then P.foldRequested = true end
end

-- After an error Viewpoint's own panel is back for a second, then Knox's tries again
-- (Apoch, Discord, 2026-11-13: F pressed fast taking things in the panel, and Knox's panel
-- was gone till the game was restarted - one error had turned it off for good). Many
-- errors in a row: off for the rest of the game, as before.
local RETRY_MS, GIVE_UP = 1000, 20
P.errors, P.retryAt = 0, 0

function KnoxCrosshairLayer:render()
    if P.failed then
        if P.errors >= GIVE_UP or getTimestampMs() < P.retryAt then return end
        P.failed = false
    end
    local ok, err = pcall(P.frame, self)
    if ok then
        if P.errors > 0 and getTimestampMs() > P.retryAt + 60000 then P.errors = 0 end
        return
    end
    P.failed = true
    P.errors = P.errors + 1
    P.retryAt = getTimestampMs() + RETRY_MS
    pcall(P.clearClips, self)
    if knoxVpPanelOwn then knoxVpPanelOwn(false) end
    P.owned = false
    if P.errors >= GIVE_UP then
        print("[Knox] crosshair panel off after " .. GIVE_UP .. " errors, Viewpoint's own panel is back: " .. tostring(err))
    elseif P.errors <= 3 then
        print("[Knox] crosshair panel: an error, Viewpoint's own panel for a second: " .. tostring(err))
    end
end

-- Author 2026-12-30. Viewpoint positions the game's own bar below the
-- sight every frame. Mirror it before world UI is drawn, above the grid.
local raisedBar = false
local function placeActionBar()
    if not P.owned or P.failed or P.classic or not Z.look then raisedBar = false return end
    if not (raisedBar or P.visible or P.ghost) then return end
    local b = P.box or P.ghost
    if b and b.world and T.switch("vp.world") and knoxVpSurfaceFrame then knoxVpSurfaceFrame() end
    local bar = UIManager.getProgressBar(0)
    if not bar or not bar:isVisible() or not KnoxCompat.viewpointLooking() then
        raisedBar = false
        return
    end
    local sh, y, h = getCore():getScreenHeight(), bar:getY(), bar:getHeight()
    local edge = math.min(sh / 2, b and b.y or sh) - Z.look.left
    if y + h > edge then
        bar:setY(math.max(0, math.floor(math.min(sh - y, edge) - h + 0.5)))
        raisedBar = true
    end
end
if Events.OnPostRender and T.offInGame and knoxVpPanelOwn then
    Events.OnPostRender.Add(placeActionBar)
    T.offInGame(Events.OnPostRender, placeActionBar, "inventory")
end

Events.OnGameStart.Add(function()
    if not KnoxTheme.active or not KnoxCompat.vpHas("panel") or not knoxVpPanelOwn then return end
    if P.layer then return end
    P.layer = KnoxCrosshairLayer:new()
    P.layer:initialise()
    P.layer:addToUIManager()
    P.layer:setWantKeyEvents(true)
    P.layer:setAlwaysOnTop(true)
end)

return KnoxCrosshair
