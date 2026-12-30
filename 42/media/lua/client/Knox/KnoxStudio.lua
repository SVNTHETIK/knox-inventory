-- The filming mode (the author's wish, 2026-10-15): the 1.0 video's scenes, one
-- after another, in the game itself. Each scene says what to film and what the
-- voice says, and has buttons that set it up (a messy backpack, a generator in
-- the hands, a pot of water, two bodies...). A row of tools makes the shot clean:
-- midday, clear weather, no zombies around, no damage, the game's own windows
-- for a while (to compare). While the mode is on there is no DEV button.
--
-- Home shows and hides the panel (hidden, nothing of it is in the shot); its
-- cross ends the mode. Only where Zomboid/Lua/knox_dev.txt is, or with -debug.
-- The scenes are in 42/media/knox/studio_ru.txt (see its header); "filmed" marks
-- go to knox_studio.txt. Things it makes are the test bench's
-- (KnoxTestBench: "Clean up" takes them away).

if not KnoxStorage then require "Knox/KnoxStorage" end
require "ISUI/ISPanel"
require "Knox/KnoxTheme"
require "Knox/KnoxWindowDrag"
require "Knox/KnoxTestBench"

KnoxStudio = KnoxStudio or ISPanel:derive("KnoxStudio")
local S = KnoxStudio
local T = KnoxTheme
local B = KnoxTestBench
local MOD_ID = T.MOD_ID
local MARKS = "knox_studio.txt"

S.active = S.active or false     -- the mode is on (the panel shown or hidden)
S.done = S.done or {}
S.god = S.god or false

-- The scenes ---------------------------------------------------------------------

local function trim(s) return (string.gsub(s or "", "^%s*(.-)%s*$", "%1")) end

--- {chapter = {n, title}, title, actions = {ids}, shot, voice, id} for each scene.
function S.load()
    local r = getModFileReader(MOD_ID, "media/knox/studio_ru.txt", false)
    local scenes, chapter, cur, field = {}, nil, nil, nil
    local count = {}
    if r then
        local line = r:readLine()
        while line do
            line = string.gsub(line, "\r", "")
            local c1 = string.sub(line, 1, 1)
            if c1 == ";" then
                -- a comment
            elseif c1 == "=" then
                local n, title = string.match(line, "^=%s*(%d+)%s*|%s*(.-)%s*$")
                chapter = {n = tonumber(n) or 0, title = title or ""}
                field = nil
            elseif c1 == "#" then
                local ch = chapter or {n = 0, title = ""}
                count[ch.n] = (count[ch.n] or 0) + 1
                cur = {chapter = ch, title = trim(string.sub(line, 2)), actions = {}, shot = "", voice = "",
                       id = ch.n .. "." .. count[ch.n]}
                table.insert(scenes, cur)
                field = nil
            elseif cur and c1 == "@" then
                for a in string.gmatch(string.sub(line, 2), "[%w_]+") do table.insert(cur.actions, a) end
            elseif cur and c1 == ">" then
                field = "shot"
                cur.shot = trim(string.sub(line, 2))
            elseif cur and c1 == "~" then
                field = "voice"
                cur.voice = trim(string.sub(line, 2))
            elseif cur and field and trim(line) ~= "" then
                cur[field] = cur[field] .. " " .. trim(line)
            end
            line = r:readLine()
        end
        r:close()
    end
    S.scenes = scenes
end

local function loadMarks()
    S.done = {}
    local r = KnoxStorage.reader(MARKS)
    if not r then return end
    local line = r:readLine()
    while line do
        local id = string.match(line, "^(%d+%.%d+)|1%s*$")
        if id then S.done[id] = true end
        line = r:readLine()
    end
    r:close()
end

local function saveMarks()
    local w = KnoxStorage.writer(MARKS)
    if not w then return end
    for _, sc in ipairs(S.scenes or {}) do
        if S.done[sc.id] then w:write(sc.id .. "|1\r\n") end
    end
    w:close()
end

-- What the buttons do ------------------------------------------------------------

local function exists(ft) return ft and getScriptManager():FindItem(ft) ~= nil end
local function first(list)
    for _, ft in ipairs(list) do if exists(ft) then return ft end end
    return nil
end
local function tag(item)
    if item then item:getModData().knoxBench = true end
    return item
end
local function give(player, list)
    local ft = type(list) == "table" and first(list) or (exists(list) and list or nil)
    return ft and tag(player:getInventory():AddItem(ft)) or nil
end
local function dirty()
    if KnoxScreen and KnoxScreen.instance then KnoxScreen.instance:markAllDirty() end
    if KnoxLootPanel then KnoxLootPanel.dirty = true end
end
--- Something lying on the floor by the character (the bench's "Clean up" takes it away).
local function onFloor(player, ft)
    local sq = player:getCurrentSquare()
    if not sq or not exists(ft) then return nil end
    local it = sq:AddWorldInventoryItem(ft, ZombRandFloat(0.3, 0.7), ZombRandFloat(0.3, 0.7), 0)
    if it then table.insert(B.dumped, tag(it)) end
    return it
end
local function settingsPage(page)
    if not KnoxSettings then return end
    if not KnoxSettings.instance or KnoxSettings.instance.closing then KnoxSettings.open() end
    if KnoxSettings.instance then KnoxSettings.instance:selectPage(page) end
end
local function fluidOf(item)
    return item and item.getFluidContainer and item:getFluidContainer() or nil
end

-- Restore only the change this panel made, never another character in the same slot.
local function releaseGod()
    local owner, slot = S.godOwner, S.godSlot
    S.god, S.godOwner, S.godSlot = false, nil, nil
    if owner and getSpecificPlayer(slot) == owner then owner:setGodMod(false) end
end

S.ACTIONS = {
    -- the clean shot
    Day = function() getGameTime():setTimeOfDay(12.0) end,
    Clear = function() pcall(function() getClimateManager():stopWeatherAndThunder() end) end,
    NoZombies = function(p)
        local list = getCell():getZombieList()
        for i = list:size() - 1, 0, -1 do
            local z = list:get(i)
            if z and math.abs(z:getX() - p:getX()) < 70 and math.abs(z:getY() - p:getY()) < 70 then
                z:removeFromWorld()
                z:removeFromSquare()
            end
        end
    end,
    God = function(p, n)
        if S.god then releaseGod() return end
        if not p then return end
        if not p:isGodMod() then
            p:setGodMod(true)
            S.godOwner, S.godSlot = p, n or p:getPlayerNum()
        end
        S.god = true
    end,
    Vanilla = function()
        Knox.vanillaShot = not Knox.vanillaShot
        if Knox.vanillaShot and KnoxScreen and KnoxScreen.instance then KnoxScreen.instance:close() end
    end,
    Cleanup = function(p)
        B.cleanup(p)
        B.removeBodies()
    end,
    -- the bench's scenes
    Prepare = function(p, n) B.prepare(p, n) end,
    Shuffle = function(p) B.shuffle(p) end,
    Take3 = function(p) B.take3(p) end,
    Back3 = function(p) B.back3(p) end,
    Bandages = function(p) B.bandages(p) end,
    Generator = function(p) B.generator(p) end,
    WaterPot = function(p) B.waterPot(p) end,
    TwoBodies = function(p) B.twoBodies(p) end,
    Hammer = function(p) B.addHammer(p) end,
    Tent = function(p, n) B.tent(p, n) end,
    -- the filming's own
    HotPot = function(p)
        local it = give(p, "Base.Pot")
        local fc = fluidOf(it)
        if fc then pcall(function() fc:addFluid(FluidType.Water, fc:getCapacity()) end) end
        if it then it:setItemHeat(2.6) end
    end,
    ColdBottle = function(p)
        local it = give(p, "Base.WaterBottle")
        local fc = fluidOf(it)
        if fc and fc:isEmpty() then pcall(function() fc:addFluid(FluidType.Water, fc:getCapacity()) end) end
        if it then it:setItemHeat(0.25) end
    end,
    Jacket = function(p)
        local it = give(p, {"Base.Jacket_Padded", "Base.Jacket_WhiteTINT", "Base.JacketLong_Random", "Base.Jacket_Black"})
        if it and KnoxEquip then KnoxEquip.wearItem(p, it, nil) end
    end,
    FullBag = function(p)
        local bag = onFloor(p, first({"Base.Bag_Schoolbag", "Base.Bag_Schoolbag_Kids", "Base.Bag_Satchel"}))
        local inv = bag and bag.getInventory and bag:getInventory()
        if inv then
            for _, ft in ipairs({"Base.Apple", "Base.Pencil", "Base.Book"}) do
                if exists(ft) then tag(inv:AddItem(ft)) end
            end
        end
    end,
    Keys = function(p)
        for _ = 1, 4 do
            local k = give(p, "Base.Key1")
            if k then k:setKeyId(ZombRand(100000)) end
        end
    end,
    Weapon = function(p)
        local it = give(p, {"Base.BaseballBat", "Base.Bat"})
        if it then p:setPrimaryHandItem(it) end
    end,
    Steak = function(p)
        give(p, "Base.Steak")
        give(p, {"Base.Pan", "Base.GridlePan"})
    end,
    Radio = function(p) give(p, {"Base.WalkieTalkie2", "Base.WalkieTalkie3", "Base.RadioRed", "Base.RadioBlack"}) end,
    Bottles = function(p)
        local full = give(p, "Base.WaterBottle")
        local fc = fluidOf(full)
        if fc and fc:isEmpty() then pcall(function() fc:addFluid(FluidType.Water, fc:getCapacity()) end) end
        local empty = give(p, "Base.WaterBottle")
        local ec = fluidOf(empty)
        if ec then pcall(function() ec:Empty() end) end
    end,
    SearchOn = function()
        T.settings["search"] = "1"
        T.saveSettings()
    end,
    SearchOff = function()
        T.settings["search"] = "0"
        T.saveSettings()
    end,
    -- the containers around as never looked into: the search shows again
    Research = function(p, n)
        local screen = KnoxScreen and KnoxScreen.instance
        if screen and screen.loot then
            local mp = isClient and isClient()
            for _, c in ipairs(screen.loot.containers or {}) do
                local cont = c.container
                if cont and cont:getType() ~= "floor" then
                    KnoxLootPanel.unmarkSeen(cont)
                    local items = cont:getItems()
                    for i = 0, items:size() - 1 do
                        local it = items:get(i)
                        if KnoxSearch then KnoxSearch.known[it] = nil end
                        -- In MP the server owns each character's knowledge, not the item.
                        if not mp and it:hasModData() then it:getModData().knoxK = nil end
                    end
                end
            end
            if KnoxSearch then KnoxSearch.contentsChanged() end
            screen:close()
        end
        Knox.open(n or 0)
    end,
    SetModules = function() settingsPage("modules") end,
    SetLook = function() settingsPage("look") end,
    SetGame = function() settingsPage("game") end,
    SetOrder = function() settingsPage("order") end,
    SetControls = function() settingsPage("controls") end,
    -- the teaser's (2026-11-15): Bryan's death in the game's list, the pharmacy, the gun
    Night = function() getGameTime():setTimeOfDay(23.0) end,
    Junk = function(p)
        local n = 0
        for _, ft in ipairs(S.JUNK) do
            if n >= 40 then break end
            if exists(ft) then
                tag(p:getInventory():AddItem(ft))
                n = n + 1
            end
        end
        dirty()
    end,
    NoBandages = function(p)
        local function walk(inv, depth)
            local items, gone = inv:getItems(), {}
            for i = 0, items:size() - 1 do
                local it = items:get(i)
                local t = it:getType() or ""
                if string.find(t, "Bandage") or string.find(t, "RippedSheets") then
                    table.insert(gone, it)
                elseif depth < 3 and it:IsInventoryContainer() then
                    walk(it:getInventory(), depth + 1)
                end
            end
            for _, it in ipairs(gone) do inv:Remove(it) end
        end
        walk(p:getInventory(), 0)
        dirty()
    end,
    Bleed = function(p)
        local bp = p:getBodyDamage():getBodyPart(BodyPartType.ForeArm_L)
        if not bp then return end
        pcall(function() bp:setBleeding(true) end)
        pcall(function() bp:setBleedingTime(30) end)
    end,
    Zombies = function(p)
        local x, y, z = math.floor(p:getX()) + 6, math.floor(p:getY()) + 2, math.floor(p:getZ())
        if not pcall(function() addZombiesInOutfit(x, y, z, 3, nil, 50) end) then
            pcall(function() addZombiesInOutfit(x, y, z, 3, nil, 50, false, false, false, false, false, false, 1) end)
        end
    end,
    Courier = function(p)
        local it = give(p, {"Base.FirstAidKit", "Base.FirstAidKit_New", "Base.Bag_MedicalBag"})
        if it then p:setPrimaryHandItem(it) end
        triggerEvent("OnClothingUpdated", p)
        dirty()
    end,
    -- the nearest cupboard gets a bandage, a jacket, a hunting rifle and a scope, and
    -- is as never looked into (the search shows them one by one)
    Stock = function(p, n)
        local cont = S.nearContainer(p)
        if not cont then return end
        for _, list in ipairs({{"Base.Bandage"}, {"Base.Jacket_Padded", "Base.Jacket_Black", "Base.JacketLong_Random"},
                               {"Base.HuntingRifle"}, {"Base.x4Scope", "Base.x2Scope"}}) do
            local ft = first(list)
            if ft then tag(cont:AddItem(ft)) end
        end
        S.ACTIONS.Research(p, n)
    end,
    Pack = function(p)
        local bag = give(p, {"Base.Bag_BigHikingBag", "Base.Bag_NormalHikingBag", "Base.Bag_ALICEpack"})
        if bag and KnoxEquip then KnoxEquip.wearItem(p, bag, nil) end
    end,
    -- an assault rifle, a laser, a magazine with one round, a full one, two boxes
    Guns = function(p)
        give(p, "Base.AssaultRifle")
        give(p, "Base.Laser")
        local one = give(p, "Base.556Clip")
        if one then
            pcall(function() one:setCurrentAmmoCount(1) end)
            if KnoxMagKnown then KnoxMagKnown.mark(one, p) end
        end
        local full = give(p, "Base.556Clip")
        if full then
            pcall(function() full:setCurrentAmmoCount(full:getMaxAmmo()) end)
            if KnoxMagKnown then KnoxMagKnown.mark(full, p) end
        end
        give(p, "Base.556Box")
        give(p, "Base.556Box")
        dirty()
    end,
    Choco = function(p)
        give(p, {"Base.Chocolate_Deux", "Base.Chocolate"})
        dirty()
    end,
    -- the nearest car's trunk nearly full, so a generator won't go in
    TrunkFull = function(p)
        local cont = S.trunk(p)
        if not cont then return end
        local cap = cont:getCapacity()
        for _ = 1, 40 do
            if cont:getContentsWeight() >= cap * 0.95 then break end
            local ft = first({"Base.Log", "Base.Plank", "Base.Bag_Schoolbag"})
            if not ft then break end
            tag(cont:AddItem(ft))
        end
        dirty()
    end,
    TrunkClear = function(p)
        local cont = S.trunk(p)
        if not cont then return end
        local items, gone = cont:getItems(), {}
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it:hasModData() and it:getModData().knoxBench then table.insert(gone, it) end
        end
        for _, it in ipairs(gone) do cont:Remove(it) end
        dirty()
    end,
    FreeOn = function()
        T.settings["grid.free"] = "1"
        T.saveSettings()
        dirty()
    end,
    FreeOff = function()
        T.settings["grid.free"] = "0"
        T.saveSettings()
        dirty()
    end,
}

-- Things of different kinds for the game's own list (each kind is a line of its own).
S.JUNK = {
    "Base.Apple", "Base.Banana", "Base.Orange", "Base.Pencil", "Base.Pen", "Base.RedPen", "Base.Book",
    "Base.Magazine", "Base.Newspaper", "Base.Notebook", "Base.Battery", "Base.Lighter", "Base.Matches",
    "Base.Spoon", "Base.Fork", "Base.ButterKnife", "Base.Socks", "Base.Paperclip", "Base.Twine",
    "Base.Thread", "Base.Needle", "Base.Scissors", "Base.Screwdriver", "Base.Nails", "Base.Screws",
    "Base.DuctTape", "Base.Glue", "Base.Candle", "Base.Comb", "Base.Lipstick", "Base.Toothbrush",
    "Base.Toothpaste", "Base.Soap2", "Base.Tissue", "Base.Wallet", "Base.Earbuds", "Base.Disc",
    "Base.Cigarettes", "Base.Gum", "Base.Crisps", "Base.Crackers", "Base.TinnedBeans", "Base.Pop",
    "Base.Peanuts", "Base.Rope", "Base.Hammer", "Base.Spatula", "Base.Whetstone", "Base.Sponge",
    "Base.Padlock", "Base.Bell", "Base.Dice", "Base.Cube", "Base.Doll", "Base.Yoyo",
}

--- The nearest container (not the floor) within two squares of the character.
function S.nearContainer(p)
    local cell, px, py, pz = getCell(), math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local best, bestD = nil, 99
    for dx = -2, 2 do
        for dy = -2, 2 do
            local sq = cell:getGridSquare(px + dx, py + dy, pz)
            local objs = sq and sq:getObjects()
            if objs then
                for i = 0, objs:size() - 1 do
                    local c = objs:get(i):getContainer()
                    local d = math.abs(dx) + math.abs(dy)
                    if c and d < bestD then best, bestD = c, d end
                end
            end
        end
    end
    return best
end

--- The trunk of the car the character is in or next to.
function S.trunk(p)
    local v = p:getVehicle() or (p.getNearVehicle and p:getNearVehicle())
    local part = v and (v:getPartById("TruckBed") or v:getPartById("TrunkDoor"))
    return part and part:getItemContainer() or nil
end

-- the clean shot's tools, always in the toolbar
S.TOOLS = {"Day", "Clear", "NoZombies", "God", "Vanilla", "Cleanup"}

local function actionLabel(id)
    local text = getTextOrNull("IGUI_KnoxST_A_" .. id) or id
    if id == "God" then text = text .. (S.god and ": +" or ": -") end
    if id == "Vanilla" then text = text .. (Knox.vanillaShot and ": +" or ": -") end
    return text
end

-- The panel ----------------------------------------------------------------------

function S:new(playerNum)
    local o = ISPanel:new(0, 0, 10, 10)
    setmetatable(o, self)
    self.__index = self
    o.playerNum = playerNum
    o.background = false
    o.moveWithMouse = false
    o.sel = 1
    o.scroll = 0
    return o
end

function S:player() return getSpecificPlayer(self.playerNum) end

-- 2026-12-30 audit: sizes, fitted list labels and buttons are constant between
-- changes to the theme, scenes or toolbar. A steady frame only moves the rows.
function S:toolbar()
    self.tools, self.toolsBottom = self:flow(S.TOOLS, T.pad, self.headerH + T.pad, self:getWidth() - T.pad * 2)
    self.godLabel, self.vanillaLabel = S.god, Knox.vanillaShot
    self.btns, self.nav = nil, nil
end

function S:layout()
    local c, pad = T.cell, T.pad
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    self:setWidth(math.min(sw - c, math.floor(c * 12.5)))
    self:setHeight(math.min(sh - c, math.floor(c * 13)))
    self.headerH = T.sectionH + 4
    self.listW = math.floor(c * 3.8)
    self.rowH = math.floor(c * 0.46)
    self.btnH = math.floor(c * 0.56)
    self.rowsCache, self.cards, self.epoch, self.sceneList = nil, {}, T.listEpoch, S.scenes
    self.ft, self.fc = T.fontH(T.fontText), T.fontH(T.fontCaps)
    local s = self.headerH - 8
    self.closeBox = {self:getWidth() - s - 4, 4, s, s}
    local x, by = self.listW + pad * 2, self:getHeight() - pad - self.btnH
    local third = math.floor((self:getWidth() - x - pad - 12) / 3)
    self.footer = {
        {x, by, third, self.btnH, getText("IGUI_KnoxST_Prev"), id = "prev"},
        {x + third + 6, by, third, self.btnH, "", id = "done"},
        {x + (third + 6) * 2, by, third, self.btnH, getText("IGUI_KnoxST_Next"), id = "next"},
    }
    self.filmed, self.mark = getText("IGUI_KnoxST_Filmed"), getText("IGUI_KnoxST_MarkFilmed")
    self.shot, self.voice = T.upper(getText("IGUI_KnoxST_Shot")), T.upper(getText("IGUI_KnoxST_Voice"))
    self.hint, self.title = getText("IGUI_KnoxST_Hide"), getText("IGUI_KnoxST_Title")
    self:toolbar()
    self.doneCount = 0
    for _, sc in ipairs(S.scenes) do if S.done[sc.id] then self.doneCount = self.doneCount + 1 end end
end

function S:createChildren()
    T.ensure()
    self:layout()
end

function S:scene() return S.scenes[self.sel] end
function S:closeRect() return self.closeBox end

--- Buttons laid out left to right from x, y within width w, wrapping: {x, y, w, h, label, id}.
function S:flow(ids, x, y, w)
    local out, bx, by = {}, x, y
    for _, id in ipairs(ids) do
        local label = actionLabel(id)
        local bw = T.buttonW(label, T.fontTile) + T.pad
        if bx > x and bx + bw > x + w then
            bx = x
            by = by + self.btnH + 6
        end
        table.insert(out, {bx, by, bw, self.btnH, label, id = id})
        bx = bx + bw + 6
    end
    local bottom = (#out > 0) and (by + self.btnH) or y
    return out, bottom
end

--- The list: one row a chapter heading or a scene. {kind, chapter | scene index}.
function S:rows()
    if self.rowsCache then return self.rowsCache end
    local out, last = {}, nil
    for i, sc in ipairs(S.scenes) do
        if sc.chapter ~= last then
            table.insert(out, {kind = "chapter", chapter = sc.chapter})
            last = sc.chapter
        end
        table.insert(out, {kind = "scene", i = i})
    end
    self.rowsCache = out
    return out
end

function S:listTop() return self.toolsBottom + T.pad end

function S:rowRect(k)
    local row = self:rows()[k]
    local r = row.box
    if not r then r = {T.pad, 0, self.listW, self.rowH} row.box = r end
    r[2] = self:listTop() + (k - 1 - self.scroll) * (self.rowH + 2)
    return r
end

local opts = {}
local function drawButtons(ui, buttons, mx, my, over, mark)
    opts.font = T.fontTile
    for i = 1, #buttons do
        local b = buttons[i]
        opts.hover = over and T.inRect(mx, my, b)
        opts.primary = (b.id == "done" and mark) or (buttons == ui.tools and
            ((b.id == "God" and S.god) or (b.id == "Vanilla" and Knox.vanillaShot)))
        T.button(ui, b, b[5], opts)
    end
end

local function sceneCard(self, sc, pw)
    local d = self.cards[sc]
    if not d then
        d = {title = T.wrap(T.upper(sc.title), T.fontCaps, pw),
             chapter = T.upper(getText("IGUI_KnoxST_Chapter", sc.chapter.n, sc.chapter.title))}
        if sc.shot ~= "" then d.shot = T.wrap(sc.shot, T.fontText, pw) end
        if sc.voice ~= "" then d.voice = T.wrap(sc.voice, T.fontText, pw - T.pad * 2) end
        self.cards[sc] = d
    end
    if d.count ~= self.doneCount then
        d.count = self.doneCount
        d.heading = d.chapter .. "   " .. d.count .. " / " .. #S.scenes
    end
    return d
end

function S:prerender()
    if self.epoch ~= T.listEpoch or self.sceneList ~= S.scenes then
        self:layout()
        self:go(self.sel)
        local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
        self:setX(math.max(-self:getWidth() + 40, math.min(sw - 40, self:getX())))
        self:setY(math.max(0, math.min(sh - 20, self:getY())))
    elseif self.godLabel ~= S.god or self.vanillaLabel ~= Knox.vanillaShot then
        self:toolbar()
    end
    local w, h, pad = self:getWidth(), self:getHeight(), T.pad
    local ft, fc = self.ft, self.fc
    local mx, my = self:getMouseX(), self:getMouseY()
    local over = self:isMouseOver()

    self:drawRect(4, 6, w, h, 0.45, 0, 0, 0)
    T.rect(self, 0, 0, w, h, T.color.window)
    T.rect(self, 0, 0, w, self.headerH, T.color.header)
    T.tileFrame(self, 0, 0, w, h, T.color.accent)
    T.caps(self, self.title, 8, math.floor((self.headerH - fc) / 2), T.color.bright)
    local cr, hint = self:closeRect(), self.hint
    T.text(self, hint, cr[1] - pad - T.measure(T.fontTile, hint), math.floor((self.headerH - T.fontTileH) / 2), T.color.dim, T.fontTile)
    T.closeButton(self, cr[1], cr[2], cr[3], over and T.inRect(mx, my, cr))
    drawButtons(self, self.tools, mx, my, over)

    -- the list, scrolled by the wheel; the scene on show framed in sand
    local rows, top, listBottom = self:rows(), self:listTop(), h - pad
    self:setStencilRect(0, top, self.listW + pad * 2, listBottom - top)
    local last = math.min(#rows, self.scroll + math.ceil((listBottom - top) / (self.rowH + 2)))
    local d = math.floor(self.rowH * 0.34)
    for k = self.scroll + 1, last do
        local row, r = rows[k], self:rowRect(k)
        if row.kind == "chapter" then
            if not row.text then
                local text = row.chapter.n .. ". " .. row.chapter.title
                row.text = T.fit(T.upper(text), T.fontTile, r[3])
            end
            T.text(self, row.text, r[1], r[2] + r[4] - T.fontTileH - 2, T.color.accent, T.fontTile)
        else
            local sc = S.scenes[row.i]
            local on = row.i == self.sel
            T.rect(self, r[1], r[2], r[3], r[4], on and T.color.header or T.color.cell)
            if over and T.inRect(mx, my, r) and not on then self:drawRect(r[1], r[2], r[3], r[4], 0.05, 1, 1, 1) end
            T.border(self, r[1], r[2], r[3], r[4], on and T.color.accent or T.color.border)
            T.rect(self, r[1] + 6, r[2] + math.floor((r[4] - d) / 2), d, d, S.done[sc.id] and T.color.ok or T.color.tileEdge)
            if not row.text then row.text = T.fit(sc.title, T.fontText, r[3] - d - 18) end
            T.text(self, row.text, r[1] + d + 12, r[2] + math.floor((r[4] - ft) / 2),
                on and T.color.bright or T.color.text, T.fontText)
        end
    end
    self:clearStencilRect()

    -- the scene
    local sc = self:scene()
    if not sc then return end
    local x, y = self.listW + pad * 2, top
    local pw = w - x - pad
    local card = sceneCard(self, sc, pw)
    T.text(self, card.heading, x, y, T.color.dim, T.fontTile)
    y = y + T.fontTileH + 6
    for i = 1, #card.title do
        T.text(self, card.title[i], x, y, T.color.accent, T.fontCaps)
        y = y + fc + 2
    end
    y = y + pad
    if card.shot then
        T.text(self, self.shot, x, y, T.color.dim, T.fontTile)
        y = y + T.fontTileH + 4
        for i = 1, #card.shot do
            T.text(self, card.shot[i], x, y, T.color.text, T.fontText)
            y = y + ft + 2
        end
        y = y + pad
    end
    -- the voice: on a darker plate, a sand line on the left (the text to read)
    if card.voice then
        T.text(self, self.voice, x, y, T.color.dim, T.fontTile)
        y = y + T.fontTileH + 4
        local vh = #card.voice * (ft + 2) + pad
        T.rect(self, x, y, pw, vh, T.color.cell)
        T.rect(self, x, y, 3, vh, T.color.accent)
        local vy = y + math.floor(pad / 2)
        for i = 1, #card.voice do
            T.text(self, card.voice[i], x + pad, vy, T.color.bright, T.fontText)
            vy = vy + ft + 2
        end
        y = y + vh + pad
    end
    -- Some scenes repeat toolbar buttons, including their current +/- label.
    if not card.actions or card.y ~= y or card.god ~= S.god or card.vanilla ~= Knox.vanillaShot then
        card.actions = self:flow(sc.actions, x, y, pw)
        card.y, card.god, card.vanilla = y, S.god, Knox.vanillaShot
    end
    self.btns, self.nav = card.actions, self.footer
    self.nav[2][5] = S.done[sc.id] and self.filmed or self.mark
    drawButtons(self, self.btns, mx, my, over)
    drawButtons(self, self.nav, mx, my, over, S.done[sc.id])
end

function S:go(i)
    self.sel = math.max(1, math.min(#S.scenes, i))
    self.btns, self.nav = nil, nil
    -- the chosen scene's row in view
    local rows = self:rows()
    for k, row in ipairs(rows) do
        if row.kind == "scene" and row.i == self.sel then
            local visible = math.max(1, math.floor((self:getHeight() - T.pad - self:listTop()) / (self.rowH + 2)))
            if k - 1 < self.scroll + 1 then self.scroll = math.max(0, k - 2) end
            if k > self.scroll + visible then self.scroll = k - visible end
            break
        end
    end
end

function S:run(id)
    local fn = S.ACTIONS[id]
    if not fn then return end
    local ok, err = pcall(fn, self:player(), self.playerNum)
    if not ok then print("[Knox] filming mode: " .. id .. " failed: " .. tostring(err)) end
    dirty()
end

function S:onMouseDown(x, y)
    if T.inRect(x, y, self:closeRect()) then
        S.stop()
        return true
    end
    -- The footer draws last. A button under it must not run a setup action.
    for i = 1, self.nav and #self.nav or 0 do
        local b = self.nav[i]
        if T.inRect(x, y, b) then
            getSoundManager():playUISound("UIActivateButton")
            local sc = self:scene()
            if b.id == "prev" then self:go(self.sel - 1)
            elseif b.id == "next" then self:go(self.sel + 1)
            elseif sc then
                S.done[sc.id] = not S.done[sc.id] or nil
                self.doneCount = self.doneCount + (S.done[sc.id] and 1 or -1)
                saveMarks()
                if S.done[sc.id] then self:go(self.sel + 1) end
            end
            return true
        end
    end
    for i = 1, 2 do
        local list = self.tools
        if i == 2 then list = self.btns end
        for j = 1, list and #list or 0 do
            local b = list[j]
            if T.inRect(x, y, b) then
                getSoundManager():playUISound("UIActivateButton")
                self:run(b.id)
                return true
            end
        end
    end
    if x < self.listW + T.pad * 2 and y > self:listTop() and y < self:getHeight() - T.pad then
        local k = self.scroll + 1 + math.floor((y - self:listTop()) / (self.rowH + 2))
        local row = self:rows()[k]
        if row and row.kind == "scene" and T.inRect(x, y, self:rowRect(k)) then
            self.sel, self.btns, self.nav = row.i, nil, nil
            getSoundManager():playUISound("UIActivateButton")
            return true
        end
    end
    KnoxWindowDrag.begin(self, x, y, self.headerH)
    return true
end

KnoxWindowDrag.install(S)

function S:onRightMouseUp(x, y) return true end
function S:onMouseWheel(del)
    local rows = #self:rows()
    local visible = math.max(1, math.floor((self:getHeight() - T.pad - self:listTop()) / (self.rowH + 2)))
    self.scroll = math.max(0, math.min(math.max(0, rows - visible), self.scroll + (del > 0 and 3 or -3)))
    return true
end

-- On and off ---------------------------------------------------------------------

function S.start(playerNum)
    if S.instance then S.stop() end
    S.load()
    loadMarks()
    local p = S:new(playerNum or 0)
    p:initialise()
    p:instantiate()
    p:setX(getCore():getScreenWidth() - p:getWidth() - T.cell)
    p:setY(math.floor((getCore():getScreenHeight() - p:getHeight()) / 2))
    p:addToUIManager()
    p:setAlwaysOnTop(true)
    S.instance = p
    S.active = true
    -- the first scene not filmed yet
    for i, sc in ipairs(S.scenes) do
        if not S.done[sc.id] then p:go(i) break end
    end
end

function S.stop()
    local p = S.instance
    if p then
        p:setVisible(false)
        p:removeFromUIManager()
    end
    S.instance = nil
    S.active = false
    Knox.vanillaShot = false
    releaseGod()
end

function S.knoxHotReload()
    local p = S.instance
    if not p then return end
    S.load()
    p:layout()
    p:go(p.sel)
end

Events.OnKeyPressed.Add(function(key)
    if key ~= Keyboard.KEY_HOME or not getSpecificPlayer(0) then return end
    if not (isDebugEnabled() or (B.devAllowed and B.devAllowed())) then return end
    if not S.instance then
        S.start(0)
    else
        -- hidden for the shot, or back
        S.instance:setVisible(not S.instance:getIsVisible())
        if S.instance:getIsVisible() then S.instance:bringToTop() end
    end
end)

return KnoxStudio
