-- Input dispatch, reach, pooled tips and generation of a new character (2026-12-30).
local T, C = KnoxTheme, KnoxControls
local pass, fail = 0, 0
local function check(name, ok)
    if ok then pass = pass + 1 else fail = fail + 1 print("FAIL " .. name) end
end

do
    C.reset()
    check("Tab opens", C.isKey("toggle", 15))
    check("plain S still walks", not C.isBoundKey(31))
    HELD[157] = true
    check("right Ctrl+S sorts", C.keyAction(31) == "sort" and C.isBoundKey(31))
    HELD[54], HELD[56] = true, true
    check("modifier order", C.mods() == "ctrl+shift+alt+")
    HELD = {}
    C.set("rotate", "rmb")
    check("RMB rotates only while held", C.isRotateButton("rmb") and C.actionFor("mouse", "rmb") == "menu")
    C.set("lock", "ctrl+key:31")
    check("duplicate key cleared", C.get("sort") == "")
    C.set("hotbarMove", "key:54")
    HELD[42] = true
    check("both shifts are the same held key", C.isHeld("hotbarMove") and not C.isHeld("quickItems"))
    HELD[42], HELD[54] = nil, true
    check("right shift does not fire two actions", C.isHeld("hotbarMove") and not C.isHeld("quickItems"))
    HELD = {}
    local oldDown = isKeyDown
    local invalid
    isKeyDown = function(code) invalid = code < 0 or code >= 256 return false end
    T.settings["bind.hotbarMove"] = "key:257"
    C.isHeld("hotbarMove")
    check("bad saved key never enters GameKeyboard", not invalid)
    C.set("hotbarMove", "key:broken")
    check("malformed hold and huge key", not C.isHeld("hotbarMove") and C.label("key:1000000") == "key:1000000")
    isKeyDown = oldDown
    C.set("hotbarMove", "key:184")
    HELD[184] = true
    check("right Alt is active", C.isHeld("hotbarMove"))
    HELD[184], HELD[56] = nil, true
    check("right Alt also accepts left Alt", C.isHeld("hotbarMove"))
    HELD[56] = nil
    C.reset()
    check("reset and release", not C.isHeld("hotbarMove") and C.isDefault())
    local keys = {}
    Viewpoint = {Keys = {get = function(id) return keys[id] end, set = function(id, s) keys[id] = s end,
        display = function(s) return s end, fallback = function() return "Q" end}}
    C.vpSet("vpTake", "ctrl+shift+key:33")
    check("Viewpoint Lua binding", C.vpGet("vpTake") == "CTRL+SHIFT+33")
    C.vpSet("vpTake", "")
    check("Viewpoint cleared", C.vpLabel(C.vpGet("vpTake")) == "-")
    local api = Viewpoint.Keys
    Viewpoint = nil
    knoxVpKeysHere = function() return true end
    knoxVpKeyGet, knoxVpKeySet, knoxVpKeyFallback, knoxVpKeyDisplay = api.get, api.set, api.fallback, api.display
    C.vpReset()
    check("Viewpoint Java binding", C.vpGet("vpOpen") == "Q" and C.vpIsDefault())
    knoxVpKeysHere = nil
    check("Viewpoint absent", not C.vpKeys() and C.vpGet("vpTake") == "")
end

do
    local W = KnoxWindowDrag
    local win = ISPanel:new(100, 100, 250, 300)
    win.parent = ISPanel:new(0, 0, 500, 400)
    check("outside the header", not W.begin(win, -5, 1, 25) and not W.begin(win, 255, 1, 25))
    check("below the header", not W.begin(win, 20, 25, 25))
    MOUSE.x, MOUSE.y, MOUSE.down[0] = 120, 110, true
    check("grab header", W.begin(win, 20, 10, 25))
    MOUSE.x, MOUSE.y = 155, 175
    W.update(win)
    check("drag follows cursor", win:getX() == 135 and win:getY() == 165)
    MOUSE.x, MOUSE.y = 1000, -50
    W.update(win)
    check("header stays reachable", win:getX() == 460 and win:getY() == 0)
    MOUSE.x, MOUSE.y, MOUSE.down[0] = 1, 1, false
    W.update(win)
    check("lost mouse up", not win.knoxMove and win:getX() == 460)
