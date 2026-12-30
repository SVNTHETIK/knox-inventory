-- Every context menu of the game in Knox's look (the mockup's "Context menu"):
-- dark plate with a frame and a shadow, rows with a dark highlight and a sand
-- strip on the left, icons in their own column, chevrons for sub menus.
--
-- Knox's own menu (the author's task for 1.0, 2026-10-18, mockup v1): an item's
-- menu says what it is about on top, its options stand in groups under caps
-- labels, what throws or pours away stands at the bottom in red; a short sub
-- menu (eat all / half / quarter) is chips on its own row; the click or key
-- that does the same on the tile stands at the right; an option that can't be
-- chosen says why under its name.
--
-- The options stay the game's list in the game's order - the game, other mods
-- and the mouse and gamepad code find them by name and index - and the sub menu
-- logic stays the game's; only where each option is drawn changes: a layout of
-- rows maps the list onto the plate. `self.font` stays a game UIFont (other
-- code may measure with it); Knox's font is `knoxFont`.

require "ISUI/ISContextMenu"
require "Knox/KnoxTheme"

KnoxContextMenu = {}
local K = KnoxContextMenu
local T = KnoxTheme

local RED = {r = 0xd9 / 255, g = 0x8a / 255, b = 0x7c / 255}     -- "Выбросить" in the mockup
local HOVER = {r = 0x23 / 255, g = 0x27 / 255, b = 0x2a / 255}
local EDGE = {r = 0x4a / 255, g = 0x4f / 255, b = 0x4f / 255}    -- window frame

-- the game reads Lua files as single bytes: characters beyond ASCII go through string.char
local TIMES = string.char(215)   -- ×

-- the game's "context menu font" option scales the menu
local function sizeScale()
    local f = getCore():getOptionContextMenuFont()
    if f == "Large" then return 1.15 elseif f == "Small" then return 0.9 end
    return 1
end

--- Sizes and font of a menu, from the cell size.
function K.apply(menu)
    T.ensure()
    local c, s = T.cell, sizeScale()
    c = c * (menu.knoxPreviewScale or 1)
    if T.javaFonts then
        menu.knoxFont = T.makeFont("body", c * 0.31 * s)
    else
        menu.knoxFont = menu.font or UIFont.Medium
    end
    menu.knoxJavaFonts = T.javaFonts
    menu.fontHgt = T.fontH(menu.knoxFont)
    menu.itemHgt = math.max(menu.fontHgt + 8, math.floor(c * 0.67 * s + 0.5))
    menu.padTopBottom = math.max(3, math.floor(c / 12))
    menu.knoxPadX = math.floor(c * 0.25 + 0.5)
    menu.knoxIcon = math.floor(c * 0.36 * s + 0.5)
    menu.knoxGap = math.floor(c * 0.21 + 0.5)
    menu.knoxArrow = math.max(3, math.floor(menu.fontHgt / 5))
    menu.scrollIndicatorHgt = math.max(14, math.floor(c * 0.3))
    menu.knoxCell = T.cell
end

local function ensure(menu)
    -- A menu kept open or reused by the game can outlive a DEV font refresh
    -- without changing resolution (the author, 2026-12-25).
    if not menu.knoxFont or menu.knoxCell ~= T.cell or menu.knoxJavaFonts ~= T.javaFonts then
        K.apply(menu)
        menu:calcHeight()
    end
end

local function hasIcon(option)
    return option.knoxIcon ~= nil or option.iconTexture ~= nil or option.itemForTexture ~= nil or option.color ~= nil or option.checkMark
end

--- x of the option names: after the icon column when any option has one.
local function textX(menu)
    for _, k in ipairs(menu.options) do
        if hasIcon(k) then return menu.knoxPadX + menu.knoxIcon + menu.knoxGap end
    end
    return menu.knoxPadX
end

-- Chevron of two 2px lines; dir: 1 right, -1 left, 2 up, -2 down. (x, y) is
-- the tip's base corner, s the half size.
local function chevron(ui, x, y, s, dir, c, a)
    for i = 0, s do
        if dir == 1 then
            ui:drawRect(x + i, y - s + i, 2, 2, a or 1, c.r, c.g, c.b)
            ui:drawRect(x + i, y + s - i, 2, 2, a or 1, c.r, c.g, c.b)
        elseif dir == -1 then
            ui:drawRect(x + s - i, y - s + i, 2, 2, a or 1, c.r, c.g, c.b)
            ui:drawRect(x + s - i, y + s - i, 2, 2, a or 1, c.r, c.g, c.b)
        elseif dir == 2 then
            ui:drawRect(x - i, y + i, 2, 2, a or 1, c.r, c.g, c.b)
            ui:drawRect(x + i, y + i, 2, 2, a or 1, c.r, c.g, c.b)
        else
            ui:drawRect(x - i, y + s - i, 2, 2, a or 1, c.r, c.g, c.b)
            ui:drawRect(x + i, y + s - i, 2, 2, a or 1, c.r, c.g, c.b)
        end
    end
end

-- Target of the open menu ---------------------------------------------------------
-- Knox's tiles and slots that open a menu name its items here; while the menu
-- is up they draw a sand highlight, so it's clear what the menu is about. The
-- menu opened right after takes them for its header (see ISContextMenu:clear).

K.target = nil   -- {items = {item = true}, list = {item...}, playerNum, ms, pending}

function K.setTarget(items, playerNum)
    local set = {}
    for _, it in ipairs(items or {}) do set[it] = true end
    if K.titled and K.titled.playerNum == (playerNum or 0) then K.titled = nil end
    K.target = {items = set, list = items or {}, playerNum = playerNum or 0, ms = getTimestampMs(), pending = true}
end

function K.isTarget(item)
    local t = K.target
    if not t or not item or not t.items[item] then return false end
    local menu = getPlayerContextMenu(t.playerNum)
    if menu and menu:isAnyVisible() then return true end
    K.target = nil   -- the menu is closed
    return false
end

--- Highlight of a menu's item.
function K.drawTarget(ui, x, y, w, h, thickness)
    T.itemWindowHighlight(ui, x, y, w, h, thickness)
end

-- A titled menu ----------------------------------------------------------------------
-- A menu about something that is not an item (the health tab's body part): the
-- next menu of this player made within a second gets this header - the world
-- menu's plate, its icon in a cell, the title and a line under it - and the sand
-- frame; its options stay as they came. color: the title's (the part's state).
K.titled = nil   -- {playerNum, title, sub, icon (a Knox icon name) | tex, color, ms, pending}

function K.setTitle(playerNum, title, sub, icon, color, tex)
    K.titled = {playerNum = playerNum or 0, title = title, sub = sub, icon = icon, tex = tex, color = color,
                ms = getTimestampMs(), pending = true}
end

--- The option under the mouse in any open menu (last frame), and its menu.
function K.hoveredOption()
    local h = K.hover
    if not h then return nil end
    local age = getTimestampMs() - h.ms
    if age < 0 or age > 150 or not h.menu:isVisible() then K.hover = nil return nil end
    return h.option, h.menu
end

-- without the Java part the game's menus stay as they are (see KnoxTheme.active)
if not T.on("menus") then return KnoxContextMenu end

-- The world's menu: made by ISWorldObjectContextMenu.createMenu (a right click on
-- the world); the menu made right after is about that square (see ISContextMenu:clear).
require "ISUI/ISWorldObjectContextMenu"
K.world = nil   -- {playerNum, square, ground (things lying there), ms, pending}
if ISWorldObjectContextMenu and ISWorldObjectContextMenu.createMenu and not ISWorldObjectContextMenu.knoxMarked then
    ISWorldObjectContextMenu.knoxMarked = true
    local createMenu = ISWorldObjectContextMenu.createMenu
    ISWorldObjectContextMenu.createMenu = function(player, worldobjects, x, y, test, ...)
        -- This wrapper may outlive a DEV reload; use the current module.
        local state = KnoxContextMenu
        local parent = state.world
        if not test and type(player) == "number" then
            local sq, ground = nil, 0
            pcall(function()
                for _, o in ipairs(worldobjects or {}) do
                    if o and o.getSquare and o:getSquare() then
                        sq = o:getSquare()
                        break
                    end
                end
                if sq then ground = sq:getWorldObjects():size() end
            end)
            state.world = {playerNum = player, square = sq, ground = ground, ms = getTimestampMs(), pending = true}
        else
            state.world = nil
        end
        -- (a thing whose picture has no name - a body: the game's menu breaks on it while the
        -- character carries something to clear ashes with - its ashes check reads the name.
        -- Viewpoint asks the menu of a body looked at: an error each time it was searched; the
        -- author 2026-11-08. Its square's floor in its place for the call - the menu of its
        -- square, as a right click there makes; the list given back as it was)
        local swapped = nil
        if type(worldobjects) == "table" then
            pcall(function()
                for i, o in ipairs(worldobjects) do
                    local spr = o and o.getSprite and o:getSprite()
                    if spr and not spr:getName() and not o:getSpriteName() then
                        local floor = o:getSquare() and o:getSquare():getFloor()
                        if floor then
                            swapped = swapped or {}
                            swapped[i] = o
                            worldobjects[i] = floor
                        end
                    end
                end
            end)
        end
        -- Even a failing mod must give back the original world object list
        -- and leave no pending title for the following menu (2026-12-30).
        local ok, a, b, c = pcall(createMenu, player, worldobjects, x, y, test, ...)
        if swapped then
            for i, o in pairs(swapped) do worldobjects[i] = o end
        end
        state.world = parent
        if not ok then error(a, 0) end
        return a, b, c
    end
end

-- Groups ----------------------------------------------------------------------------
-- The game's item actions by group, known by their functions (any language;
-- a name without a table is ISInventoryPaneContextMenu's). An option that only
-- opens a sub menu (Eat, Move to) is known by its name, or else by the first
-- known option of its sub menu. Everything else - recipes, other mods' options,
-- Knox's "Inspect" - is "other", in the game's order.

local GROUPS = {"use", "equip", "move", "craft", "other", "danger"}
local GROUP_TITLE = {use = "IGUI_Knox_MenuUse", equip = "IGUI_Knox_MenuEquip", move = "IGUI_Knox_MenuMove",
                     craft = "IGUI_Knox_MenuCraft", other = "IGUI_Knox_MenuOther"}
K.GROUP_TITLE = GROUP_TITLE   -- (the menu order editor names the groups as the menu does)

local BY_FN = {
    use = {"onEatItems", "onDrinkFluid", "onDrinkForThirst", "onLiteratureItems", "onMediaText", "onCheckMap",
           "onInsertMagazine", "onEjectMagazine", "onUnloadBulletsFromMagazine", "onSetAlarm", "onStopAlarm",
           "onMakeUp", "onDyeHair", "onDryMyself", "onWringClothing", "takePill", "onPillsItems", "onConsolidateAll",
           "ISFluidContainerMenu.showInfo", "ISFluidContainerMenu.transferFluids", "AutoDrinkOn", "AutoDrinkOff"},
    equip = {"OnPrimaryWeapon", "OnSecondWeapon", "OnTwoHandsEquip", "onWearItems", "onUnEquip", "onClothingItemExtra",
             "equipHeavyItem", "grabCorpseItem", "ISHotbar.removeItem", "ISHotbar.attachItem"},
    move = {"onGrabItems", "onGrabOneItems", "onGrabHalfItems", "onMoveItemsTo", "onPutItems",
            "onPlaceItemOnGround", "ISInventoryPage.transferAll", "ISInventoryPage.lootAll"},
    craft = {"OnCraft", "onResearchRecipe"},
    danger = {"onDropItems", "onDumpContents", "ISFluidContainerMenu.emptyFluidContainer"},
}
local BY_TEXT = {
    use = {"ContextMenu_Eat", "ContextMenu_OpenAndEat", "ContextMenu_Drink", "ContextMenu_OpenAndDrink"},
    equip = {"ContextMenu_Wear", "ContextMenu_Attach"},
    move = {"ContextMenu_Move_To", "ContextMenu_PlaceItemOnGround"},
    craft = {"ContextMenu_ShowCraftRecipesUsed"},
}

-- On top of an item's menu, without a title, what is used most (the author,
-- 2026-10-18: "the most used ones up"): "Inspect", the item's main action - what
-- a double click on its tile does (eat, wear, read, take in hand); a weapon's:
-- "Attach to" - then the item's own actions (its recipes: "Rip", "Interact").
-- (taking into a hand is not one: "main hand" on top and "off hand" in the group
-- below stood apart - the author, 2026-10-18; both stay together in their group)
local MAIN_FN = {"onEatItems", "onDrinkFluid", "onDrinkForThirst", "onLiteratureItems", "onPillsItems", "onWearItems", "onUnEquip",
                 "ISHotbar.removeItem"}
local MAIN_TEXT = {"ContextMenu_Eat", "ContextMenu_OpenAndEat", "ContextMenu_Drink", "ContextMenu_OpenAndDrink",
                   "ContextMenu_Read", "ContextMenu_Wear", "ContextMenu_Take_pills"}

-- "Put in the container" is gone from Knox's menus (the author, 2026-10-18):
-- Shift / the drag do it
local HIDDEN_FN = {"onPutItems"}

