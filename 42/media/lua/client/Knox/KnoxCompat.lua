-- Other mods Knox works alongside, found in one place.
--
-- Viewpoint (first and third person, Workshop 3809306528), OldPoint over it (an
-- overhead camera, 3815999052) and Project Viewpoint QOL (3811256204):
-- KnoxCompat.viewpoint() says whether they are here, their versions and which
-- of Viewpoint's insides Knox found. Each part of Knox's integration works only
-- when its own insides are there; a part whose insides are gone (a Viewpoint
-- version that changed them) is off, said in one line of console.txt - never an
-- error, and the other parts go on working.

KnoxCompat = KnoxCompat or {}
local C = KnoxCompat

local function modVersion(id)
    local ok, v = pcall(function()
        local info = getModInfoByID and getModInfoByID(id)
        return info and info:getModVersion()
    end)
    return ok and v or nil
end

local function words(s)
    local out = {}
    for w in string.gmatch(s or "", "%S+") do out[w] = true end
    return out
end

-- Gunworks (SWMG, Workshop 3722064198) and the packs on it, Escape From Zomboid Firearms
-- (3824755284) among them: a magazine takes a family of rounds, its AmmoType names only
-- one (a Discord player's request, the author 2026-11-06). Their rounds go in by the
-- action's own argument, as the packs' menus do it. Without the mod nothing changes.
local gunworks = nil     -- its Ammo module, false when it isn't here
local familyRounds       -- family -> current registry and accepted round types

-- A pack can register its ammunition after the first magazine has already
-- been inspected. Invalidate once at registration, never scan on a tick.
-- Wrappers keep only the original function, not a Knox table or a player.
-- Author's audit, 2026-12-30.
function C.ammoChanged()
    familyRounds = nil
    if KnoxLoad and KnoxLoad.invalidateAmmo then KnoxLoad.invalidateAmmo() end
end

local function registered(...)
    if KnoxCompat and KnoxCompat.ammoChanged then KnoxCompat.ammoChanged() end
    return ...
end

local function watchRegistration(ammo, name)
    local original = ammo[name]
    local marker = "knox" .. name
    if type(original) ~= "function" or ammo[marker] then return end
    ammo[name] = function(...) return registered(original(...)) end
    ammo[marker] = true
end

function C.knoxHotReload()
    gunworks = nil
    C.ammoChanged()
end

local function gunworksAmmo()
    if gunworks == nil then
        gunworks = false
        local mods = getActivatedMods and getActivatedMods()
        if mods and (mods:contains("SWMG") or mods:contains("\\SWMG")) then
            local ok, ammo = pcall(require, "WeaponSystems/Utils/Ammo")
            if ok and type(ammo) == "table" and type(ammo.GetFamilyForItem) == "function"
                    and type(ammo.GetBulletTypesForFamily) == "function"
                    and type(ammo.GetAutomaticReloadAmmoType) == "function" then
                gunworks = ammo
                watchRegistration(ammo, "RegisterAmmoFamily")
                watchRegistration(ammo, "RegisterItemWithFamily")
            end
        end
    end
    return gunworks
end

--- The round types of a magazine's or a gun's Gunworks family, by the item's type; nil
--- when it has none.
function C.roundsOfType(ft)
    local ammo = gunworksAmmo()
    local family = ammo and ammo.ItemAmmoFamily and ammo.ItemAmmoFamily[ft]
    return family and ammo.GetBulletTypesForFamily(family) or nil
end

--- Does the item (a magazine) take rounds of this type by its Gunworks family?
function C.roundFits(item, key)
    local ammo = gunworksAmmo()
    local family = ammo and ammo.GetFamilyForItem(item)
    if not family then return false end
    -- Some packs also replace a whole family without using the public
    -- registration calls. Only look at the family being asked for.
    local entries = ammo.AmmoFamilies and ammo.AmmoFamilies[family]
    local n = entries and #entries
    local cached = familyRounds and familyRounds[family]
    if not cached or cached.entries ~= entries or cached.n ~= n then
        if cached then C.ammoChanged() end
        local set = {}
        for _, t in ipairs(ammo.GetBulletTypesForFamily(family) or {}) do set[t] = true end
        cached = {entries = entries, n = n, set = set}
        familyRounds = familyRounds or {}
        familyRounds[family] = cached
    end
    return cached.set[key] == true
end

--- The rounds Gunworks would load next into this magazine, by the player's own order of
--- the family; nil when the magazine has no family or none of them is carried.
function C.nextRound(player, item)
    local ammo = gunworksAmmo()
    if ammo and ammo.GetFamilyForItem(item) then return ammo.GetAutomaticReloadAmmoType(player, item) end
    return nil
end

-- Author, 2026-12-30. The Java probe also releases the cursor and the
-- loot panel. Only a fresh Lua VM needs that, not a single-file DEV reload.
local vp = C.viewpointParts

--- What there is of Viewpoint: {present, version, oldpoint, oldpointVersion,
--- has = {part = true}, missing = "..."}. The Java parts (KnoxViewpoint.knoxViewpointParts):
--- cursor, look, view, rows, menu, panel, topdown, oldpoint. Looked up once (the jars
--- are loaded before any Lua runs).
function C.viewpoint()
    if vp then return vp end
    vp = {present = false, has = {}, missing = ""}
    if knoxViewpointParts then
        local s = knoxViewpointParts() or ""
        if s ~= "" then
            local found, missing = string.match(s, "^(.-)|(.*)$")
            vp.present = true
            vp.has = words(found)
            vp.missing = missing or ""
        end
    elseif knoxViewpointCursor then
        -- (a Java part older than v54: what it had worked without a look-up)
        vp.present = true
        vp.has = {cursor = true, look = true, view = true, rows = true}
    end
    if vp.present then
        vp.version = modVersion("Viewpoint")
        vp.oldpoint = vp.has.topdown == true or vp.has.oldpoint == true
        vp.oldpointVersion = vp.oldpoint and modVersion("OldPoint") or nil
    end
    C.viewpointParts = vp
    return vp
end

--- Is this part of the integration on? (Viewpoint here and the part's insides found.)
function C.vpHas(part)
    local v = C.viewpoint()
    return v.present and v.has[part] == true
end

--- Is OldPoint's overhead camera on right now? It shows all around, as the game's camera does.
function C.topDown()
    return C.vpHas("topdown") and knoxViewpointTopDown ~= nil and knoxViewpointTopDown() == true
end

--- Is Viewpoint's first- or third-person view on right now (not its overhead one)?
function C.viewpointLooking()
    if not C.vpHas("view") or not knoxViewpointViewOn or knoxViewpointViewOn() ~= true then return false end
    return not C.topDown()
end

-- Lua parts, named for the log: a function of Viewpoint's that Knox wraps and is not there.
C.luaMissing = {}

--- The table's functions, all there? The names of those missing go to the log line.
function C.luaHas(tableName, t, names)
    if type(t) ~= "table" then
        table.insert(C.luaMissing, tableName)
        return false
    end
    local ok = true
    for _, n in ipairs(names) do
        if type(t[n]) ~= "function" then
            table.insert(C.luaMissing, tableName .. "." .. n)
            ok = false
        end
    end
    return ok
end

--- The container to open for Viewpoint's loot key: it gives the first of what is looked
--- at (a fridge, never its freezer; a car's first part within reach) - the one whose row
--- is chosen is opened instead, in Knox's crosshair panel or in Viewpoint's own.
function C.vpChosen(container)
    local chosen = KnoxCrosshair and KnoxCrosshair.owned and KnoxCrosshair.chosen() or nil
    if not chosen then
        chosen = C.vpHas("menu") and knoxViewpointChosen and knoxViewpointChosen() or nil
    end
    if chosen and container then return chosen end
    return container
end

local function nativeScreen()
    return ViewpointInventory and ViewpointInventory.knoxNative
end

local function routeInventory(inv)
    if inv.knoxOpen == inv.open then return end
    local open, close, release, up = inv.open, inv.close, inv.release, inv.up
    -- Author's audit, 2026-12-30. An input switch (or a failed build)
    -- must not change who answers for an already open screen. Keep a
    -- flag only. No window, character or container is retained here.
    local function native(how, ...)
        local shown = open(how, ...)
        inv.knoxNative = shown == true
        return shown
    end
    inv.open = function(how, ...)
        if not Knox.forPlayer(0) or (inv.knoxNative and how == "back") then return native(how, ...) end
        inv.knoxNative = false
        -- (the key is one toggle: a screen opened otherwise - a click in the world, Knox's
        -- own key - closes with it, and Viewpoint isn't told one is up)
        if KnoxScreen.instance then
            KnoxScreen.instance:close()
            return false
        end
        Knox.viewpointLookAfter = true
        if Knox.open(0) and KnoxScreen.instance then return true end
        Knox.viewpointLookAfter = false
        return native(how, ...)   -- (failed: Viewpoint's own)
    end
    inv.knoxOpen = inv.open
    inv.close = function(...)
        if inv.knoxNative then
            inv.knoxNative = false
            return close(...)
        end
        if KnoxScreen.instance then
            KnoxScreen.instance:close()
            return
        end
        return close(...)
    end
    -- (asked each frame while it is open: closed by Knox itself - Esc - Viewpoint lets go)
    inv.up = function(...)
        if inv.knoxNative then return up(...) end
        if KnoxScreen.instance then return true end
        if Knox.forPlayer(0) then return false end
        return up(...)
    end
    -- (Viewpoint letting go without closing: its view was switched off - Knox's screen stays)
    inv.release = function(...)
        if not inv.knoxNative and (KnoxScreen.instance or Knox.forPlayer(0)) then return end
        inv.knoxNative = false
        return release(...)
    end
end

--- Viewpoint 0.1.7 has an inventory screen of its own: in its views it keeps the
--- inventory key from the game and asks ViewpointInventory to open, close and say
--- whether it is up; the sidebar's bag and heart ask it too (the players' report, the
--- author 2026-11-04: Tab no longer opened Knox with Viewpoint's view on). Where Knox
--- stands in for the game's inventory those answers are Knox's screen; its cursor
--- stays as Knox keeps it (KnoxMain). Returns false with a Viewpoint without that screen.
function C.routeViewpointScreen()
    local inv = ViewpointInventory
    if type(inv) ~= "table" then return false end
    local has = C.luaHas("ViewpointInventory", inv, {"open", "close", "release", "up"})
    if not C.luaHas("ViewpointLoot", ViewpointLoot, {"select"}) or not has then return true end
    routeInventory(inv)
    local select = ViewpointLoot.select
    if ViewpointLoot.knoxSelect ~= select then
        -- (right after open, for its loot key: Knox's screen goes to that container)
        ViewpointLoot.select = function(player, container, ...)
            local n = player and player:getPlayerNum() or 0
            if nativeScreen() or not Knox.forPlayer(n) then return select(player, container, ...) end
            return Knox.open(n, C.vpChosen(container) or ISInventoryPage.GetFloorContainer(n))
        end
        ViewpointLoot.knoxSelect = ViewpointLoot.select
    end
    -- the sidebar's bag and heart: the game's own click, which Knox already answers, as
    -- without Viewpoint (its screen's "character" and "health" tabs are not Knox's)
    local loot = Viewpoint and Viewpoint.Loot
    local ask = type(loot) == "table" and loot.openScreen or nil
    if ask and loot.knoxAsk ~= ask then
        local ok = pcall(function()
            loot.openScreen = function(tab)
                if not nativeScreen() and Knox.forPlayer(0) then return false end
                return ask(tab)
            end
            loot.knoxAsk = loot.openScreen
        end)
        if not ok then table.insert(C.luaMissing, "Viewpoint.Loot.openScreen") end
    end
    return true
end

--- One line in console.txt when a game starts: what was found, what is off.
function C.report()
    local v = C.viewpoint()
    if not v.present then return end
    local on = {}
    for _, n in ipairs({"cursor", "look", "view", "rows", "menu", "panel", "keys", "topdown", "oldpoint"}) do
        if v.has[n] then table.insert(on, n) end
    end
    local off = v.missing
    if #C.luaMissing > 0 then off = (off ~= "" and off .. " " or "") .. table.concat(C.luaMissing, " ") end
    print("[Knox] Viewpoint " .. tostring(v.version or "?")
        .. (v.oldpoint and (", OldPoint " .. tostring(v.oldpointVersion or "?")) or "")
        .. (ViewpointQOL ~= nil and ", Project Viewpoint QOL" or "")
        .. ": " .. table.concat(on, " ")
        .. (off ~= "" and ("; off (not in this version): " .. off) or ""))
end

-- Knox's windows that want the mouse: with any of them open Viewpoint gives the
-- cursor (KnoxMain). By the name of their table; `instance` or a `list`.
local WINDOWS = {"KnoxTVWindow", "KnoxRadioWindow", "KnoxFluidWindow", "KnoxFluidInfo", "KnoxStoveWindow",
                 "KnoxSettings", "KnoxSplitDialog", "KnoxAlarmWindow", "KnoxFoundWindow", "KnoxSlotPicker",
                 "KnoxDevPanel", "KnoxTestBench", "KnoxStudio", "KnoxMenuOrder", "KnoxMenuNewsReader",
                 -- (the author, 2026-10-29: the generator's window came up without a cursor; the
                 -- item size editor the same)
                 "KnoxGeneratorWindow", "KnoxEditor"}
local LISTS = {"KnoxInspectWindow", "KnoxContainerWindow"}

--- Is anything of Knox open that is worked with the mouse? (and which, for the log)
function C.windowOpen()
    if KnoxScreen and KnoxScreen.instance then return true, "KnoxScreen" end
    for _, name in ipairs(WINDOWS) do
        local w = _G[name]
        if w and w.instance then return true, name end
    end
    for _, name in ipairs(LISTS) do
        local w = _G[name]
        if w and w.list and #w.list > 0 then return true, name end
    end
    return false, nil
end

return C