end

do
    local W, Scene = KnoxInspectWindow, KnoxInspectScene
    local scene = Scene:new(0, 0, 200, 300, {activate = function() end})
    scene:instantiate()
    MOUSE.down[0] = true
    scene:onMouseDown(10, 10)
    scene:onMouseMoveOutside(10, 20)
    check("drag outside rotates", scene.ry == 35 and scene.rx == 30)
    HELD[54] = true
    scene:onMouseMove(8, 2)
    check("shift rolls", scene.ry == 35 and scene.rz == 4)
    HELD[54], MOUSE.down[0] = nil, false
    scene:onMouseMoveOutside(10, 20)
    check("release before prerender cannot rotate again", not scene.dragging and scene.ry == 35)
    MOUSE.down[1] = true
    scene:onRightMouseDown(0, 0)
    scene:onMouseMoveOutside(3, -7)
    check("right drag pans", scene.panX == 3 and scene.panY == -7)
    clock = clock + 2500
    local angle = scene.ry
    scene:prerender()
    check("still holding RMB prevents auto spin", scene.ry == angle)
    MOUSE.down[1] = false
    scene:onRightMouseUpOutside()
    check("release right button outside", not scene.panning)
    scene:onMouseWheel(-100)
    check("zoom upper bound", scene.zoom == 30)
    scene:onMouseWheel(100)
    check("zoom lower bound", scene.zoom == 4)
    scene.window.previewH, scene.window.host = 300, {capture = {}}
    check("settings can capture the click", not scene:onMouseDown(0,0) and not scene:onRightMouseDown(0,0))
    local host = ISPanel:new(0, 0, 800, 600)
    local bag, far = {}, {}
    host.loot = {containers = {{container = bag}}}
    KnoxScreen = {instance = host}
    KnoxActions = {isReachable = function(c, p) return p == PLAYER and c == bag end}
    local function square(x, y, z)
        return {getX = function() return x end, getY = function() return y end, getZ = function() return z end}
    end
    local at = square(2, 1, 0)
    function PLAYER:getCurrentSquare() return at end
    local function inspect(c, sq)
        local item = makeInputItem("shell")
        item.container = c
        if sq then item.world = {getSquare = function() return sq end} end
        local w = W:new(host, item, 0)
        w.scene = {javaObject = {}}
        host:addChild(w)
        W.list[#W.list+1] = w
        w:activate()
        return w
    end
    local one, two, floor = inspect(bag), inspect(far), inspect(nil, square(3, 1, 0))
    W.updateAll()
    check("close a bag that went out of reach", W.isOpen(one.item) and not W.isOpen(two.item)
        and not two.parent and two.scene.javaObject.tintCleared)
    check("ground in reach", W.isOpen(floor.item))
    at, one.item.container = square(2, 1, 1), nil
    W.updateAll()
    check("changed floor and removed item", not W.isOpen(floor.item) and not W.isOpen(one.item))
    inspect(bag)
    inspect(bag)
    W.closeAll()
    check("no remaining windows", #W.list == 0 and not W.active)
    KnoxScreen, KnoxActions = nil, nil
end

-- Use B42's actual updateEat, which is also called by complete().
do
    local function lastSip(rest, mp, owned, enabled)
        local a = setmetatable({}, {__index = ISDrinkFluidAction})
        local inv, calls, finishes = {}, 0, 0
        local ratio = 0.1
        local fluid = {getFilledRatio = function() return ratio end, isEmpty = function() return ratio == 0 end}
        a.item = {getContainer = function() return owned and inv or nil end, getFluidContainer = function() return fluid end,
            syncItemFields = function() calls = calls + 1 end}
        inv.contains = function() return true end
        a.fluidContainer, a.action = fluid, {}
        a.character = {isLocalPlayer = function() return true end, getInventory = function() return inv end,
            DrinkFluid = function() ratio = rest end}
        a.consumedRatio, a.startRatio, a.targetConsumedRatio = 0, 0.1, 0.1
        function a:forceComplete() finishes = finishes + 1 end
        local client, module = isClient, T.modules.inventory
        isClient = function() return mp end
        T.modules.inventory = enabled
        a:updateEat(0.995)
        if ratio == 0 then a:complete() end
        isClient, T.modules.inventory = client, module
        return finishes, calls
    end
    local n, calls = lastSip(0, false, true, true)
    check("last sip completes once in solo", n == 1 and calls == 1)
    check("some left", lastSip(0.01, false, true, true) == 0)
    check("client does not force server action", lastSip(0, true, true, true) == 0)
    check("not in inventory", lastSip(0, false, false, true) == 0)
    check("module disabled", lastSip(0, false, true, false) == 0)
end

-- A server's final level can arrive one frame before ActionManager's
-- completion. Keep B42's own stop and perform paths (audit, 2026-12-30).
do
    local oldClient, oldStop, oldPerform = isClient, ISBaseTimedAction.stop, ISBaseTimedAction.perform
    local stopped, performed, forced = 0, 0, 0
    ISBaseTimedAction.stop = function() stopped = stopped + 1 end
    ISBaseTimedAction.perform = function() performed = performed + 1 end
    isClient = function() return true end
    CharacterActionAnims = {Drink = "drink"}
    local function active(portion)
        local function nop() end
        local c, inv, item = {localPlayer = true}, {}, {model = "native"}
        local fluid = {empty = false}
        function fluid:isEmpty() return self.empty end
        function c:getInventory() return inv end
        function c:isLocalPlayer() return self.localPlayer end
        function c:isDead() return self.dead == true end
        function c:getPlayerNum() return 0 end
        c.reportEvent = nop
        inv.item = item
        function inv:containsID(id) return self.item and self.item:getID() == id end
        function inv:getItemById(id) return self:containsID(id) and self.item or nil end
        function inv:contains(obj) return self.item == obj end
        inv.setDrawDirty = nop
        item.fluid, item.container = fluid, inv
        function item:getID() return 42 end
        function item:getContainer() return self.container end
        function item:getFluidContainer() return self.fluid end
        function item:getJobDelta() return self.progress end
        function item:setJobDelta(progress) self.progress = progress end
        function item:getStaticModel() return self.model end
        function item:getWorldStaticModel() return "worldBottle" end
        function item:getEatType() return self.eat end
        item.getWorldItem, item.getCustomMenuOption, item.setJobType = nop, nop, nop
        local a = setmetatable({item = item, character = c, eatSound = "", eatAudio = 0, startRatio = 1,
            targetConsumedRatio = portion, percentage = portion, fluidContainer = fluid, Type = "ISDrinkFluidAction",
            action = {isStarted = function() return true end}}, {__index = ISDrinkFluidAction})
        a.setAnimVariable, a.setActionAnim, a.setOverrideHandModels = nop, nop, nop
        function a:setOverrideHandModelsString(left, right) self.left, self.right = left, right end
        function a:forceComplete() forced = forced + 1 end
        return a, item, c, inv, fluid
    end
    local a, item, c, inv, fluid = active(1)
    check("normal nonempty action", a:isValid())
    fluid.empty = true
    check("already empty before starting", not a:isValid())
    fluid.empty = false
    a:start()
    check("keep native model", not a.left and not a.right)
    fluid.empty = true
    check("no progress on an empty bottle", not a:isValid())
    item.progress = 0.9704
    check("MP full drink can wait for server confirmation", a:isValid() and a:isValid()
        and stopped == 0 and performed == 0 and forced == 0)
    local originalAction = a.action
    a.action = {isStarted = function() return true end}
    check("does not cover a later action", not a:isValid())
    a.action = originalAction
    a.action.isStarted = function() return false end
    check("no unstarted action", not a:isValid())
    a.action.isStarted = function() return true end
    c.localPlayer = false
    check("another player", not a:isValid())
    c.localPlayer, c.dead = true, true
    check("dead player", not a:isValid())
    c.dead, T.modules.inventory = false, false
    check("vanilla mode", not a:isValid())
    T.modules.inventory, item.container = true, {}
    check("left main inventory", not a:isValid())
    item.container, inv.item = inv, {getID = item.getID}
    check("same ID, different object in the container", not a:isValid())
    inv.item, item.fluid = item, {}
    check("another fluid container", not a:isValid())
    item.fluid = fluid
    a:stop()
    check("manual cancellation and server rejection still stop", stopped == 1 and performed == 0 and forced == 0)
    check("stop cleared progress", not a:isValid())
    a, item, c, inv, fluid = active(1)
    fluid.empty = true
    a:start()
    item.progress = 0.97
    check("no continuation if empty at start", not a:isValid())
    a, item, c, inv, fluid = active(1)
    a.Type = "AnotherModDrink"
    a:start()
    item.progress, fluid.empty = 0.97, true
    check("other actions keep their own validation", not a:isValid())
    a, item, c, inv, fluid = active(0.5)
    item.model = nil
    a:start()
    check("missing native model gets a bottle", not a.left and a.right == "worldBottle")
    item.progress, fluid.empty = 0.97, true
    check("partial drink cannot authorize an emptied bottle", not a:isValid())
    a, item, c, inv, fluid = active(1)
    item.model, item.eat = "", "Pot"
    a:start()
    check("pot uses opposite hand", a.left == "worldBottle" and not a.right)
    item.progress, fluid.empty = 0.97, true
    if a:isValid() then a:perform() end
    check("normal completion exactly once", stopped == 1 and performed == 1 and forced == 0)
    isClient, ISBaseTimedAction.stop, ISBaseTimedAction.perform = oldClient, oldStop, oldPerform
end

do
    local page, k, all = makeInputPage(8)
    local function sync()
        page.knoxTab = "prof"
        CharacterCreationMain.prerender(page)
        page.knoxTab = "traits"
        CharacterCreationMain.prerender(page)
    end
    local function state(def)
        for _, row in ipairs(page.knoxTraits.items) do
            if row.item.def == def then return row.item.state end
        end
    end
    k.listboxProf:addItem("Prof", all[1])
    CharacterCreationMain.prerender(page)
    check("hidden lists wait for their own tab", page.knoxTraits.updates == 0 and page.knoxProfs.updates == 0)
    sync()
    check("initial traits and profession", not page.knoxError and state(all[1]) == "chosen" and state(all[3]) == "open"
        and page.knoxProfs.items[1].item == all[1])
    local selected, open = k.listboxTraitSelected.items, k.listboxTrait.items
    selected[1].item, open[1].item = open[1].item, selected[1].item
    k.listboxProf.items[1].item = all[2]
    sync()
    check("preset with the same counts refreshes traits", state(all[1]) == "open" and state(all[3]) == "chosen")
    check("different occupation with the same count", page.knoxProfs.items[1].item == all[2])
    local updates = page.knoxTraits.updates
    sync()
    check("unchanged list is reused", page.knoxTraits.updates == updates and not page.knoxError)
    local first = page.knoxChips[1]
    all[3].label = "Changed"
    selected[2] = nil
    sync()
    check("shorter list releases chip and choice", #page.knoxChips == 1 and #page.knox.chips == 1
        and #page.knoxChoice.selected == 1 and page.knoxChips[1] == first and first.label == "Changed")
    all[3].isFree = function() return true end
    sync()
    check("a granted trait has no removal rectangle", #page.knoxChips == 0 and #page.knox.chips == 1)
    page.forenameEntry, page.surnameEntry = {getText = function() return "Leo" end}, {getText = function() return "Two" end}
    sync()
    local line = page.knox.nameLines[1]
    page.surnameEntry.getText = function() return "Six" end
    sync()
    check("a name change with the same width", line == "Leo Two" and page.knox.nameLines[1] == "Leo Six")
    local hint = page.knox.IGUI_Knox_Char_Hint
    page.knox.infoTraits[3] = 330
    CharacterCreationMain.prerender(page)
    check("new hint width", hint and page.knox.IGUI_Knox_Char_Hint.width < hint.width)
    local old = page.knox.IGUI_Knox_Char_Hint
    CharacterCreationMain.prerender(page)
    check("constant hint is not wrapped again", old == page.knox.IGUI_Knox_Char_Hint)
    local picker = {removeFromUIManager = function(p) p.gone = true end}
    page.knoxOpenPicker = picker
    CharacterCreationMain.setVisible(page, false)
    check("character page releases its picker", picker.gone and not page.knoxOpenPicker)
    page, k, all = makeInputPage(8)
    all[3].label = all[1].label
    sync()
    check("a mod's same-label trait is not selected by association", state(all[1]) == "chosen" and state(all[3]) == "open")
    MainScreen.instance = nil
end

do
    local k = KnoxTooltip
    local item = makeInputItem("Sample")
    local labels, show = {}, T.keyHint
    T.keyHint = function(_, x, y, key, label) labels[label] = true end
    k.want(item, 0, false, true)
    k.apply()
    local tip = k.tip
    tip:render()
    check("mixed stack hint survives apply", labels[getText("IGUI_Knox_TipHint_stackKinds")])
    local old = PLAYER
    PLAYER = {kind = "IsoPlayer"}
    k.want(item, 0)
    k.apply()
    check("tooltip follows replacement character", tip.tooltip:getCharacter() == PLAYER)
    check("context width matches tooltip", k.widthFor(item, 0) == tip:getWidth())
    k.apply()
    check("hidden tooltip releases its item", not tip.inUIManager and not tip.knoxShown and not luaHolds(tip, item))
    k.reset()
    check("reset clears item in measures as well", not luaHolds(k, item) and not luaHolds(k, PLAYER))
    PLAYER = old
    local special = makeInputItem("font")
    k.widthFor(special, 0)
    check("a renamed item cannot store data in the font", not luaHolds(T.fontHeader, special))
    T.keyHint = show
    k.reset()
end

do
    local k, notes, desc = KnoxTooltip, knoxTooltipNotes, T.itemDescription
    local item = makeInputItem("Notes")
    k.want(item, 0)
    k.apply()
    local tip = k.tip
    local note, hint = "0.725;0.7;0.659;One\n0.1;0.9;0.2;Two", "Hint"
    knoxTooltipNotes = function() return note end
    T.itemDescription = function() return "Body", hint end
    tip:render()
    local lines, h = tip.knoxDesc, tip:getHeight()
    check("notes, separators and hint", lines and lines[1].color == T.color.text and lines[2].gap
        and lines[3].color.g == 0.9 and lines[4].sep and lines[5].text == "Body" and lines[6].gap
        and lines[7].text == "Hint" and lines[7].marker)
    tip:render()
    check("reuse unchanged note layout", tip.knoxDesc == lines and tip:getHeight() == h)
    hint = "New"
    tip:render()
    check("new fluid hint on same item", tip.knoxDesc ~= lines and tip.knoxDesc[7].text == "New")
    note = "x;bad;rgb;Text"
    tip:render()
    check("changed note with unreadable color", tip.knoxDesc[1].text == "Text"
        and tip.knoxDesc[1].color == T.color.text and tip:getHeight() < h)
    local old = tip.knoxDesc
    item.DoTooltip = function(self, t) t:setWidth(1200) t:setHeight(80) end
    tip:render()
    check("rewrap when the game's stats widen", tip.knoxDesc ~= old and tip.knoxDesc.width > old.width)
    knoxTooltipNotes, T.itemDescription = notes, desc
    tip:render()
    check("last note removed", not tip.knoxDesc)
    local count = 0
    local cu = {draw = function(ui, n) count = count + n end}
    CasualtiesUndead = {DressingTooltip = cu, Dressing = {isDressing = function() return true end,
        remaining = function() return 0.9 end}}
    tip:render()
    cu.draw(tip, 1)
    check("bandage row not drawn twice", count == 0)
    tip:render()
    cu.draw({}, 2)
    cu.draw(tip, 1)
    check("another tooltip keeps the addon", count == 2)
    T.javaFonts = false
    tip:render()
    cu.draw(tip, 3)
    check("fallback to unstyled addon", count == 5)
    T.javaFonts, CasualtiesUndead = true, nil
    k.reset()
end

do
    local item = makeInputItem("Food")
    local old, draw, out = instanceof, T.text, {}
    instanceof = function(o, name) return (o == item and name == "Food") or old(o, name) end
    T.text = function(ui, s) out[s] = true end
    function item:getHungerChange() return -0.15 end
    function item:getThirstChange() return -0.03 end
    function item:getStressChange() return -0.02 end
    function item:getEnduranceChange() return 0 end
    function item:getBoredomChange() return 10 end
    function item:getUnhappyChange() return -5 end
    function item:isPackaged() return false end
    KnoxTooltip.want(item, 0)
    KnoxTooltip.apply()
    local tip = KnoxTooltip.tip
    tip.knoxModuleSample = {w = 1, h = 1}
    tip:render()
    check("food preview uses negative hunger, thirst and stress", out["-15"] and out["-3"] and out["-2"])
    check("food boredom and unhappiness are already in points", out["+10"] and out["-5"])
    local tags = ItemTag
    out, ItemTag = {}, {HIDE_HUNGER_CHANGE = {}}
    function item:hasTag(tag) return tag == ItemTag.HIDE_HUNGER_CHANGE end
    tip:render()
    check("respect the game's hidden hunger tag", not out["-15"] and out["+10"])
    ItemTag = tags
    instanceof, T.text = old, draw
    KnoxTooltip.reset()
end

do
    local tip = ISToolTip:new(0, 0, 0, 0)
    tip.Type, tip.description, tip.name = "ISToolTip", "A|B", "C"
    tip:doLayout()
    check("option text", tip.knoxLines[1][1].text == "A|B")
    tip.name, tip.description = "B|C", "A"
    tip:doLayout()
    check("different name and text containing a delimiter", tip.knoxLines[1][1].text == "A")
    tip.description = "<IMAGE:media/test.png>"
    tip:doLayout()
    check("image left to B42", tip.plain)
    tip:reset()
    tip.name, tip.texture = "Icon", {getWidth = function() return 30 end, getHeight = function() return 80 end}
    tip:doLayout()
    check("a named option fits the entire texture", tip:getHeight() >= tip.knoxTop + 80)
    tip.knoxNeeds = {old = true}
    tip:reset()
    check("pooled item releases recipe and text", not tip.knoxNeeds and not tip.knoxLayout and not tip.knoxLines)
    local craft = ISRecipeTooltip:new(0, 0, 0, 0)
    craft.Type, craft.logic, craft.recipe = "CraftTooltip", {}, {n = 64}
    local calls = 0
    function craft:layoutContents(x, y)
        if not self.contents then
            calls = calls + 1
            self.contents = {self.logic, self.recipe}
            self.contentsWidth, self.contentsHeight = self.recipe.n, 80
        end
        return self.contentsWidth, self.contentsHeight
    end
    craft:doLayout()
    local w = craft:getWidth()
    craft:doLayout()
    check("unchanged recipe", calls == 1 and w > 0)
    craft.recipe = {n = 96}
    craft:doLayout()
    check("another recipe with identical title", calls == 2 and craft:getWidth() > w)
    craft.logic = {}
    craft:doLayout()
    check("another set of ingredients", calls == 3 and craft.contents[1] == craft.logic)
    craft.contents = nil
    craft:doLayout()
    check("rows reset by the game", calls == 4 and craft.contents[2] == craft.recipe)
end

print("ui_input: " .. pass .. " pass, " .. fail .. " fail")
if fail > 0 then error("input/tooltip test failed") end