-- The world's menu (the author, 2026-10-18: "the same as the inventory's"; the
-- mockup's choices: objects on top, groups with titles, the dangerous in red at
-- the bottom, a header for the place - and the objects' sub menus the same, under
-- the object's header). Known by the options' names (the world's menu builds
-- them in many files); "%1" in a name is matched by what comes before it. An
-- option opening a sub menu that holds any of these is one of the place's objects
-- (the sink, the curtains); a sub menu holding none of them (another mod's) is "Other".
local WORLD_GROUPS = {"act", "use", "move", "build", "other", "danger"}
local INTERACTION_GROUPS = {"use", "move", "build", "act", "other", "danger"}
local OBJECT_GROUPS = {"use", "act", "move", "build", "other", "danger"}
local WORLD_TITLE = {act = "IGUI_Knox_MenuActions", use = "IGUI_Knox_MenuUse", move = "IGUI_Knox_MenuMove",
                     build = "IGUI_Knox_MenuBuild", other = "IGUI_Knox_MenuOther"}
local WORLD_TEXT = {
    act = {"ContextMenu_Walk_to", "ContextMenu_SitGround", "ContextMenu_SleepOnGround", "ContextMenu_Sleep",
           "ContextMenu_Rest", "ContextMenu_Climb_over",
           -- (the author, 2026-10-25: a window's "Climb through" sat under "Other")
           "ContextMenu_Climb_through"},
    use = {"Fluid_Show_Info", "Fluid_Transfer_Fluids", "ContextMenu_Drink", "ContextMenu_Fill", "ContextMenu_FillOne",
           "ContextMenu_FillAll", "ContextMenu_RefillContainer", "ContextMenu_Wash", "ContextMenu_Turn_On", "ContextMenu_Turn_Off",
           "ContextMenu_StoveSetting",
           -- (a generator's own, the author 2026-10-22: in the main list, not under "Other")
           "ContextMenu_GeneratorInfo", "ContextMenu_GeneratorPlug", "ContextMenu_GeneratorUnplug", "ContextMenu_GeneratorAddFuel",
           "ContextMenu_GeneratorFix",
           "ContextMenu_Open_window", "ContextMenu_Close_window", "ContextMenu_Open_curtains", "ContextMenu_Close_curtains", "ContextMenu_Remove_curtains",
           -- Keep the plank action beside Open window (author, 2026-12-28).
           "ContextMenu_Barricade",
           -- Sheets use separate actions from curtains (author, 2026-12-26).
           "ContextMenu_Add_sheet", "ContextMenu_Remove_sheet",
           "ContextMenu_Open_door", "ContextMenu_Close_door", "ContextMenu_LockDoor", "ContextMenu_UnlockDoor",
           "ContextMenu_Lock_Doors", "ContextMenu_Unlock_Doors", "ContextMenu_OpenLid", "ContextMenu_CloseLid",
           "ContextMenu_Light_fire", "ContextMenu_Put_out_fire", "ContextMenu_ExtinguishFire", "ContextMenu_StopAlarm",
           "ContextMenu_Inspect", "ContextMenu_InspectTrack", "ContextMenu_RemoveDirt", "ContextMenu_RemoveBlood",
           "ContextMenu_Vehicle_Openwindow", "ContextMenu_Vehicle_Closewindow"},
    move = {"ContextMenu_Grab", "ContextMenu_Grab_one", "ContextMenu_Grab_half", "ContextMenu_Grab_all", "ContextMenu_Grab_Corpse",
            "ContextMenu_GeneratorTake", "ContextMenu_Take_Bottle", "ContextMenu_TakeBricks", "ContextMenu_TakeHay",
            "ContextMenu_TakeLogs", "ContextMenu_PickupBrokenGlass"},
    build = {"ContextMenu_Dismantle", "ContextMenu_Disassemble", "ContextMenu_Remove", "ContextMenu_Remove_escape_rope",
             "ContextMenu_Remove_Bait", "ContextMenu_Remove_Trap", "ContextMenu_RemoveCharcoal", "ContextMenu_Remove_Logs",
             "ContextMenu_Clear_Ashes", "ContextMenu_Pickup_Branch", "ContextMenu_Pickup_Stone", "ContextMenu_Pickup_Stones",
             "ContextMenu_Pickup_Twigs", "ContextMenu_Pickup_Log", "ContextMenu_Remove_GroundItem"},
    danger = {"ContextMenu_Destroy", "ContextMenu_DestroyFloor", "ContextMenu_Smash_window", "ContextMenu_Vehicle_Smashwindow"},
}

-- a recipe's icon by what it does (the game's internal names are CamelCase: a
-- capital marks a word - "Rip" is not in "Strips"), else by its category
local RECIPE_ICON = {
    {"Rip", "rip"}, {"Tear", "rip"}, {"Rope", "rope"}, {"Bag", "bag"}, {"Sack", "bag"}, {"Satchel", "bag"},
    {"Backpack", "bag"}, {"Open", "open"}, {"Dismantle", "dismantle"}, {"Disassemble", "dismantle"},
    {"Salvage", "dismantle"}, {"Scrap", "dismantle"}, {"Sharpen", "repair"}, {"Repair", "repair"}, {"Fix", "repair"},
    {"Sew", "sew"}, {"Patch", "sew"}, {"Stitch", "sew"}, {"Cook", "cook"}, {"Bake", "cook"}, {"Fry", "cook"},
    {"Boil", "cook"}, {"Roast", "cook"}, {"Bandage", "bandage"}, {"Pour", "pour"}, {"Fill", "drink"},
}
local RECIPE_CAT = {Cooking = "cook", Tailoring = "sew", Medical = "bandage", Packing = "bag"}

-- a sub menu made of these becomes chips on its row (the first one is the row's own click)
-- each is drawn as a sand square filled that far (the author, 2026-10-18: "a
-- part of a cube, half a cube, a whole cube" - text chips stood out)
local CHIP_TEXT = {ContextMenu_Eat_All = 1, ContextMenu_Eat_Half = 0.5, ContextMenu_Eat_Quarter = 0.25,
                   ContextMenu_PlaceAll = 1, ContextMenu_PlaceHalf = 0.5, ContextMenu_PlaceOne = 0.25}

-- Knox's own icons for the game's options (media/ui/knoxicons/menu_<name>.png,
-- tools/make_menu_icons.ps1): white lines tinted as the row (2026-10-18, the
-- author: one style for every option). By the option's name first (the same
-- function opens "Unpack" and "Move to"), then its function, then a sub menu's
-- first known option. Options Knox doesn't know keep their own pictures.
local ICON_TEXT = {
    ContextMenu_Eat = "eat", ContextMenu_OpenAndEat = "eat", ContextMenu_Drink = "drink", ContextMenu_OpenAndDrink = "drink",
    ContextMenu_Wear = "wear", ContextMenu_Smoke = "smoke", ContextMenu_Read = "read", ContextMenu_ReRead = "read", ContextMenu_CheckMap = "map",
    ContextMenu_Apply_Bandage = "bandage", ContextMenu_Bandage = "bandage",
    -- (the author, 2026-10-25: the game's health window's treatments had none - the
    -- pictures of Knox's own health tab, KnoxHealthCare)
    ContextMenu_Disinfect = "disinfect", ContextMenu_Remove_Bandage = "unbandage",
    ContextMenu_Stitch = "sew", ContextMenu_Remove_Stitch = "unstitch",
    ContextMenu_Remove_Glass = "tweezers", ContextMenu_Remove_Bullet = "tweezers",
    ContextMenu_Splint = "splint", ContextMenu_Remove_Splint = "unsplint", ContextMenu_Clean_Burn = "burn",
    ContextMenu_PlantainCataplasm = "poultice", ContextMenu_ComfreyCataplasm = "poultice", ContextMenu_GarlicCataplasm = "poultice",
    ContextMenu_InsertBulletsInMagazine = "magazine", ContextMenu_InsertBullets = "magazine",
    IGUI_Knox_RMenu_LoadMagazine = "magazine", IGUI_Knox_RMenu_LoadGun = "magazine",
    -- (the game's picture of a brochure, renamed by KnoxInspectWindow - the author 2026-11-13, variant C)
    IGUI_Knox_InspectPicture = "picture",
    ContextMenu_UnloadRounds = "magazine", ContextMenu_EjectMagazine = "magazine", ContextMenu_InsertMagazine = "magazine",
    IGUI_DeviceOptions = "device", ContextMenu_Attach = "attach",
    ContextMenu_Grab = "grab", ContextMenu_Grab_one = "grab", ContextMenu_Grab_half = "grab", ContextMenu_Grab_all = "grab",
    ContextMenu_Move_To = "move", ContextMenu_Unpack = "unpack", ContextMenu_PlaceItemOnGround = "place",
    IGUI_invpage_Transfer_all = "all", IGUI_invpage_Loot_all = "all",
    Fluid_Show_Info = "fluid_info", Fluid_Transfer_Fluids = "fluid_move",
    -- (the author, 2026-10-29: a sink's "Pour on ground" had none)
    Fluid_Empty = "pour", ContextMenu_Pour_on_Ground = "pour",
    IGUI_Knox_Inspect = "inspect", IGUI_invpanel_Inspect = "inspect", ContextMenu_Inspect = "inspect",
    ContextMenu_More = "more", ContextMenu_RenameBag = "rename", IGUI_CraftUI_Favorite = "star", ContextMenu_Unfavorite = "star",
    ContextMenu_ShowCraftRecipesUsed = "recipes", ContextMenu_Repair = "repair",
    ContextMenu_Patch = "sew", ContextMenu_PatchHole = "sew", ContextMenu_AddPadding = "sew", ContextMenu_RemovePatch = "sew",
    IGUI_Knox_Order_Sort = "sort",
    -- a watch's wrists: the hotbar's hands
    -- (the outline hands, as the other icons - the hotbar's are filled: the author, 2026-10-18)
    ContextMenu_LeftWrist = "hand_off", ContextMenu_RightWrist = "hand_main",
    -- Neat Crafting, Neat Building
    IGUI_NC_SearchForCraft = "craft_search", IGUI_NB_BuildingSearch = "build_search",
    -- the world's menu: a sink's washing, the ground (2026-10-18, the author: no icons)
    ContextMenu_Wash = "wash", ContextMenu_Yourself = "wash_self", ContextMenu_WashAllClothing = "wash_clothes",
    ContextMenu_WashAllContainer = "wash_containers", ContextMenu_WashAllWeapon = "wash_weapons",
    ContextMenu_SleepOnGround = "sleep", ContextMenu_Sleep = "sleep", ContextMenu_SitGround = "sit",
    ContextMenu_Walk_to = "walk", ContextMenu_PickupBrokenGlass = "glass",
    -- (the author, 2026-10-25: a window's "Remove broken glass" and "Climb through" had none)
    ContextMenu_RemoveBrokenGlass = "glass", ContextMenu_Climb_through = "climb",
    -- (the author, 2026-11-13: a window's "Remove barricade" had none - the prying of "Dismantle")
    ContextMenu_Unbarricade = "dismantle",
    ContextMenu_Climb_over = "climb",   -- (a fence: the same way over)
    ContextMenu_Fill = "fill", ContextMenu_FillOne = "fill", ContextMenu_FillAll = "fill", ContextMenu_RefillContainer = "fill",
    ContextMenu_Rest = "rest", ContextMenu_Open_window = "window", ContextMenu_Close_window = "window",
    ContextMenu_Open_curtains = "curtains", ContextMenu_Close_curtains = "curtains", ContextMenu_Remove_curtains = "curtains_off",
    ContextMenu_Open_door = "door", ContextMenu_Close_door = "door",
    ContextMenu_LockDoor = "lock", ContextMenu_UnlockDoor = "lock", ContextMenu_Lock_Doors = "lock", ContextMenu_Unlock_Doors = "lock",
    ContextMenu_Smash_window = "smash", ContextMenu_Destroy = "smash", ContextMenu_DestroyFloor = "smash",
    ContextMenu_Turn_On = "light", ContextMenu_Turn_Off = "light",
    -- (the author, 2026-10-22: a lamp's bulb, a stove's settings and a grid's header menu had none)
    ContextMenu_RemoveLightbulb = "bulb_out", ContextMenu_AddLightbulb = "bulb_in", ContextMenu_StoveSetting = "device",
    -- (the author, 2026-10-22: a generator's options had none)
    ContextMenu_GeneratorInfo = "device", ContextMenu_GeneratorPlug = "plug_in", ContextMenu_GeneratorUnplug = "plug_out",
    ContextMenu_GeneratorAddFuel = "fill", ContextMenu_GeneratorFix = "repair", ContextMenu_GeneratorTake = "grab",
    -- (the author, 2026-10-22: the ground's gardening and an item's "unwanted" had none)
    ContextMenu_Gardening = "garden", ContextMenu_Unwanted = "unwanted",
    IGUI_Knox_Order_Rule = "sort_rule", IGUI_Knox_Order_SaveLayout = "layout_save", IGUI_Knox_Order_ForgetLayout = "layout_forget",
    IGUI_Knox_MoveTop = "move_top", IGUI_Knox_MoveUp = "move_up", IGUI_Knox_MoveDown = "move_down",
    -- (the author, 2026-10-29: icons Knox has, for the world's options that had none -
    -- seen in Viewpoint's crosshair panel)
    ContextMenu_Dismantle = "dismantle", ContextMenu_Disassemble = "dismantle",
    ContextMenu_Vehicle_Smashwindow = "smash", ContextMenu_Add_sheet = "curtains",
    IGUI_OpenTrunk = "open", IGUI_CloseTrunk = "open", IGUI_OpenHood = "open", IGUI_CloseHood = "open",
    IGUI_EnterVehicle = "door",
    -- (the author, 2026-10-29: the car's "Mechanics" had none)
    ContextMenu_VehicleMechanics = "repair",
    -- (the author, 2026-11-08: a rain collector's lid, a water cooler's bottle and a brazier's
    -- fire had none in Viewpoint's crosshair panel)
    ContextMenu_OpenLid = "open", ContextMenu_CloseLid = "open", ContextMenu_Take_Bottle = "grab",
    ContextMenu_Light_fire = "burn",
}
local ICON_FN = {
    onEatItems = "eat", onDrinkFluid = "drink", onDrinkForThirst = "drink", onLiteratureItems = "read", onMediaText = "read",
    onCheckMap = "map", onInsertMagazine = "magazine", onEjectMagazine = "magazine", onUnloadBulletsFromMagazine = "magazine",
    onSetAlarm = "clock", onStopAlarm = "clock", onDryMyself = "dry", onWringClothing = "dry", takePill = "pill", onPillsItems = "pill",
    onConsolidateAll = "merge",
    OnPrimaryWeapon = "hand_main", OnSecondWeapon = "hand_off", OnTwoHandsEquip = "hands",
    -- (the ways to wear a thing - a belt bag in front or behind, a cap's peak:
    -- "Wear"'s sub menu had no icons, the author 2026-10-18)
    onWearItems = "wear", onClothingItemExtra = "wear", onUnEquip = "unequip", equipHeavyItem = "grab", grabCorpseItem = "grab",
    onGrabItems = "grab", onGrabOneItems = "grab", onGrabHalfItems = "grab", onMoveItemsTo = "move", onPutItems = "put",
    onPlaceItemOnGround = "place", ["ISInventoryPage.transferAll"] = "all", ["ISInventoryPage.lootAll"] = "all",
    onDropItems = "drop", onDumpContents = "pour", ["ISFluidContainerMenu.emptyFluidContainer"] = "pour",
    ["ISFluidContainerMenu.showInfo"] = "fluid_info", ["ISFluidContainerMenu.transferFluids"] = "fluid_move",
    onInspectClothing = "sew", onRenameBag = "rename", onRenameFood = "rename", onRenameMap = "rename",
    onFavorite = "star", OnCraft = "craft", OnNewCraft = "craft", onResearchRecipe = "recipes",
    onAddItemInEvoRecipe = "cook", removePatch = "sew", removeAllPatches = "sew",
    ["ISHotbar.removeItem"] = "unequip", ["ISHotbar.attachItem"] = "attach",
    AutoDrinkOn = "autodrink", AutoDrinkOff = "autodrink",
}

local function fnOf(path)
    local tbl, name = string.match(path, "^([%w_]+)%.([%w_]+)$")
    local t
    if tbl == "ISInventoryPage" then t = ISInventoryPage
    elseif tbl == "ISFluidContainerMenu" then t = ISFluidContainerMenu
    elseif tbl == "ISHotbar" then t = ISHotbar
    else t, name = ISInventoryPaneContextMenu, path end
    return t and t[name]
end

-- built at the first menu: by then every file (and Knox's own patches of them) is loaded
local known
local function knownTables()
    if known then return known end
    known = {group = {}, text = {}, chip = {}, mainFn = {}, mainText = {}, hidden = {}}
    for g, list in pairs(BY_FN) do
        for _, path in ipairs(list) do
            local f = fnOf(path)
            if f then known.group[f] = g end
        end
    end
    for g, list in pairs(BY_TEXT) do
        for _, key in ipairs(list) do known.text[getText(key)] = g end
    end
    for n, path in ipairs(MAIN_FN) do
        local f = fnOf(path)
        if f then known.mainFn[f] = n end
    end
    for _, key in ipairs(MAIN_TEXT) do known.mainText[getText(key)] = true end
    for _, path in ipairs(HIDDEN_FN) do
        local f = fnOf(path)
        if f then known.hidden[f] = true end
    end
    known.craft = fnOf("OnNewCraft")
    known.unhook = fnOf("ISHotbar.removeItem")
    known.unequipText = getText("ContextMenu_Unequip")
    known.attach = getText("ContextMenu_Attach")
    for key, frac in pairs(CHIP_TEXT) do known.chip[getText(key)] = frac end
    known.inspect = getText("IGUI_Knox_Inspect")
    known.take = getText("ContextMenu_GeneratorTake")
    known.groundActions = {
        [getText("ContextMenu_Walk_to")] = true,
        [getText("ContextMenu_SitGround")] = true,
        [getText("ContextMenu_SleepOnGround")] = true,
    }
    known.iconText, known.iconFn, known.tex, known.iconPrefix = {}, {}, {}, {}
    for key, icon in pairs(ICON_TEXT) do
        local text = getText(key)
        if text ~= key then
            known.iconText[text] = icon
            -- (a name with a thing in it - "Smash %1" - by what comes before the thing)
            local pre = string.match(text, "^(.-)%%1")
            pre = pre and string.gsub(pre, "%s+$", "")
            if pre and pre ~= "" then table.insert(known.iconPrefix, {pre, icon}) end
        end
    end
    for path, icon in pairs(ICON_FN) do
        local f = fnOf(path)
        if f then known.iconFn[f] = icon end
    end
    -- the world's: by the name, or by what comes before its "%1"
    known.worldText, known.worldPrefix = {}, {}
    for g, list in pairs(WORLD_TEXT) do
        for _, key in ipairs(list) do
            local text = getText(key)
            if text ~= key then
                local pre = string.match(text, "^(.-)%%1")
                if pre then
                    pre = string.gsub(pre, "%s+$", "")
                    if pre ~= "" then table.insert(known.worldPrefix, {pre, g}) end
                else
                    known.worldText[text] = g
                end
            end
        end
    end
    return known
end

local function texOf(icon)
    local kt = knownTables()
    if kt.tex[icon] == nil then
        local path = string.find(icon, "/", 1, true) and icon or ("media/ui/knoxicons/menu_" .. icon .. ".png")
        kt.tex[icon] = getTexture(path) or false
    end
    return kt.tex[icon] or nil
end

local function recipeName(o)
    local recipe = o.param1
    if not recipe then return "" end
    local ok, name = pcall(function() return recipe:getName() end)
    return ok and tostring(name or "") or ""
end

-- Author, 2026-12-26: bag, rope, rip. Keep unrelated options in their slots.
local sheetRank = {MakeSheetSlingBag = 1, CraftSheetRope = 2, RipSheets = 3}
local function orderSheetRecipes(menu, rest, craft)
    local slots, options
    if not craft then return end
    for pos, i in ipairs(rest) do
        local o = menu.options[i]
        if o.onSelect == craft then
            local rank = sheetRank[recipeName(o)]
            if rank then
                if not slots then slots, options = {}, {} end
                if not options[rank] then
                    table.insert(slots, pos)
                    options[rank] = i
                end
            end
        end
    end
    if not slots then return end
    local nextSlot = 1
    for rank = 1, 3 do
        if options[rank] then
            rest[slots[nextSlot]] = options[rank]
            nextSlot = nextSlot + 1
        end
    end
    return options[3]
end

--- A recipe option's icon name by its recipe (OnNewCraft's first parameter).
local function recipeIcon(o)
    local recipe = o.param1
    if not recipe then return "craft" end
    local name = recipeName(o)
    for _, kw in ipairs(RECIPE_ICON) do
        if string.find(name, kw[1], 1, true) then return kw[2] end
    end
    local ok2, cat = pcall(function() return recipe:getCategory() end)
    if ok2 and cat and RECIPE_CAT[tostring(cat)] then return RECIPE_CAT[tostring(cat)] end
    return "craft"
end

--- Knox's icon of an option (a texture), or nil.
local function iconOf(menu, o, depth)
    -- (a colour box - the game's white square tinted - or "back")
    if (o.color ~= nil and o.iconTexture == Texture.getWhite()) or o.isDefaultOption then return nil end
    -- (an option that names its own Knox icon: the health tab's treatments)
    if o.knoxIconKey then return texOf(o.knoxIconKey) end
    local kt = knownTables()
    if o.knoxInteract then return texOf("craft") end
    if o.onSelect and o.onSelect == kt.craft then return texOf(recipeIcon(o)) end
    local icon = kt.iconText[o.name] or (o.onSelect and kt.iconFn[o.onSelect])
    if not icon and o.subOption and depth < 2 then
        local sub = menu:getSubMenu(o.subOption)
        for _, so in ipairs(sub and sub.options or {}) do
            if not so.isDefaultOption then
                local t = iconOf(sub, so, depth + 1)
                if t then return t end
            end
        end
    end
    return icon and texOf(icon) or nil
end

local function groupOf(menu, o, depth)
    local kt = knownTables()
    local g = (o.onSelect and kt.group[o.onSelect]) or kt.text[o.name]
    if g then return g end
    if o.subOption and depth < 2 then
        local sub = menu:getSubMenu(o.subOption)
        for _, so in ipairs(sub and sub.options or {}) do
            if not so.isDefaultOption then
                local sg = groupOf(sub, so, depth + 1)
                if sg ~= "other" then return sg end
            end
        end
    end
    return "other"
end

-- The world's menu -----------------------------------------------------------------

--- A world option's group (WORLD_TEXT; the item tables' functions too); one
--- opening a sub menu goes by what is in it - on the place's own menu (`root`)
--- such a sub menu with anything known in it is one of the place's "object"s.
local function worldGroupOf(menu, o, depth, root)
    local kt = knownTables()
    local name = o.name or ""
    local g = kt.worldText[name]
    if not g then
        for _, p in ipairs(kt.worldPrefix) do
            if string.sub(name, 1, #p[1]) == p[1] then
                g = p[2]
                break
            end
        end
    end
    if not g and o.onSelect then
        local ig = kt.group[o.onSelect]
        if ig == "danger" or ig == "move" then g = ig elseif ig then g = "use" end
    end
    if g then return g end
    if o.subOption and depth < 2 then
        local sub = menu:getSubMenu(o.subOption)
        for _, so in ipairs(sub and sub.options or {}) do
            if not so.isDefaultOption then
                local sg = worldGroupOf(sub, so, depth + 1, false)
                if sg ~= "other" then return root and "object" or sg end
            end
        end
    end
    return "other"
end

--- Knox's icon name of a world option by its name, or nil: the whole name; else
--- (Viewpoint glues a sub menu's option to the sub menu's name - "Wash: Yourself")
--- the option's own name, then the sub menu's; else a name with a thing in it
--- ("Smash Rear Window") by its start; else the function behind it, as the
--- right-click menu has it (the author, 2026-10-29: the panel's rows lacked icons
--- Knox has).
local function worldIcon(kt, name, fn)
    local icon = kt.iconText[name]
    if icon then return icon end
    local last, first = string.match(name, "^.*: (.-)$"), string.match(name, "^(.-): ")
    icon = (last and kt.iconText[last]) or (first and kt.iconText[first])
    if icon then return icon end
    for _, p in ipairs(kt.iconPrefix) do
        if string.sub(name, 1, #p[1]) == p[1] or (last and string.sub(last, 1, #p[1]) == p[1]) then return p[2] end
    end
    return fn and kt.iconFn[fn] or nil
end

--- Knox's icon (a texture or nil) and world group ("danger"...) of an option
--- of the world's menu by its name (and the function it runs, when known):
--- Viewpoint's crosshair actions are those options (KnoxCrosshair; the author,
--- 2026-10-25).
local function worldGroupByName(kt, name)
    local g = kt.worldText[name]
    if g then return g end
    for _, p in ipairs(kt.worldPrefix) do
        if string.sub(name, 1, #p[1]) == p[1] then return p[2] end
    end
    return nil
end

function K.worldLook(name, fn)
    local kt = knownTables()
    -- (the group as the right-click menu finds it: the name, a sub menu's option by its own
    -- name and then the sub menu's, the function behind it - the panel's groups, the author
    -- 2026-10-29)
    local g = worldGroupByName(kt, name)
    if not g then
        local last, first = string.match(name, "^.*: (.-)$"), string.match(name, "^(.-): ")
        g = (last and worldGroupByName(kt, last)) or (first and worldGroupByName(kt, first))
    end
    if not g and fn then
        local ig = kt.group[fn]
        if ig == "danger" or ig == "move" then g = ig elseif ig then g = "use" end
    end
    local icon = worldIcon(kt, name, fn)
    return icon and texOf(icon) or nil, g
end

--- The world's menu this one belongs to (it, or the menu it hangs from) and how deep it is.
local function worldOf(menu)
    local m, n = menu, 0
    while m.parent and n < 8 do m, n = m.parent, n + 1 end
    return m.knoxWorld or m.knoxTitled, n
end

--- The option of the parent menu that opens this sub menu, and the parent.
local function parentOption(menu)
    local p = menu.parent
    if not p then return nil end
    for _, o in ipairs(p.options) do
        if o.subOption and p:getSubMenu(o.subOption) == menu then return o, p end
    end
    return nil
end

--- The header of a world menu: the place (the root: its room, or indoors /
--- outdoors) or one of its objects (a sub menu opened from it); nil otherwise.
local function worldHeadOf(menu)
    local w, depth = worldOf(menu)
    if not w or not T.javaFonts then return nil end
    if w.title then
        -- a titled menu (K.setTitle): its header on the root only
        if depth > 0 then return nil end
        return {kind = "title", title = w.title, sub = w.sub, icon = w.icon and texOf(w.icon) or nil,
                tex = w.tex, color = w.color}
    end
    if depth == 0 then
        local sq = w.square
        local room = sq and sq:getRoom()
        local title
        if room then
            local rn = room:getName()
            title = (rn and getTextOrNull("IGUI_Knox_Room_" .. rn)) or getText("IGUI_Knox_PlaceInside")
        else
            title = getText("IGUI_Knox_PlaceOutside")
        end
        return {kind = "place", title = title, icon = texOf("here"), ground = w.ground}
    elseif depth == 1 then
        local o, p = parentOption(menu)
        if not o or worldGroupOf(p, o, 0, true) ~= "object" then return nil end
        -- (no Knox icon for it: the game's own picture of the option - never an
        -- empty cell, the author 2026-10-18)
        local icon = o.knoxIcon or iconOf(p, o, 0)
        return {kind = "object", title = o.name, icon = icon, tex = (not icon) and o.iconTexture or nil}
    end
    return nil
end

--- The options of a short sub menu as chips: {label, option}, smallest first; nil
--- when it isn't one (mouse only: on a gamepad the sub menu stays).
local function chipsOf(menu, o, row, sub)
    if not o.subOption or o.onSelect or o.notAvailable or o.isDisabled then return nil end
    if JoypadState.players[menu.player + 1] then return nil end
    sub = sub or menu:getSubMenu(o.subOption)
    if not sub then return nil end
    -- If a row is supplied, check its existing choices without allocating
    -- more. The game pools options; the same number is not enough.
    local kt = knownTables()
    local shown = row and row.chips
    local list = not row and {}
    local n = 0
    for _, so in ipairs(sub.options) do
        if not so.isDefaultOption then
            local frac = kt.chip[so.name]
            if not frac or not so.onSelect or so.subOption or so.notAvailable or so.isDisabled then return nil end
            n = n + 1
            if n > 4 then return nil end
            if shown then
                local c = shown[#shown - n + 1]
                if not c or c.option ~= so or c.frac ~= frac or c.fn ~= so.onSelect
                    or c.target ~= so.target or c.p1 ~= so.param1 then return nil end
            elseif list then
                table.insert(list, 1, {frac = frac, option = so, fn = so.onSelect, target = so.target, p1 = so.param1})
            end
        end
    end
    if n == 0 or (shown and #shown ~= n) then return nil end
    return list or shown or true  -- true: the previous row can now show chips
end

--- Why an option can't be chosen: the first line of its tooltip, without the markup, or nil.
local function reasonOf(o)
    if not (o.notAvailable or o.isDisabled) then return nil end
    local d = o.toolTip and o.toolTip.description
    if type(d) ~= "string" then return nil end
    -- (a recipe's tooltip lists what it needs line by line: the first one says enough)
    d = string.gsub(d, "<%s*LINE%s*>", "\n")
    d = string.gsub(d, "<%s*BR%s*>", "\n")
    for line in string.gmatch(d, "[^\n]+") do
        if string.find(string.gsub(line, "<[^>]*>", ""), "%S") then
            d = line
            break
        end
    end
    d = string.gsub(d, "<[^>]*>", " ")
    d = string.gsub(d, "%s+", " ")
    d = string.match(d, "^%s*(.-)%s*$")
    if d == "" then return nil end
    return d
end

--- A tooltip of several lines (the game's "Disassemble": the name, the skill, the
--- tools, what is missing in red): its first line says nothing of why - in a world
--- menu it is shown whole on hover, not cut to that line under the name (the
--- author's bench, 2026-10-28: "Name: Brown coffee table" stood under the option).
local function isTable(o)
    local d = o.toolTip and o.toolTip.description
    if type(d) ~= "string" then return false end
    local _, n = string.gsub(d, "<%s*LINE%s*>", "")
    local _, m = string.gsub(d, "<%s*BR%s*>", "")
    return n + m >= 2
end

-- Layout -----------------------------------------------------------------------------

--- What the menu is about: its first item, the name to show (and how many);
--- nil for a menu not opened on Knox's items (and sub menus). The header itself
--- is the item tooltip's (KnoxTooltip.header): the tooltip turns into the menu.
local function headOf(menu)
    local t = menu.knoxTarget
    local list = t and t.list
    local item = list and list[1]
    if (menu.parent and not menu.knoxPreview) or not item or not instanceof(item, "InventoryItem") then return nil end
    if not (T.javaFonts and KnoxTooltip and KnoxTooltip.header) then return nil end
    local same = true
    for _, it in ipairs(list) do
        if it:getFullType() ~= item:getFullType() then same = false end
    end
    local player = getSpecificPlayer(menu.player or 0)
    local name = (player and item:getName(player)) or item:getName() or ""
    local plain = name
    if #list > 1 then name = same and (name .. "  " .. TIMES .. #list) or (name .. "  +" .. (#list - 1)) end
    return {item = item, name = name, plainName = plain, same = same}
end

--- An option's own function, or (an option that opens a sub menu) its first one's.
local function firstFn(menu, o)
    if o.onSelect then return o.onSelect end
    local sub = o.subOption and menu:getSubMenu(o.subOption)
    for _, so in ipairs(sub and sub.options or {}) do
        if not so.isDefaultOption and so.onSelect then return so.onSelect end
    end
    return nil
end

--- The index of the item's main action in its menu (see MAIN_FN), or nil.
local function mainOf(menu, head, from)
    local kt = knownTables()
    local item = head.item
    local weapon = instanceof(item, "HandWeapon")
    local best, bestN = nil, 1000
    for i = from, #menu.options do
        local o = menu.options[i]
        local n
        if weapon and o.name == kt.attach then
            n = 0                                       -- a weapon: "Attach to"
        elseif kt.mainText[o.name] then
            n = 1
        else
            local f = firstFn(menu, o)
            n = f and kt.mainFn[f]
        end
        if n and not o.notAvailable and n < bestN then best, bestN = i, n end
    end
    return best
end

--- The item's sub menu of recipes, named as the item: "Interact" (the author, 2026-10-18).
local function isInteract(menu, head, o)
    if not (head and o.subOption) or o.onSelect then return false end
    local kt = knownTables()
    if o.name ~= head.item:getDisplayName() and o.name ~= head.plainName then return false end
    return firstFn(menu, o) == kt.craft
end

local function chipSide() return T.fontH(T.fontTile) end
local function chipW() return chipSide() + 10 end
local function nameOf(o) return o.knoxName or o.name end

local function rootMenu(menu)
    local m, n = menu, 0
    while m.parent and n < 8 do m, n = m.parent, n + 1 end
    return m
end

--- Is this one of Knox's item menus (it, or the menu it hangs from, is about Knox's items)?
local function itemMenuOf(menu)
    return menu.knoxPreview or rootMenu(menu).knoxTarget ~= nil
end

--- What else a recipe takes, besides the item itself: the things its tooltip
--- listed (the game's recipe tooltip, on hover, in its own look - the author,
--- 2026-10-18), now under the option's name. Kept on the tooltip, made once.
local function needsOf(o)
    local tip = o.toolTip
    if not (tip and tip.logic) then return nil end
    if tip.knoxNeeds then return tip.knoxNeeds end
    local out, seen = {}, {}
    local own = o.target and o.target.getFullType and o.target:getFullType()
    local ok, items = pcall(function() return tip.logic:getRecipeData():getAllInputItems() end)
    if ok and items then
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            local ft = it and it:getFullType()
            if ft and ft ~= own and not seen[ft] then
                seen[ft] = true
                table.insert(out, it)
            end
        end
    end
    tip.knoxNeeds = out
    return out
end

--- How wide the rows want the menu (the header takes the width it is given).
local function rowsWidth(menu, L)
    local tx, gap = textX(menu), menu.knoxGap
    local maxW = 0
    for _, r in ipairs(L.rows) do
        local w = 0
        if r.kind == "opt" then
            local o = menu.options[r.i]
            w = tx + T.measure(menu.knoxFont, nameOf(o)) + gap * 2 + menu.knoxArrow + menu.knoxPadX
            if r.chips then w = w + #r.chips * chipW() end
        elseif r.kind == "label" then
            w = menu.knoxPadX * 2 + T.measure(T.fontTile, T.upper(r.text)) + menu.knoxGap * 3 + menu.knoxArrow
        end
        if w > maxW then maxW = w end
    end
    return maxW
end

--- The menu's width; with a header, at least the tooltip's, and the header at
--- that width (a book's long name wraps instead of widening the menu).
local function finish(menu, L)
    local W = math.max(rowsWidth(menu, L), T.cell * 3)
    local r = L.rows[1]
    if r and r.kind == "head" then
        local gap = KnoxTooltip.GAP or 8
        W = math.max(W, KnoxTooltip.baseWidth())
        -- (coming from the tooltip: as wide as it, the header the same to the pixel)
        -- (kept while the menu is up: once the motion ended it fell back to its
        -- own width, and the header wrapped anew - the author, 2026-10-18)
        -- (and opened the other way - no tooltip up, another menu just before - the
        -- tooltip's width all the same, measured: the header was another size, 2026-10-18)
        if menu.knoxHeadW == nil then
            menu.knoxHeadW = menu.knoxFromW or (KnoxTooltip.widthFor and KnoxTooltip.widthFor(r.head.item, menu.player)) or false
        end
        if menu.knoxHeadW then W = math.max(W, menu.knoxHeadW) end
        r.gap = gap
        -- (the plate's own padding is above it already: the header as far from
        -- the plate's top edge as in the tooltip, GAP - not padding + GAP)
        r.top = math.max(0, gap - menu.padTopBottom)
        r.hd = KnoxTooltip.header(r.head.item, r.head.name, W - gap * 2)
        r.h = r.top + r.hd.h + math.floor(gap / 2)
        for n = 2, #L.rows do L.rows[n].y = L.rows[n].y + r.h end
        L.h = L.h + r.h
    elseif r and r.kind == "whead" then
        -- the world's header: a plate as an item's, its icon in a cell, the
        -- name and (the place's) what is in it under it; a long line slides
        local gap = (KnoxTooltip and KnoxTooltip.GAP) or 8
        local hH, sH = T.fontH(T.fontHeader), T.fontH(T.fontTile)
        local hasSub = r.wh.sub ~= nil and r.wh.sub ~= ""
        local m = math.max(4, math.floor(T.pad * 0.6))
        local ph = m * 2 + hH + (hasSub and (sH + 2) or 0)
        local cell = ph - m * 2
        local text = math.max(T.measure(T.fontHeader, r.wh.title or ""), hasSub and math.min(T.measure(T.fontTile, r.wh.sub), T.cell * 4) or 0)
        W = math.max(W, gap * 2 + m * 3 + cell + text)
        r.gap, r.m, r.ph, r.cell, r.hasSub = gap, m, ph, cell, hasSub
        r.top = math.max(0, gap - menu.padTopBottom)
        r.h = r.top + ph + math.floor(gap / 2)
        for n = 2, #L.rows do L.rows[n].y = L.rows[n].y + r.h end
        L.h = L.h + r.h
    end
    L.w = W
    return L
end

-- The order of an item menu's options (the author, 2026-11-10: "an editor to change the
-- default order of the context menu's options right in the game"; KnoxMenuOrder). The
-- menu is cut into sections - the top without a title, then the groups - and the author's
-- order (media/knox/menu_order.txt in the mod, the same for every player) moves options
-- between them and within them. An option is known by what it does, not by its words:
-- the game's function behind it, or on top its role there (the item's main action, its
-- recipes...), so one order fits every language and every item that has it.

K.ORDER_FILE = "media/knox/menu_order.txt"
K.order = {groups = nil, lists = {}}   -- groups: the middle groups' order; lists[section] = {id...}
K.SECTIONS = {"top", "use", "equip", "move", "craft", "other", "danger"}   -- the game's own order

local fnNames = nil
local function fnName(f)
    if not fnNames then
        fnNames = {}
        for _, pair in ipairs({{"", ISInventoryPaneContextMenu}, {"ISInventoryPage.", ISInventoryPage},
                               {"ISFluidContainerMenu.", ISFluidContainerMenu}, {"ISHotbar.", ISHotbar},
                               -- ("Place" of furniture: known by its function, not by its words in one language)
                               {"ISMoveableContextMenu.", ISMoveableContextMenu}}) do
            if pair[2] then
                for k, v in pairs(pair[2]) do
                    if type(v) == "function" and fnNames[v] == nil then fnNames[v] = pair[1] .. k end
                end
            end
        end
    end
    return fnNames[f]
end

--- What an option is to the order: "fn:<the game's function>", "sub:<its sub menu's first
--- function>", or its words for anything else (another mod's option).
local function optionId(menu, o)
    local f = o.onSelect and fnName(o.onSelect)
    if f then return "fn:" .. f end
    if o.subOption then
        local sf = firstFn(menu, o)
        local n = sf and fnName(sf)
        if n then return "sub:" .. n end
    end
    return "text:" .. tostring(o.name)
end

local function deviceOption(o)
    return ISRadioAndTvMenu and o.onSelect and not (o.notAvailable or o.isDisabled)
        and (o.onSelect == ISRadioAndTvMenu.openRadioPanel or o.onSelect == ISRadioAndTvMenu.openTvPanel)
end

--- The options of a menu as the layout sees them: the first after the "back" ones, the
--- rest, "Inspect", "Take the generator", and the world's available "Device Options".
local function splitOptions(menu, worldMenu)
    local kt = knownTables()
    local first = 1
    while menu.options[first] and menu.options[first].isDefaultOption do first = first + 1 end
    local rest, inspect, take, devices = {}, nil, nil, nil
    for i = first, #menu.options do
        local o = menu.options[i]
        if o.onSelect and kt.hidden[o.onSelect] then
            -- (left out)
        elseif worldMenu and deviceOption(o) then
            -- Device Options leads the world menu when it can be used (the author, 2026-12-26).
            devices = devices or {}
            table.insert(devices, i)
        elseif o.name == kt.take and not take and not o.notAvailable and not o.isDisabled then
            take = i
        elseif o.name == kt.inspect and not inspect then
            inspect = i
        else
            table.insert(rest, i)
        end
    end
    return first, rest, inspect, take, devices
end

-- A submenu such as Grab counts as one interaction if any of its choices
-- can be used. Ignore the gamepad's Back row and unavailable choices.
local function worldAvailable(menu, o, depth)
    if o.isDefaultOption or o.notAvailable or o.isDisabled then return false end
    if not o.subOption then return o.onSelect and true or false end
    if depth >= 6 then return false end
    local sub = menu:getSubMenu(o.subOption)
    if not sub then return false end
    for _, child in ipairs(sub.options) do
        if worldAvailable(sub, child, depth + 1) then return true end
    end
    return false
end

--- The sections in the author's order: the top, the groups as he set them, "danger" last.
function K.sectionKeys()
    local out = {"top"}
    local seen = {top = true, danger = true}
    for _, g in ipairs(K.order.groups or {}) do
        if GROUP_TITLE[g] and not seen[g] then
            seen[g] = true
            table.insert(out, g)
        end
    end
    for _, g in ipairs(GROUPS) do
        if not seen[g] then
            seen[g] = true
            table.insert(out, g)
        end
    end
    table.insert(out, "danger")
    return out
end

--- An item menu cut into sections {{key, rows = {{i, id}...}}...}: "top" first, the
--- groups, "danger" last; `useOrder` - in the author's order, else the game's own.
local function sectionsOf(menu, head, first, rest, inspect, useOrder)
    local kt = knownTables()
    local top, taken = {}, {}
    local function put(i, id)
        table.insert(top, {i = i, id = id})
        taken[i] = true
    end
    if inspect then put(inspect, "knox:inspect") end
    local main = mainOf(menu, head, first)
    if main and main ~= inspect then put(main, "role:main") end
    -- "Attach to" (a quick slot) is on top for anything that has it, not only weapons
    -- (the author, 2026-10-19: a canteen's was down in the group)
    for _, i in ipairs(rest) do
        local o = menu.options[i]
        if not taken[i] and o.name == kt.attach and not o.notAvailable then put(i, "role:attach") end
    end
    for _, i in ipairs(rest) do
        local o = menu.options[i]
        if not taken[i] and ((o.onSelect and o.onSelect == kt.craft) or isInteract(menu, head, o)) then put(i, "role:craft") end
    end
    -- clothes' "Holes and patches" (the game's garment window) right after "Rip" (the author, 2026-11-10)
    local garment = ISInventoryPaneContextMenu and ISInventoryPaneContextMenu.onInspectClothing
    for _, i in ipairs(rest) do
        local o = menu.options[i]
        if not taken[i] and garment and o.onSelect == garment then put(i, "role:garment") end
    end
    local groups = {top = top}
    for _, i in ipairs(rest) do
        if not taken[i] then
            local g = groupOf(menu, menu.options[i], 0)
            groups[g] = groups[g] or {}
            table.insert(groups[g], {i = i, id = optionId(menu, menu.options[i])})
        end
    end
    local moved = false
    if useOrder then
        for _, list in pairs(K.order.lists) do
            if #list > 0 then moved = true break end
        end
    end
    if not moved then
        -- No row overrides: keep each list already in game order. A custom
        -- section order alone only changes which list is drawn first.
        local out = {}
        local keys = useOrder and K.order.groups and K.sectionKeys() or K.SECTIONS
        for _, key in ipairs(keys) do table.insert(out, {key = key, rows = groups[key] or {}}) end
        return out
    end
    -- the author's order: an option listed goes to its list's section, at its place there;
    -- one not listed stays in its own section after the listed ones, in the game's order
    local where = {}
    for key, list in pairs(K.order.lists) do
        for r, id in ipairs(list) do where[id] = {key = key, rank = r} end
    end
    local out, byKey = {}, {}
    for _, key in ipairs(K.sectionKeys()) do
        local sec = {key = key, rows = {}}
        byKey[key] = sec
        table.insert(out, sec)
    end
    local seq = 0
    for _, key in ipairs(K.SECTIONS) do
        for _, r in ipairs(groups[key] or {}) do
            seq = seq + 1
            local w = where[r.id]
            local dest = (w and byKey[w.key]) or byKey[key]
            r.rank, r.seq = w and w.rank or 100000, seq
            table.insert(dest.rows, r)
        end
    end
    for _, sec in ipairs(out) do
        KnoxSort(sec.rows, function(a, b)
            if a.rank ~= b.rank then return a.rank < b.rank end
            return a.seq < b.seq
        end)
    end
    return out
end

--- Read the author's order (at the start, and after the editor writes it).
function K.loadOrder()
    K.order = {groups = nil, lists = {}}
    if not getModFileReader then return end
    local ok, r = pcall(getModFileReader, KnoxModId or "KnoxInventory", K.ORDER_FILE, false)
    if not ok or not r then return end
    local line = r:readLine()
    while line do
        local key, rest = string.match(line, "^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if key and rest then
            local list = {}
            for id in string.gmatch(rest, "[^|]+") do
                id = string.match(id, "^%s*(.-)%s*$")
                if id ~= "" then table.insert(list, id) end
            end
            if key == "groups" then K.order.groups = list else K.order.lists[key] = list end
        end
        line = r:readLine()
    end
    r:close()
end

--- Write the author's order into the mod (the editor, DEV mode only).
function K.saveOrder()
    if not (KnoxTestBench and KnoxTestBench.devOn and KnoxTestBench.devOn()) then return false end
    local id = T.MOD_ID or KnoxModId or "KnoxInventory"
    if id ~= "KnoxInventory" then return false end
    local lines = {
        "# Knox Inventory: the order of item menu options, the same for every player (the menu order editor, DEV).",
        "# section = id | id | ...  (top, use, equip, move, craft, other, danger); groups = the groups' order."
    }
    if K.order.groups and #K.order.groups > 0 then lines[#lines + 1] = "groups = " .. table.concat(K.order.groups, " | ") end
    for _, key in ipairs(K.SECTIONS) do
        local list = K.order.lists[key]
        if list and #list > 0 then lines[#lines + 1] = key .. " = " .. table.concat(list, " | ") end
    end
    local text = table.concat(lines, "\r\n") .. "\r\n"
    -- B42.23 removed the Lua writer. A refused save must not retry through the old API.
    if knoxWriteMenuOrder then return knoxWriteMenuOrder(text) end
    local w = getModFileWriter and getModFileWriter(id, K.ORDER_FILE, true, false)
    if not w then return false end
    w:write(text)
    w:close()
    return true
end

--- For the editor: the menu's sections in the author's order and in the game's own, each row
--- {id, name, icon} (options of one id together: recipes of every kind are one "Rip, ...").
function K.orderSnapshot(menu)
    local head = headOf(menu)
    if not head then return nil end
    local first, rest, inspect = splitOptions(menu)
    local function rowsOf(sections)
        local out = {}
        for _, sec in ipairs(sections) do
            local rows, byId = {}, {}
            for _, r in ipairs(sec.rows) do
                local o = menu.options[r.i]
                local name = isInteract(menu, head, o) and getText("IGUI_Knox_MenuInteract") or tostring(o.name)
                local row = byId[r.id]
                if row then
                    row.name = row.name .. ", " .. name
                else
                    row = {id = r.id, name = name, icon = iconOf(menu, o, 0)}
                    byId[r.id] = row
                    table.insert(rows, row)
                end
            end
            table.insert(out, {key = sec.key, rows = rows})
        end
        return out
    end
    return {head = head, now = rowsOf(sectionsOf(menu, head, first, rest, inspect, true)),
            game = rowsOf(sectionsOf(menu, head, first, rest, inspect, false))}
end

local function buildLayout(menu)
    ensure(menu)
    local L = {rows = {}, byIndex = {}, h = 0}
    local worldMenu = not itemMenuOf(menu) and worldOf(menu) ~= nil
    local ih = menu.itemHgt
    local tileH = T.fontH(T.fontTile)
    local function add(r)
        r.y = L.h
        L.h = L.h + r.h
        table.insert(L.rows, r)
        if r.i then L.byIndex[r.i] = r end
        return r
    end
    local head = headOf(menu)
    -- (its height comes with the menu's width, once the options are measured: finish)
    if head then add({kind = "head", h = 0, head = head}) end
    -- the world's menu: the place's header, or the object's in its sub menu
    local wh = (not head) and worldHeadOf(menu) or nil
    if wh then add({kind = "whead", h = 0, wh = wh}) end
    local kt = knownTables()
    local foldK = menu.knoxOtherK or 0   -- how far "Other" is open (0 folded, 1 open)
    local function addOption(i, danger, fold)
        local o = menu.options[i]
        o.knoxInteract = isInteract(menu, head, o) or nil
        o.knoxName = o.knoxInteract and getText("IGUI_Knox_MenuInteract") or nil
        -- "Take Baseball bat off Back": the menu is about the bat already - "Take off"
        if o.onSelect and o.onSelect == kt.unhook then o.knoxName = kt.unequipText end
        o.knoxIcon = iconOf(menu, o, 0)
        local r = {kind = "opt", i = i, h = ih, danger = danger}
        r.chips = chipsOf(menu, o)
        r.reason = reasonOf(o)
        if r.reason and worldMenu and isTable(o) then r.reason = nil end
        if not r.reason and o.onSelect and o.onSelect == kt.craft then
            local needs = needsOf(o)
            if needs and #needs > 0 then r.needs = needs end
        end
        if r.reason or r.needs then r.h = ih + tileH - 4 end
        if fold then
            -- folded under "Other": as tall as it is open
            r.fold, r.fullH = true, r.h
            r.h = math.floor(r.h * foldK + 0.5)
        end
        add(r)
    end
    -- the "back" options of the single menu mode stay on top as they are
    local first = 1
    while menu.options[first] and menu.options[first].isDefaultOption do
        addOption(first)
        first = first + 1
    end
    -- what stays out of Knox's menus; "Inspect" (the 3D look) always first; "Take the
    -- generator", when it can be done, before everything (the author, 2026-10-22)
    local place = wh and wh.kind == "place"
    local _, rest, inspect, take, devices = splitOptions(menu, worldMenu and not head)
    if not place then
        if devices then
            for _, i in ipairs(devices) do addOption(i) end
        end
        if take then addOption(take) end
    end
    local labelH = T.fontH(T.fontTile) + math.floor(ih * 0.55)
    if wh and wh.kind ~= "title" then
        -- the world's menu: the place's objects on top (the sink, the curtains),
        -- then the groups; an object's sub menu: its own groups
        local order = place and WORLD_GROUPS or OBJECT_GROUPS
        local groups, objs, present = {}, {}, 0
        local categories, available, other, names = {}, {}, {}, {}
        if place then L.worldActive = {} end
        local list = place and devices or {}
        if place and take then table.insert(list, take) end
        if inspect then table.insert(list, inspect) end
        for _, i in ipairs(rest) do table.insert(list, i) end
        for _, i in ipairs(list) do
            local o = menu.options[i]
            local g = worldGroupOf(menu, o, 0, place)
            if place and deviceOption(o) then g = "use" end
            categories[i] = g
            if g == "object" then table.insert(names, o.name) end
            if place and g ~= "other" and g ~= "danger" and not kt.groundActions[o.name] then
                L.worldActive[i] = worldAvailable(menu, o, 0)
            end
            table.insert(place and L.worldActive[i] and available or other, i)
        end
        -- The author, 2026-12-26: one interaction leads without a heading.
        -- Several stay grouped, ahead of unavailable choices and ground actions.
        local count = #available
        if count == 1 then
            addOption(available[1])
            available = other
        else
            if count > 1 then order = INTERACTION_GROUPS end
            for _, i in ipairs(other) do table.insert(available, i) end
        end
        for _, i in ipairs(available) do
            local g = categories[i]
            if g == "object" then
                table.insert(objs, i)
            else
                if not groups[g] then
                    groups[g] = {}
                    if g ~= "danger" then present = present + 1 end
                end
                table.insert(groups[g], i)
            end
        end
        if place then
            -- under the place's name: what is in it
            if (wh.ground or 0) > 0 then table.insert(names, getText("IGUI_Knox_PlaceGround", wh.ground)) end
            wh.sub = table.concat(names, "  " .. string.char(183) .. "  ")
        end
        L.grouped = true
        for _, i in ipairs(objs) do addOption(i) end
        local labelled = present >= 2 or ((#objs > 0 or count == 1) and present >= 1)
        for _, g in ipairs(order) do
            local glist = groups[g]
            if glist then
                local fold = g == "other" and labelled
                if g == "danger" then
                    if #L.rows > 1 then add({kind = "sep", h = math.floor(ih * 0.35)}) end
                elseif labelled then
                    add({kind = "label", h = labelH, text = getText(WORLD_TITLE[g]), toggle = fold})
                end
                for _, i in ipairs(glist) do addOption(i, g == "danger", fold) end
            end
        end
        return finish(menu, L)
    end
    if not head then
        -- any other menu: as it came, "Inspect" first
        if inspect then addOption(inspect) end
        local rip = orderSheetRecipes(menu, rest, kt.craft)
        for _, i in ipairs(rest) do addOption(i, i == rip) end
        L.grouped = false
        return finish(menu, L)
    end
    -- an item's menu: on top what is used most, then the groups - in the author's order
    -- (the menu order editor, media/knox/menu_order.txt)
    local sections = sectionsOf(menu, head, first, rest, inspect, true)
    local top = sections[1].rows
    local present = 0
    for n = 2, #sections do
        if #sections[n].rows > 0 and sections[n].key ~= "danger" then present = present + 1 end
    end
    L.grouped = true
    for _, r in ipairs(top) do addOption(r.i) end
    -- a group's title is a divider, not an option: small dim caps and a line,
    -- room above it, little below - it holds on to its options (the author, 2026-10-18)
    local labelled = present >= 2 or (#top > 0 and present >= 1)
    for n = 2, #sections do
        local g, list = sections[n].key, sections[n].rows
        if #list > 0 then
            local fold = g == "other" and labelled
            if g == "danger" then
                if #L.rows > 0 then add({kind = "sep", h = math.floor(ih * 0.35)}) end
            elseif labelled then
                -- "Other" folded until the mouse comes on its title (the author, 2026-10-18)
                add({kind = "label", h = labelH, text = getText(GROUP_TITLE[g]), toggle = fold})
            end
            for _, r in ipairs(list) do addOption(r.i, g == "danger", fold) end
        end
    end
    return finish(menu, L)
end

-- (the menu asks for its layout every frame - the header alone is some sixty
-- calls into the game: it is made anew only when something it reads changed:
-- the options, their sub menus, the sizes, the gamepad)
local function signOf(menu, L)
    local previous = menu.knoxL and menu.knoxL.sig
    local s = {n = #menu.options, k = menu.knoxOtherK or 0, cell = T.cell, font = menu.knoxFont, tile = T.fontTile,
               target = menu.knoxTarget, headW = menu.knoxHeadW, pad = JoypadState.players[(menu.player or 0) + 1] ~= nil,
               up = menu.parent and menu.parent.knoxLayoutN}
    for i, o in ipairs(menu.options) do
        local sub = o.subOption and menu:getSubMenu(o.subOption)
        -- Every addOption measures the menu. Refill the existing records
        -- instead of allocating one more copy of the entire prefix.
        local e = previous and previous[i] or {}
        e.o, e.name, e.fn, e.sub, e.subN = o, o.name, o.onSelect, sub, sub and #sub.options or 0
        e.na, e.dis, e.tip, e.desc = o.notAvailable, o.isDisabled, o.toolTip, o.toolTip and o.toolTip.description
        e.icon, e.forTex, e.color, e.check = o.iconTexture, o.itemForTexture, o.color, o.checkMark
        e.key, e.def, e.p1 = o.knoxIconKey, o.isDefaultOption, o.param1
        s[i] = e
    end
    L.sig = s
end

--- (what an option was laid out with: its icon set after addOption widens the menu)
local function sameOption(e, o)
    return e.o == o and e.name == o.name and e.fn == o.onSelect and e.na == o.notAvailable and e.dis == o.isDisabled
        and e.tip == o.toolTip and e.desc == (o.toolTip and o.toolTip.description) and e.icon == o.iconTexture
        and e.forTex == o.itemForTexture and e.color == o.color and e.check == o.checkMark and e.key == o.knoxIconKey
        and e.def == o.isDefaultOption and e.p1 == o.param1
end

local function sameLayout(menu, L)
    local s = L and L.sig
    if not s or s.n ~= #menu.options or s.cell ~= T.cell or s.font ~= menu.knoxFont
        or s.tile ~= T.fontTile or s.target ~= menu.knoxTarget or s.headW ~= menu.knoxHeadW
        or s.pad ~= (JoypadState.players[(menu.player or 0) + 1] ~= nil) or s.up ~= (menu.parent and menu.parent.knoxLayoutN) then
        return false
    end
    for i, o in ipairs(menu.options) do
        local e = s[i]
        if not sameOption(e, o) then return false end
        local sub = o.subOption and menu:getSubMenu(o.subOption)
        if e.sub ~= sub or e.subN ~= (sub and #sub.options or 0) then return false end
        if sub and not o.onSelect and not s.pad then
            local r = L.byIndex[i]
            if r and chipsOf(menu, o, r, sub) ~= r.chips then return false end
        end
        if sub and L.worldActive and L.worldActive[i] ~= nil
                and L.worldActive[i] ~= worldAvailable(menu, o, 0) then return false end
    end
    -- Only the vertical offsets change while "Other" animates. Keep the
    -- measured header and row widths, including while closing (2026-12-30).
    local k = menu.knoxOtherK or 0
    if s.k ~= k then
        local y = 0
        for _, r in ipairs(L.rows) do
            r.y = y
            if r.fold then r.h = math.floor(r.fullH * k + 0.5) end
            y = y + r.h
        end
        L.h, s.k = y, k
        menu.knoxLayoutN = menu.knoxLayoutN + 1
    end
    return true
end

local function layout(menu)
    local L = buildLayout(menu)
    signOf(menu, L)
    -- (a sub menu's header comes from its option here: it looks again after this one)
    menu.knoxLayoutN = (menu.knoxLayoutN or 0) + 1
    return L
end

local function layoutOf(menu)
    if not menu.knoxL then menu.knoxL = layout(menu) end
    return menu.knoxL
end

local function scrollDY(menu)
    return (menu:getScrollHeight() > menu:getScrollAreaHeight()) and menu.scrollIndicatorHgt or 0
end

-- Sizes ------------------------------------------------------------------------

local vanillaSetFont = ISContextMenu.setFont

function ISContextMenu:setFont(font)
    vanillaSetFont(self, font)
    K.apply(self)
end

local vanillaClear = ISContextMenu.clear

local function fresh(t, now)
    return now >= t.ms and now - t.ms < 1000
end

--- A menu made anew: it fades in, and the first one after K.setTarget is about those items.
function ISContextMenu:clear()
    if self.knoxTarget and self.options and #self.options > 0 then self.knoxTarget.reused = true end
    vanillaClear(self)
    if K.hover and K.hover.menu == self then K.hover = nil end
    self.knoxOpenMs = getTimestampMs()
    self.knoxTarget = nil
    self.knoxOrderMenu = nil
    self.knoxFrom, self.knoxPlaced, self.knoxFromW = nil, nil, nil
    self.knoxOtherWant, self.knoxOtherLin, self.knoxOtherK, self.knoxHB = nil, nil, nil, nil
    self.knoxOnFold, self.knoxFoldRect, self.knoxHeadW = nil, nil, nil
    self.knoxL = nil
    self.knoxWorld, self.knoxTitleSt, self.knoxSubSt, self.knoxTitled = nil, nil, nil, nil
    -- Only this player's root owns the header. The game also clears
    -- pooled submenus, sometimes before setting their player number.
    local now, wt, tt, t = self.knoxOpenMs, K.world, K.titled, K.target
    if tt and not fresh(tt, now) then K.titled, tt = nil, nil end
    if wt and wt.pending and fresh(wt, now) and self == getPlayerContextMenu(wt.playerNum) then
        wt.pending = false
        self.knoxWorld = wt
        if tt and tt.playerNum == wt.playerNum then K.titled = nil end
    elseif tt and tt.pending and self == getPlayerContextMenu(tt.playerNum) then
        tt.pending = false
        self.knoxTitled, K.titled = tt, nil
    end
    if not t or self ~= getPlayerContextMenu(t.playerNum) then return end
    if self.knoxWorld or self.knoxTitled or not fresh(t, now) then
        K.target = nil
        return
    end
    -- (the same menu made anew at once is still about them: a quick slot's menu
    -- is got twice by the game - ISHotbar.doMenu, then createMenu - and came out
    -- without its header and groups, 2026-10-18)
    if t.pending or t.claimedBy == self then
        t.pending = false
        t.claimedBy = self
        self.knoxTarget = t
        -- the item's tooltip is up: it folds into its header, and this menu
        -- opens from there (see KnoxTooltip.startFold)
        if KnoxTooltip and KnoxTooltip.startFold and t.list and t.list[1] then
            self.knoxFrom = KnoxTooltip.startFold(t.list[1])
            self.knoxFromW = self.knoxFrom and self.knoxFrom.w or nil
        end
    end
end

--- A menu turning from a tooltip: its plate's height now (from the tooltip's to
--- its own), the plate's alpha (it comes up over the tooltip) and the options'
--- (after it); nil when done (or opened the plain way).
local function morphOf(menu)
    local from = menu.knoxFrom
    if not from then return nil end
    local t = (getTimestampMs() - from.ms) / KnoxTooltip.MORPH_MS
    if t >= 1 then
        menu.knoxFrom = nil
        return nil
    end
    local ease = KnoxTooltip.ease
    local h = math.floor(from.h + (menu.height - from.h) * ease(t) + 0.5)
    return h, ease(t / 0.6), ease((t - 0.3) / 0.7)
end

local function sizeHeight(self, itemsHgt)
    local screenHgt = self.knoxPreviewLimit or getCore():getScreenHeight()
    if itemsHgt + self.padTopBottom * 2 > screenHgt then
        self.scrollAreaHeight = screenHgt - self.padTopBottom * 2 - self.scrollIndicatorHgt * 2
        self:setHeight(self.scrollAreaHeight + self.padTopBottom * 2 + self.scrollIndicatorHgt * 2)
    else
        self.scrollAreaHeight = itemsHgt
        self:setHeight(itemsHgt + self.padTopBottom * 2)
    end
    self:setScrollHeight(itemsHgt)
end

function ISContextMenu:calcHeight()
    if not sameLayout(self, self.knoxL) then self.knoxL = layout(self) end
    sizeHeight(self, self.knoxL.h)
end

function ISContextMenu:calcWidth()
    ensure(self)
    return layoutOf(self).w
end

-- Rows and the mouse -------------------------------------------------------------
-- (the game finds the option under the mouse, a sub menu's place and the
-- scroll by "index x row height": with rows of their own heights they ask the layout)

function ISContextMenu:getIndexAt(x, y)
    if x < 0 or x >= self:getWidth() then return -1 end
    local cy = y - self.padTopBottom - scrollDY(self)
    for _, r in ipairs(layoutOf(self).rows) do
        if r.kind == "opt" and cy >= r.y and cy < r.y + r.h then return r.i end
    end
    return -1
end

local vanillaItemY = ISContextMenu.getItemY

function ISContextMenu:getItemY(index)
    local L = layoutOf(self)
    local r = L.byIndex[index]
    if not r then
        if index == #self.options + 1 then return self.y + self.padTopBottom + scrollDY(self) + L.h + self:getYScroll() end
        return vanillaItemY(self, index)
    end
    return self.y + self.padTopBottom + scrollDY(self) + r.y + self:getYScroll()
end

function ISContextMenu:ensureVisible()
    if not self.mouseOver then return end
    if self:getScrollHeight() <= self:getScrollAreaHeight() then return end
    local r = layoutOf(self).byIndex[self.mouseOver]
    if not r then return end
    local area, top = self:getScrollAreaHeight(), -self:getYScroll()
    if r.y < top then
        self:setYScroll(-r.y)
    elseif r.y + r.h > top + area then
        self:setYScroll(-(r.y + r.h - area))
    end
end

-- There is no separate focus stop for the "Other" label. Keep the compact
-- initial menu, then open the group when a pad enters it from either side.
local function revealPad(menu, row)
    if not row or not row.fold or (menu.knoxOtherK == 1 and menu.knoxOtherWant) then return end
    menu.knoxOtherWant, menu.knoxOtherLin, menu.knoxOtherK = true, 1, 1
    menu:calcHeight()
    menu:ensureVisible()
    return true
end

--- The gamepad steps through the options as they stand, not as they were added.
local function stepPad(menu, dir)
    if menu.subMenu then
        menu.subMenu:hideAndChildren()
        menu.subMenu = nil
    end
    local order = {}
    for _, r in ipairs(layoutOf(menu).rows) do
        if r.kind == "opt" then table.insert(order, r.i) end
    end
    if #order == 0 then return end
    local at = 0
    for n, i in ipairs(order) do
        if i == menu.mouseOver then at = n end
    end
    at = at + dir
    if at < 1 then at = #order elseif at > #order then at = 1 end
    menu.mouseOver = order[at]
    menu:checkHighlightedOption(nil)
    menu:hideToolTip()
    menu.mouseOut = false
    if not revealPad(menu, layoutOf(menu).byIndex[menu.mouseOver]) then menu:ensureVisible() end
end

function ISContextMenu:onJoypadDirUp() stepPad(self, -1) end
function ISContextMenu:onJoypadDirDown() stepPad(self, 1) end

local function choose(menu, o)
    ISContextMenu.globalPlayerContext = menu.player
    menu:closeAll()
    o.onSelect(o.target, o.param1, o.param2, o.param3, o.param4, o.param5, o.param6, o.param7, o.param8, o.param9, o.param10)
end

local vanillaMouseUp = ISContextMenu.onMouseUp
local ourMouseUp

-- Only a live Knox item menu's own Drop. The game's hotbar obtains the
-- root twice, the first time empty. A recycled menu must not inherit it.
local function carDrop(menu, option)
    local t, X = menu.knoxTarget, KnoxNestedTransfer
    if not t or t ~= K.target or t.claimedBy ~= menu or t.reused or t.playerNum ~= 0 or menu.player ~= 0
            or menu.knoxPreview or menu.parent or menu ~= getPlayerContextMenu(0)
            or menu.onMouseUp ~= ourMouseUp or not option or option.notAvailable or option.isDisabled
            or option.onSelect ~= ISInventoryPaneContextMenu.onDropItems or option.param1 ~= 0 or option.subOption
            or type(option.target) ~= "table" or option.name ~= getText("ContextMenu_Drop")
            or not menu:getIsVisible() or not X or not X.canDropFromUI or not T.on("menus") then return end
    local player = getSpecificPlayer(0)
    if not X.canDropFromUI(player, vanillaMouseUp) then return end
    local items = ISInventoryPane.getActualItems(option.target)
    if #items == 0 or #items ~= #t.list then return end
    for i, item in ipairs(items) do if item ~= t.list[i] then return end end
    ISContextMenu.globalPlayerContext = 0
    menu:closeAll()
    for _, item in ipairs(items) do
        if not item:isFavorite() and not X.dropFromCar(player, item) then
            ISInventoryPaneContextMenu.dropItem(item, 0)
        end
    end
    return true
end

--- A row of chips: a chip does its option, the rest of the row the first of them.
--- "Other"'s title: a click folds it or opens it.
function ISContextMenu:onMouseUp(x, y)
    local dy = scrollDY(self)
    if dy > 0 then
        local top = self.padTopBottom + dy - self:getYScroll()
        if y < top or y >= top + self:getScrollAreaHeight() then return vanillaMouseUp(self, x, y) end
    end
    local fr = self.knoxFoldRect
    if fr and y >= fr[1] and y < fr[2] and x >= 0 and x < self.width then
        self.knoxOtherWant = not ((self.knoxOtherK or 0) > 0.5)
        getSoundManager():playUISound("UIActivateButton")
        return
    end
    local r = self.mouseOver and self.mouseOver ~= -1 and layoutOf(self).byIndex[self.mouseOver]
    if r and r.h < 1 then return end
    if r and r.chips then
        -- A pooled or disabled choice can change between drawing the
        -- shortcut and releasing the mouse. Only use the one still shown.
        if x < 0 or x >= self.width or not self:getIsVisible() or not sameLayout(self, self.knoxL) then return end
        local cy = y - self.padTopBottom - dy
        if cy >= r.y and cy < r.y + r.h then
            local pick = r.chips[#r.chips].option
            for _, c in ipairs(r.chips) do
                if c.rect and x >= c.rect[1] and x < c.rect[1] + c.rect[3] then pick = c.option end
            end
            choose(self, pick)
        end
        return
    end
    if r and carDrop(self, self.options[self.mouseOver]) then return end
    vanillaMouseUp(self, x, y)
end
ourMouseUp = ISContextMenu.onMouseUp

local vanillaPrerender = ISContextMenu.prerender

local function ease(t)
    t = math.max(0, math.min(1, t))
    return 1 - (1 - t) * (1 - t) * (1 - t)
end

local FOLD_MS = 170   -- "Other" opening

function ISContextMenu:prerender()
    vanillaPrerender(self)
    if self:isEmpty() then return end
    -- "Other" opens (or closes) over a moment: its rows grow, those under it move down
    local now = getTimestampMs()
    local want = self.knoxOtherWant and 1 or 0
    local lin = self.knoxOtherLin or 0
    if lin ~= want then
        local step = (T.animOn and not T.animOn("anim.rmb")) and 1 or math.min(100, now - (self.knoxOtherMs or now)) / FOLD_MS
        lin = want > lin and math.min(want, lin + step) or math.max(want, lin - step)
        self.knoxOtherLin = lin
    end
    self.knoxOtherMs = now
    self.knoxOtherK = ease(lin)
    -- (an option's reason or sub menu comes after addOption measured it: lay out anew)
    local L = self.knoxL
    if not sameLayout(self, L) then
        L = layout(self)
        self.knoxL = L
    end
    if L.h ~= self:getScrollHeight() then sizeHeight(self, L.h) end
    -- A submenu can receive initial pad focus directly on an option.
    if self.joyfocus and self.mouseOver then revealPad(self, L.byIndex[self.mouseOver]) end
    -- opening from a tooltip: its header right over the tooltip's (on the screen)
    local from = self.knoxFrom
    if from and not self.knoxPlaced and L.rows[1] and L.rows[1].kind == "head" then
        self.knoxPlaced = true
        local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
        self:setX(math.max(0, math.min(from.x, sw - self.width - 1)))
        -- (padding + r.top = GAP: the plates' top edges and the headers on each other)
        local head = L.rows[1]
        self:setY(math.max(0, math.min(from.y + (KnoxTooltip.GAP or 8) - self.padTopBottom - head.top, sh - self.height - 1)))
    end
    if from then from.toH = self.height end   -- (the tooltip under it is cut to the plate's height)
end

-- Drawing ------------------------------------------------------------------------

local function blinkAlpha(menu)
    if not menu.blinkAlpha then
        menu.blinkAlpha = 1
        menu.blinkAlphaIncrease = false
    end
    local step = 0.1 * (UIManager.getMillisSinceLastRender() / 33.3)
    if not menu.blinkAlphaIncrease then
        menu.blinkAlpha = menu.blinkAlpha - step
        if menu.blinkAlpha < 0 then menu.blinkAlpha, menu.blinkAlphaIncrease = 0, true end
    else
        menu.blinkAlpha = menu.blinkAlpha + step
        if menu.blinkAlpha > 1 then menu.blinkAlpha, menu.blinkAlphaIncrease = 1, false end
    end
    return menu.blinkAlpha
end

local function drawIcon(ui, o, x, y, s, a, tint)
    if o.knoxIcon then
        -- Knox's own: in the row's colour
        ui:drawTextureScaledAspect(o.knoxIcon, x, y, s, s, a, tint.r, tint.g, tint.b)
    elseif o.color ~= nil then
        ui:drawTextureScaledAspect(o.iconTexture, x, y, s, s, a, o.color.r, o.color.g, o.color.b)
    elseif o.iconTexture ~= nil then
        ui:drawTextureScaledAspect(o.iconTexture, x, y, s, s, a, 1, 1, 1)
    elseif o.itemForTexture ~= nil then
        ISInventoryItem.renderItemIcon(ui, o.itemForTexture, x, y, a, s, s)
    end
end

--- The item tooltip's header, as far from the plate's edges as there.
local function drawHead(menu, r, y, w, a)
    KnoxTooltip.drawHeader(menu, r.hd, r.gap, y + r.top, w - r.gap * 2, a)
end

--- The world menu's header (see finish): the place or the object.
local function drawWorldHead(menu, r, y, w, a)
    local C = T.color
    local x0, y0, pw = r.gap, y + r.top, w - r.gap * 2
    T.glowRect(menu, x0, y0, pw, r.ph, C.header, a, 3)   -- (glowing, as the item menu's header - the author 2026-11-14)
    T.tileFrame(menu, x0, y0, pw, r.ph, C.tileFrame, a, 3)
    local cx, cy, cell = x0 + r.m, y0 + r.m, r.cell
    T.rect(menu, cx, cy, cell, cell, C.cell, a)
    if r.wh.icon then
        local is = math.floor(cell * 0.68 + 0.5)
        local c = C.accent
        menu:drawTextureScaledAspect(r.wh.icon, cx + math.floor((cell - is) / 2), cy + math.floor((cell - is) / 2), is, is, a, c.r, c.g, c.b)
    elseif r.wh.tex then
        local is = math.floor(cell * 0.8 + 0.5)
        menu:drawTextureScaledAspect(r.wh.tex, cx + math.floor((cell - is) / 2), cy + math.floor((cell - is) / 2), is, is, a, 1, 1, 1)
    end
    local tx = cx + cell + r.m
    local tw = x0 + pw - r.m - tx
    local hH = T.fontH(T.fontHeader)
    menu.knoxTitleSt = menu.knoxTitleSt or {}
    local ty = r.hasSub and cy or (cy + math.floor((cell - hH) / 2))
    T.marquee(menu, menu.knoxTitleSt, r.wh.title or "", tx, ty, tw, r.wh.color or C.bright, T.fontHeader, a)
    if r.hasSub then
        menu.knoxSubSt = menu.knoxSubSt or {}
        T.marquee(menu, menu.knoxSubSt, r.wh.sub, tx, cy + hH + 2, tw, C.dim, T.fontTile, a)
    end
end

--- The chips at the right of an option row; returns where they begin.
local function drawRight(menu, r, y, w, hover, mx, a)
    local ih = menu.itemHgt
    local kh = T.fontH(T.fontTile) + 4
    local ky = y + math.floor((ih - kh) / 2)
    local x = w - menu.knoxPadX
    if menu.options[r.i].subOption and not r.chips then x = x - menu.knoxArrow - menu.knoxGap end
    if r.chips then
        -- one strip of chips side by side, no gaps between them: the mouse going
        -- from one to the next never leaves the strip (with gaps, "all" lit up
        -- on the way - the author, 2026-10-18). Off the strip the row is "all".
        local right = x
        for n = #r.chips, 1, -1 do
            local c = r.chips[n]
            local cw = chipW()
            x = x - cw
            c.rect = {x, ky, cw, kh}
        end
        -- each a sand square filled as far as it goes: a quarter (its lower left
        -- corner), a half (its lower half), all of it; dim at rest, bright with a
        -- sand frame for the one to be done (the author, 2026-10-18)
        local onStrip = hover and mx >= x and mx < right
        local s = chipSide()
        local sand = T.color.accent
        for n, c in ipairs(r.chips) do
            local rc = c.rect
            local lit = hover and ((onStrip and mx >= rc[1] and mx < rc[1] + rc[3]) or (not onStrip and n == #r.chips))
            local qx = rc[1] + math.floor((rc[3] - s) / 2)
            local qy = rc[2] + math.floor((rc[4] - s) / 2)
            T.rect(menu, qx, qy, s, s, T.color.cell, a)
            local fa = (lit and 0.95 or (hover and 0.5 or 0.35)) * a
            local half = math.floor(s / 2)
            if c.frac >= 1 then
                T.rect(menu, qx, qy, s, s, sand, fa)
            elseif c.frac >= 0.5 then
                T.rect(menu, qx, qy + s - half, s, half, sand, fa)
            else
                T.rect(menu, qx, qy + s - half, half, half, sand, fa)
            end
            T.tileFrame(menu, qx, qy, s, s, lit and sand or T.color.tileFrame, a, 3)
        end
    end
    return x
end

-- When a third menu opens to the left, its parent may already be at
-- the edge. keepOnScreen would put the child over that parent (Foxel,
-- audit 2026-12-13). Prefer the same side as before whenever it fits.
function K.subMenuX(menu, width, subWidth, screenWidth)
    local left, right = menu.x - subWidth - 1, menu.x + width + 1
    local fitsRight = right + subWidth <= screenWidth
    if left >= 0 and ((menu.parent and menu.x < menu.parent.x) or not fitsRight) then return left end
    if fitsRight then return right end
    -- Neither side fits. Cover as little of the active menu as possible.
    if menu.x > screenWidth - menu.x - width then return 0 end
    return math.max(0, screenWidth - subWidth)
end

local function renderMenu(self, visH, plateA, rowsA)
    local L = layoutOf(self)

    -- a new menu fades in (one coming from a tooltip turns from it instead)
    local a0 = 1
    if not visH and self.knoxOpenMs and (not T.animOn or T.animOn("anim.rmb")) then
        a0 = math.min(1, math.max(0, (getTimestampMs() - self.knoxOpenMs) / 110))
    end
    local aP = plateA or a0   -- the plate, its frame and the header
    if rowsA then a0 = rowsA end

    local ys = self:getYScroll()
    local w, h = self.width, visH or self.height
    local dy = scrollDY(self)
    local top = self.padTopBottom + dy
    local ih = self.itemHgt
    local padX, icon = self.knoxPadX, self.knoxIcon
    local tx = textX(self)
    local textDY = math.floor((ih - self.fontHgt) / 2)
    local iconDY = math.floor((ih - icon) / 2)
    local arrow = self.knoxArrow
    local mx = self:getMouseX()
    local areaBottom = self.scrollIndicatorHgt + self.padTopBottom + self:getScrollAreaHeight()

    -- shadow, plate and frame stay put while the list scrolls
    -- (from a tooltip: the tooltip's own shadow and frame are under it, so only its plate comes up)
    local fromTip = plateA and self.knoxFrom
    if not fromTip then self:drawRect(3, 5 - ys, w, h, 0.45 * aP, 0, 0, 0) end
    T.rect(self, 0, -ys, w, h, T.color.window, 0.97 * aP)
    -- (the world's menus too, the same look: the author, 2026-10-18)
    local itemMenu = itemMenuOf(self)
    local framed = itemMenu or worldOf(self) ~= nil
    local inset = (framed or rootMenu(self).knoxOrderMenu) and 3 or 1
    local edge = framed and T.color.accent or EDGE
    local frameAlpha = fromTip and 1 or aP
    for i = 0, inset - 1 do
        self:drawRectBorderStatic(i, i, w - 2 * i, h - 2 * i, frameAlpha, edge.r, edge.g, edge.b)
    end

    -- the highlight of the option under the mouse glides from row to row
    -- (and fades out off them) instead of jumping (the author, 2026-10-18)
    local now = getTimestampMs()
    local tr = self.mouseOver and self.mouseOver ~= -1 and L.byIndex[self.mouseOver] or nil
    if tr and tr.h < 1 then tr = nil end
    local hb = self.knoxHB or {y = 0, h = ih, a = 0, ms = now}
    self.knoxHB = hb
    local s = (T.animOn and not T.animOn("anim.rmb")) and 1 or (1 - math.exp(-math.min(100, now - hb.ms) / 38))
    hb.ms = now
    if tr then
        if hb.a < 0.05 then hb.y, hb.h = tr.y, tr.h end
        hb.y, hb.h = hb.y + (tr.y - hb.y) * s, hb.h + (tr.h - hb.h) * s
        hb.a = hb.a + (1 - hb.a) * s
    else
        hb.a = hb.a * (1 - s)
    end
    -- Keep the row highlight inside the frame (2026-10-18).
    if hb.a > 0.02 then
        local by, bh = top + math.floor(hb.y + 0.5), math.floor(hb.h + 0.5)
        T.rect(self, inset, by, w - inset * 2, bh, HOVER, hb.a * a0)
        local to = tr and self.options[tr.i]
        if to and not (to.isDisabled or to.notAvailable) then T.rect(self, inset, by, 2, bh, T.color.accent, hb.a * a0) end
    end
    local my = self:getMouseY()
    local mouseIn = not self.joyfocus and self:isMouseOver()
    self.knoxFoldRect = nil

    self.currentOptionRect = {x = self.x, y = self.y + top + ys, width = 100, height = ih}
    local openSub
    local offTop, offBottom = false, false
    local showTooltip = false
    local highlightedOption = nil

    for _, r in ipairs(L.rows) do
        local y = top + r.y
        local k = r.i and self.options[r.i]
        if k and k.disable then return end
        if y + ys < 0 then
            offTop = true
        elseif y + ys + math.min(r.h, ih) > areaBottom then
            offBottom = true
        elseif r.kind == "head" then
            drawHead(self, r, y, w, aP)
        elseif r.kind == "whead" then
            drawWorldHead(self, r, y, w, aP)
        elseif r.kind == "label" then
            local f = T.fontTile
            local capH = T.fontH(f)
            local text = T.upper(r.text)
            local ty = y + r.h - capH - math.floor(ih * 0.1)
            T.text(self, text, padX, ty, T.color.dim, f, 0.8 * a0)
            -- the line on from the title to the plate's edge
            local lx = padX + T.measure(f, text) + self.knoxGap
            local rx = w - padX
            if r.toggle then
                -- "Other": a chevron at the end of its line, down while folded;
                -- the mouse on the title opens it
                local open = (self.knoxOtherK or 0) > 0.5
                local hot = mouseIn and my >= y and my < y + r.h
                -- the mouse coming onto the title opens it (staying there doesn't
                -- undo a click that folded it); gone up above it, it folds again;
                -- a click on it does either (onMouseUp, by knoxFoldRect)
                if hot and not self.knoxOnFold then self.knoxOtherWant = true end
                self.knoxOnFold = hot
                if mouseIn and my < y then self.knoxOtherWant = false end
                self.knoxFoldRect = {y, y + r.h}
                rx = rx - arrow * 2 - self.knoxGap
                chevron(self, w - padX - arrow, ty + math.floor(capH / 2) - (open and math.floor(arrow / 2) or 0),
                    arrow, open and 2 or -2, hot and T.color.accent or T.color.dim, a0)
            end
            if lx < rx then
                T.rect(self, lx, ty + math.floor(capH / 2), rx - lx, 1, T.color.border, a0)
            end
        elseif r.kind == "opt" and r.h < 1 then
            -- (folded under "Other")
        elseif r.kind == "sep" then
            T.rect(self, padX, y + math.floor(r.h / 2), w - padX * 2, 1, T.color.border, a0)
        else
            local hover = self.mouseOver == r.i
            local off = k.isDisabled or k.notAvailable
            -- a row of "Other" still opening: cut to its height so far, coming up
            local partial = r.fold and r.h < r.fullH
            local a0 = a0
            if partial then
                a0 = a0 * r.h / r.fullH
                if not visH then self:setStencilRect(0, y, w, r.h) end
            end
            local col, a
            if off then
                col, a = T.color.dim, 0.75
            elseif k.badColor or r.danger then
                col, a = RED, 1
            elseif k.goodColor then
                col, a = T.color.good, 1
            else
                col, a = hover and T.color.bright or T.color.text, 1
            end

            if not hover and self.blinkOption == k.name then
                T.rect(self, inset, y, w - inset * 2, r.h, T.color.accent, 0.35 * blinkAlpha(self) * a0)
            end

            -- (a row with a reason: the name a little up, the reason under it; a plain
            -- row: the name in its middle by the letters' pixels, as the layout kit
            -- puts it - by the font's line height capitals sat high, plain to see in a
            -- one-row menu: «Бутылка (пустое)», the author 2026-10-21)
            local nameY
            if r.reason or r.needs then
                nameY = y + textDY - (r.reason and 2 or 0)
            else
                local _, iy = T.inkOrigin(nameOf(k), tx, y, 0, ih, self.knoxFont)
                nameY = iy
            end
            -- (Knox's icon: dim at rest, sand under the mouse, red for the dangerous, faint when off)
            local tint = (off and T.color.dim) or ((k.badColor or r.danger) and RED) or (hover and T.color.accent) or T.color.dim
            drawIcon(self, k, padX, y + iconDY, icon, (off and 0.5 or 1) * a0, tint)
            -- (a colour box's frame; not round Knox's own icons - a recipe's tinted item had one)
            if k.color ~= nil and not k.knoxIcon then T.border(self, padX, y + iconDY, icon, icon, T.color.tileEdge, a0) end
            if k.checkMark then
                self:drawTextureScaledAspect(self.tickTexture, padX, y + iconDY, icon, icon, a0,
                    T.color.accent.r, T.color.accent.g, T.color.accent.b)
            end
            local right = drawRight(self, r, y, w, hover, mx, a0)
            T.drawText(self, nameOf(k), tx, nameY, col.r, col.g, col.b, a * a0, self.knoxFont)
            if r.reason then
                T.text(self, T.fit(r.reason, T.fontTile, right - tx), tx, nameY + self.fontHgt, T.color.dim, T.fontTile, 0.9 * a0)
            elseif r.needs then
                -- what else it takes: one toolbox icon of Knox's (not the things'
                -- coloured pictures - the author, 2026-10-18), then their names
                -- (the icon and the names centred on one band by the letters' own
                -- pixels, a gap between: it stood tight and off the text's middle)
                local ny = nameY + self.fontHgt
                local fh = T.fontH(T.fontTile)
                local s = math.floor(fh * 0.85)
                local gap = math.max(6, math.floor(self.knoxGap * 0.6))
                local tex = texOf("needs")
                if tex then
                    local d = T.color.dim
                    self:drawTextureScaledAspect(tex, tx, ny + math.floor((fh - s) / 2), s, s, 0.9 * a0, d.r, d.g, d.b)
                end
                local names = {}
                for _, it in ipairs(r.needs) do table.insert(names, it:getName() or "") end
                T.inkLeft(self, T.fit(table.concat(names, ", "), T.fontTile, right - tx - s - gap), tx + s + gap, ny, fh,
                    T.color.dim, T.fontTile, 0.9 * a0)
            end
            if k.isDefaultOption then
                -- "back" in the single-menu mode
                chevron(self, math.max(2, math.floor(padX / 2) - math.floor(arrow / 2)), y + math.floor(ih / 2), arrow, -1, T.color.dim, a0)
            end
            if k.subOption ~= nil and not r.chips then
                chevron(self, w - padX - arrow, y + math.floor(ih / 2) - 1, arrow, 1,
                    (hover and not k.isDisabled) and T.color.accent or T.color.dim, a * a0)
            end

            if hover then
                local isMouseOut = self:isMouseOut()
                if JoypadState.players[self.player + 1] and not self.joyfocus then isMouseOut = true end
                if not isMouseOut then
                    highlightedOption = k
                    local hit = K.hover
                    if not hit then hit = {} K.hover = hit end
                    hit.option, hit.menu, hit.ms = k, self, getTimestampMs()
                end
                -- (an item's menu shows no option tooltips: what they said - why it
                -- can't, what a recipe takes - is under the option's name; "Replace:
                -- Hammer" and the like only repeated the option, the author 2026-10-18)
                -- The world's menus show it when nothing of it is under the name:
                -- "Disassemble" lists the skill and the tools only there (ᴅᴇsᵇˡᵃᵈᵉᵉ,
                -- 2026-10-24: it was in 0.9.8.7, gone in the beta)
                if k.toolTip and not isMouseOut
                        and (not framed or (not itemMenu and not r.reason and not r.needs)) then
                    self:showTooltip(k)
                    showTooltip = true
                end
                -- (chips stand for their sub menu: it doesn't open)
                if k.subOption ~= nil and not r.chips and not self:isOptionSingleMenu() and self.forceVisible then
                    self.subMenu = self:getSubMenu(k.subOption)
                    self.subMenu:setVisible(true)
                    -- next to the option, its first row level with it
                    local sdy = (self.subMenu:getScrollHeight() > self.subMenu:getScrollAreaHeight()) and self.scrollIndicatorHgt or 0
                    self.subMenu:setY(y - self.subMenu.padTopBottom + self.y + ys - sdy)
                    openSub = self.subMenu
                end
                self.currentOptionRect = {x = self.x, y = self.y + y + ys, width = 100, height = r.h}
            end
            if k.isDefaultOption and self.options[r.i + 1] and not self.options[r.i + 1].isDefaultOption then
                T.rect(self, padX, y + r.h - 1, w - padX * 2, 1, T.color.border, a0)
            end
            if partial and not visH then self:clearStencilRect() end
        end
    end

    -- scroll indicators
    if offTop then
        T.rect(self, 1, 1 - ys, w - 2, dy - 1, T.color.header, a0)
        chevron(self, math.floor(w / 2), math.floor(dy / 2) - math.floor(arrow / 2) - ys, arrow, 2, T.color.text, a0)
    end
    if offBottom then
        local by = h - dy - ys
        T.rect(self, 1, by, w - 2, dy - 1, T.color.header, a0)
        chevron(self, math.floor(w / 2), by + math.floor(dy / 2) - math.floor(arrow / 2), arrow, -2, T.color.text, a0)
    end

    if self.toolTip then
        self.toolTip:setContextMenu(self)
        self.toolTip:setVisible(true)
    end

    local ww = self:calcWidth()
    self:setWidth(ww)
    self.currentOptionRect.width = ww

    if openSub then
        openSub:setX(K.subMenuX(self, ww, openSub:calcWidth(), getCore():getScreenWidth()))
    end

    if not self.knoxPreview then
        self:checkHighlightedOption(highlightedOption)
        if not showTooltip and self.player == 0 then self:hideToolTip() end
    end
end

local SUB_MS = 140

--- A sub menu just shown (no frame drawn of it a moment ago): its height so
--- far, its plate's and its options' alpha; nil when out.
local function subOpenOf(menu)
    if T.animOn and not T.animOn("anim.rmb") then return nil end
    local now = getTimestampMs()
    if not menu.knoxSubLast or now - menu.knoxSubLast > 120 then menu.knoxSubMs = now end
    menu.knoxSubLast = now
    local t = (now - menu.knoxSubMs) / SUB_MS
    if t >= 1 then return nil end
    local e = ease(t)
    return math.max(1, math.floor(menu.height * (0.3 + 0.7 * e) + 0.5)), e, ease((t - 0.25) / 0.75)
end

function ISContextMenu:render()
    self.visibleCheck = true
    if self:isEmpty() then return end
    ensure(self)
    -- turning from a tooltip: cut to the plate's height as it goes from the tooltip's to its own;
    -- a sub menu coming out: it unfolds down and fades in
    local visH, plateA, rowsA = morphOf(self)
    if not visH and self.parent then visH, plateA, rowsA = subOpenOf(self) end
    if visH then self:setStencilRect(0, 0, self.width + 8, visH) end
    renderMenu(self, visH, plateA, rowsA)
    if visH then self:clearStencilRect() end
end

-- Settings preview, 2026-11-23: feed the real menu/layout renderer the
-- option list from a_controls_menu.lua and a_rmb.lua. The action functions are
-- used solely as keys for Knox's icons and groups, never dispatched.
local function previewNoInput() return false end
local function renderPreview(menu)
    renderMenu(menu, nil, menu.previewAlpha or 1, menu.previewAlpha or 1)
end

-- A detached menu sizes to its preview rather than to the full game screen.
function K.fitPreview(menu, height)
    if not menu or height < 64 then return false end
    if menu.knoxPreviewLimit ~= height or menu.knoxCell ~= T.cell then
        menu.knoxPreviewLimit, menu.knoxPreviewScale = nil, nil
        K.apply(menu)
        menu.knoxL = nil
        menu:calcHeight()
        if menu:getHeight() > height then
            menu.knoxPreviewScale = math.max(0.55, (height - 16) / menu:getHeight())
            K.apply(menu)
        end
        menu.knoxPreviewLimit, menu.knoxL = height, nil
        menu:calcHeight()
        menu:setWidth(menu:calcWidth())
    end
    return true
end

-- The module card shows the options recorded from the game's item menus.
-- Build them on a detached menu: the full vanilla builder needs a player and opens the world's menu.
local function moduleOptions(menu, item, profile)
    local actions = ISInventoryPaneContextMenu
    local items = menu.knoxTarget.list
    if profile == "food" then
        local eat = menu:addOption(getText("ContextMenu_Eat"))
        local portions = ISContextMenu:new(0, 0, 1, 1, 1)
        portions:addOption(getText("ContextMenu_Eat_All"), items, actions.onEatItems, 1, 0, nil, 100)
        portions:addOption(getText("ContextMenu_Eat_Half"), items, actions.onEatItems, .5, 0, nil, 50)
        portions:addOption(getText("ContextMenu_Eat_Quarter"), items, actions.onEatItems, .25, 0, nil, 25)
        eat.subOption = 1
        menu.getSubMenu = function(_, id) if id == 1 then return portions end end
    elseif profile == "jacket" then
        menu:addOption(getText("IGUI_invpanel_Inspect"), nil, actions.onInspectClothing, item)
        menu:addOption(getText("ContextMenu_Wear"), items, actions.onWearItems, 0)
    else
        if profile == "medicine" then
            menu:addOption(getText("ContextMenu_Take_pills"), items, actions.onPillsItems, 0)
        elseif profile == "weapon" and item:isContainsClip() then
            menu:addOption(getText("ContextMenu_EjectMagazine"), nil, actions.onEjectMagazine, item)
        end
        menu:addOption(getText("ContextMenu_Equip_Primary"), item, actions.OnPrimaryWeapon, 0)
        menu:addOption(getText("ContextMenu_Equip_Secondary"), item, actions.OnSecondWeapon, 0)
    end
    menu:addOption(getText("ContextMenu_Grab"), items, actions.onGrabItems, 0)
    menu:addOption(getText("ContextMenu_Drop"), items, actions.onDropItems, 0)
    menu.knoxModuleOptions = true
end

function K.newPreview(host, item, jacket, profile)
    if not item then return end
    local actions = ISInventoryPaneContextMenu
    local menu = ISContextMenu:new(0, 0, 10, 10, 1)
    menu.parent, menu.knoxPreview = nil, true
    menu.knoxTarget = {list = {item}}
    menu:initialise()
    menu:instantiate()
    K.apply(menu)
    if profile then
        moduleOptions(menu, item, profile)
    else
        if jacket then
            menu:addOption(getText("ContextMenu_Wear"), item, actions.onWearItems, 0)
            menu:addOption(getText("IGUI_invpanel_Inspect"), nil, actions.onInspectClothing, item)
        else
            menu:addOption(getText("ContextMenu_Equip_Primary"), item, actions.OnPrimaryWeapon, 0)
            menu:addOption(getText("ContextMenu_Equip_Secondary"), item, actions.OnSecondWeapon, 0)
            menu:addOption(getText("ContextMenu_RenameBag"), item, actions.onRenameBag, 0)
        end
        menu:addOption(getText("IGUI_CraftUI_Favorite"), item, actions.onFavorite, item, true)
        menu:addOption(getText("ContextMenu_Grab"), item, actions.onGrabItems, 0)
        menu:addOption(getText("ContextMenu_Drop"), item, actions.onDropItems, 0)
    end
    menu:setWidth(menu:calcWidth())
    menu:calcHeight()
    menu.prerender, menu.onMouseDownOutside, menu.onMouseUpOutside = previewNoInput, previewNoInput, previewNoInput
    menu.onMouseMove, menu.onMouseMoveOutside, menu.onJoypadDown = previewNoInput, previewNoInput, previewNoInput
    menu.render = renderPreview
    menu.mouseOver, menu.forceVisible, menu.keepOnScreen = -1, false, false
    host:addChild(menu)
    return menu
end

-- the author's order of item menus (KnoxMenuOrder writes it; read once at load)
K.loadOrder()
