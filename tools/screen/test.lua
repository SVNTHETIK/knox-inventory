-- Inventory, search, active tab, hotbar input and release (audit, 2026-12-30).
local G, T, S, P = TEST, KnoxTheme, KnoxScreen, KnoxSlotPicker
local function reset()
    T.listsOff, T.modules.inventory, T.modules.hotbar, T.modules.health = nil, true, true, true
    T.settings["hotbar.order"] = ""
    HB.availableSlot, HB.attachedItems = {slot("Back"),slot("Belt"),slot("Left")}, {}
    G.key, G.noBar, G.mp, G.missing, G.dead, G.busy, G.unseen, G.equipped = nil, nil, nil, nil, nil, nil, nil, nil
    G.mx, G.my, G.dev, G.lang, G.hideClock, G.hideDate = 0, 0, false, "EN", false, false
    G.speed, G.weight, G.counts, G.num = 1, nil, 0, 3
    G.activated, G.started, G.attached, G.context, G.found = nil, nil, nil, nil, nil
    MOUSE.down = {}
    KnoxDrag.cancel()
end

reset()
do
    local java = knoxSetScreenOpen
    T.active, knoxSetScreenOpen = false, nil
    S.toggle(0)
    check("without Java", not S.instance)
    T.active = true
    S.openWith(0, {})
    check("old jar cannot take inventory", not S.instance)
    knoxSetScreenOpen = java
    T.modules.inventory = false
    S.toggle(0)
    check("module off", not S.instance)
    T.modules.inventory = true
    S.toggle(1)
    check("secondary player keeps vanilla", not S.instance)
    JoypadState = {players = {true}}
    S.toggle(0)
    check("controller keeps vanilla", not S.instance)
    JoypadState = nil
    G.dead = true
    S.toggle(0)
    check("dead player", not S.instance)
    G.dead, G.missing = false, true
    S.toggle(0)
    check("player gone", not S.instance)
    G.missing = nil
    local s = G.start()
    G.frame(s)
    local selected = s.loot.selected
    S.openWith(1, {})
    check("secondary focus cannot move main window", S.instance == s and s.loot.selected == selected)
    S.toggle(1)
    check("secondary close cannot dismiss main window", S.instance == s and G.open)
    local container = {}
    S.openWith(0, container)
    check("main focus still works", s.loot.selected == container)
    T.modules.inventory = false
    S.toggle(0)
    check("close after disabling", not S.instance and not G.open)
end

reset()
do
    local s = G.start(780, 720)
    G.frame(s)
    check("narrow viewport", s.loot == nil)
    local box = s.searchBox
    box:focus()
    box:setText("abc")
    G.frame(s)
    G.healthStamp = KnoxControls.stamp
    local before = s.hints
    s:setTab("Health")
    G.frame(s)
    check("hidden search on a narrow screen", not box:getIsVisible() and not box:isFocused() and not S.search)
    local r = s:searchRect()
    s:onMouseDown(r[1]+4, r[2]+2)
    check("hidden field cannot take focus", not box:isFocused())
    check("same stamp, different hints", s.hints ~= before and s.hints[1].label == "Health")
    s:setTab("Equipment")
    G.frame(s)
    check("search returns without typing", box:getIsVisible() and box:getText() == "" and s.hints[1].label ~= "Health")
    s:close()
end

reset()
do
    local s = G.start()
    local box = s.searchBox
    G.frame(s)
    local r = s:searchRect()
    check("unmoved field", r == s:searchRect())
    s:onMouseDown(r[1]+1, r[2]+2)
    check("entry focused", s:searchFocused())
    box:setText("    ")
    G.frame(s)
    check("empty query", not S.search and not s:foundRect() and G.counts == 0)
    local long = "科  полка" .. string.rep(" ", 1800) .. "包刀"
    for _,text in ipairs({"Тест", "КЛЮЧ", "A😀  я", "  刀 ", "  甲  乙\t", " ", "\t a\t", ""}) do
        box:setText(text)
        G.frame(s)
        local expected = string.gsub(text, "^%s+", "")
        expected = string.gsub(expected, "%s+$", "")
        check("mixed query trim", S.search == (expected ~= "" and T.lower(expected) or nil))
    end
    box:setText("  " .. long .. string.rep(" ", 1700))
    G.frame(s)
    check("long paste", S.search == T.lower(long))
    G.counts = 0
    box:setText("  Knife  ")
    G.frame(s)
    local fr = s:foundRect()
    check("query trimmed once", S.search == "knife" and G.counts == 1 and fr == s:foundRect())
    G.frame(s, 300)
    check("no early recount", G.counts == 1)
    G.num = 111
    G.frame(s, 1)
    local nextRect, _, num = s:foundRect()
    check("updated count and rect", num == "111" and nextRect ~= fr and G.counts == 2)
    check("new count rolls", s.foundPlate.text == "111" and s.foundPlate.old == "3")
    s:onMouseDown(nextRect[1]+2, nextRect[2]+2)
    check("result hit", G.found == s)
    G.found = nil
    box:setText("SCOPE")
    G.frame(s)
    check("new query immediately", S.search == "scope" and G.counts == 3)
    s:onKeyRelease(Keyboard.KEY_ESCAPE)
    check("Esc clears first", not S.search and not box:isFocused() and box:getText() == "" and S.instance == s)
    box:setText("SCOPE")
    G.frame(s)
    check("new text after clear", S.search == "scope")
    local cr = s:searchClearRect()
    s:onMouseDown(cr[1]+1, cr[2]+1)
    G.frame(s)
    check("cross", not S.search and box:getText() == "")
    box:focus()
    MOUSE.down[0] = true
    G.frame(s)
    check("outside click ends typing", not s:searchFocused())
    MOUSE.down[0] = nil
    local en = s:tabRects()
    local hints = s.hints
    G.lang = "OTHER"
    G.frame(s)
    local other = s:tabRects()
    check("language relayout", en ~= other and en[1].label ~= other[1].label)
    check("native placeholder", box.placeholder == getText("IGUI_Knox_SearchItems") and box:getX() == s:searchTextRect())
    check("translated hints", s.hints ~= hints)
    T.listEpoch = T.listEpoch + 1
    G.frame(s)
    check("font and theme invalidation", s:tabRects() ~= other and s.lists.search.epoch == T.listEpoch)
    local settingsX, settingsY = s:settingsRect()
    s:onMouseDown(settingsX, settingsY)
    s:onMouseUp(1, 200)
    check("no gear press released outside", not G.settings)
    s:onMouseDown(settingsX, settingsY)
    s:onMouseUp(settingsX, settingsY)
    check("gear click", G.settings)
    G.settings = nil
    G.mp = false
    G.frame(s)
    local speed = s.speedRects[1]
    s:onMouseDown(speed[1], speed[2])
    check("single player pause", G.clicked == "Pause")
    G.clicked, G.mp = nil, true
    s:onMouseDown(speed[1], speed[2])
    check("stale click cannot change MP speed", not G.clicked)
    G.frame(s)
    check("no MP speed buttons", not s.speedRects)
    G.mp = false
    G.frame(s)
    check("speed after MP", s.speedRects[1][5] == 0)
    G.mapOff = true
    s:setTab("Map")
    check("disabled map", S.instance == s and not G.map)
    G.mapOff = false
    s:setTab("Map")
    check("native map", not S.instance and G.map == 0)
end

reset()
do
    local s = G.start()
    G.frame(s)
    check("Esc and reload guard", s:isKeyConsumed(Keyboard.KEY_ESCAPE) and s:isKeyConsumed(99))
    check("tab guard", s:isKeyConsumed(Keyboard.KEY_TAB))
    s:onKeyPress(Keyboard.KEY_TAB)
    check("held during opening", S.instance == s)
    clock = S.openedAt + 350
    s.searchBox:focus()
    s:onKeyPress(Keyboard.KEY_TAB)
    check("typing", S.instance == s)
    s:clearSearch()
    s:onKeyPress(Keyboard.KEY_TAB)
    check("tab closes after 350 ms", not S.instance)
    s = G.start()
    G.frame(s)
    local a, b = newItem(1), newItem(2)
    local q = s.quickSlots[1]
    q.over, HB.attachedItems[1] = true, a
    MOUSE.down[2] = true
    G.frame(s)
    check("middle press inspects", G.inspect == a)
    G.inspect = nil
    G.frame(s)
    check("held middle does not repeat", not G.inspect)
    MOUSE.down[2] = nil
    G.frame(s)
    s:setTab("Health")
    MOUSE.down[2] = true
    G.frame(s)
    check("inspect on Health as well", G.inspect == a)
    MOUSE.down[2] = nil
    s:setTab("Equipment")
    q:onMouseDown(0,0)
    HB.attachedItems[1] = b
    q:onMouseUp(0,0)
    check("replaced item after press", not G.activated)
    q:onMouseDown(0,0)
    G.busy = b
    q:onMouseUp(0,0)
    q:onRightMouseUp(0,0)
    check("item now in action", not G.activated and not G.context)
    G.busy = nil
    q:onRightMouseUp(0,0)
    check("live item menu", G.context == 1)
    q:onMouseDown(0,0)
    q:onMouseUp(0,0)
    check("live item activates", G.activated == 1 and G.src.id == "quick:1")
    G.primary = b
    q:onMouseDown(0,0)
    q:onMouseUp(0,0)
    check("sheathe progress from hand", G.src.id == "hand1" and G.dest.id == "quick:1")
    G.primary = nil
    MOUSE.down[0] = true
    q:onMouseDown(0,0)
    HB.attachedItems[1], G.mx = a, 17
    q:onMouseMove(17,0)
    check("stale drag refused", not G.started)
    q:onMouseDown(0,0)
    G.mx = 25
    q:onMouseMove(8,0)
    check("live drag", G.started == a)
    G.key = Keyboard.KEY_LMENU
    q:onMouseDown(0,0)
    G.mx = 39
    q:onMouseMove(14,0)
    check("moving", KnoxQuickSlot.moving and KnoxQuickSlot.moving.moved)
    T.settings["hotbar.order"] = "Pocket,Back,Belt"
    G.frame(s)
    check("order changed without stamp", s.quickSlots[1] ~= q and not KnoxQuickSlot.moving and not q.parent)
    local old = s.quickSlots[1]
    HB.availableSlot[3] = slot("Pocket")
    G.frame(s)
    check("belt replaced in place", s.quickSlots[1].index == 3 and not old.parent)
    check("removed list releases owner", not luaHolds(KnoxQuickSlot.lists, old))
    local first = s.quickSlots[1]
    first:onMouseDown(0,0)
    G.mx = 55
    first:onMouseMove(16,0)
    s.quickSlots[2]:onMouseUp(0,0)
    G.frame(s)
    check("Alt reorders valid slots", s.quickSlots[2].index == 3 and not KnoxQuickSlot.moving)
    G.key, MOUSE.down[0] = nil, nil
    T.modules.hotbar = false
    G.frame(s)
    check("vanilla order when off", s.quickSlots[2].index == 2)
    local slots = HB.availableSlot
    HB.availableSlot = nil
    G.frame(s)
    check("bar rebuilding", #s.quickSlots == 0)
    HB.availableSlot, T.modules.hotbar = slots, true
    G.frame(s)
    check("restored", #s.quickSlots == 3)
    s:close()
end
reset()
do
    local s = G.start()
    G.frame(s)
    local q = s.quickSlots[1]
    local a = newItem(11)
    local pick = q:pickFn()
    pick(a)
    check("valid pick", G.attached == a and G.index == 1 and G.where == "BackKnife")
    G.attached, G.unseen = nil, a
    pick(a)
    check("now unseen", not G.attached)
    G.unseen, G.busy = nil, a
    pick(a)
    check("already pending", not G.attached)
    G.busy, a.carried = nil, false
    pick(a)
    check("left inventory", not G.attached)
    a.carried, G.equipped = true, a
    pick(a)
    check("already worn", not G.attached)
    G.equipped, a.blocked = nil, true
    pick(a)
    check("attachment no longer fits", not G.attached)
    a.blocked, HB.attachedItems[1] = nil, newItem(12)
    pick(a)
    check("slot now occupied", not G.attached)
    HB.attachedItems[1], HB.availableSlot[1] = nil, slot("Belt")
    pick(a)
    check("slot changed", not G.attached)
    G.frame(s)
    local old = q
    q = s.quickSlots[1]
    check("removed even if count stable", q ~= old)
    local live = q:pickFn()
    P.want(q, "quick", {a}, live, "above")
    P.sync(s)
    check("picker attached", P.instance and P.instance.owner == q)
    local picker = P.instance
    s.searchBox:focus()
    G.key, MOUSE.down[0] = Keyboard.KEY_LMENU, true
    q:onMouseDown(0,0)
    check("moving while closing", KnoxQuickSlot.moving ~= nil)
    T.frostOn = true
    T.frost(s,0,0,40,40,true)
    T.frost(q,0,0,40,40,true)
    T.frostOn = false
    check("display lists hold the open window", luaHolds(T, s))
    s:close()
    check("picker detached", not P.instance and not P.request and not P.dying[1] and not picker.parent)
    check("no move after close", not KnoxQuickSlot.moving)
    check("text focus released", not s.searchBox:isFocused())
    check("window released", not s.inUIManager and not s.dragLayer.inUIManager and not S.instance)
    check("no owner in cached draws or frost", not luaHolds(T, s) and not luaHolds(T, q))
    check("no owner in quick controls", not luaHolds(P, s) and not luaHolds(KnoxQuickSlot, s))
    check("screen released from class", not luaHolds(S, s))
    live(a)
    check("pick after close", not G.attached)
    G.key, MOUSE.down[0] = nil, nil
    local n = G.start()
    s:close()
    check("late close cannot remove new screen", S.instance == n and G.open)
    n:close()
end

reset()
do
    local s = G.start()
    G.frame(s)
    local q = s.quickSlots[2]
    local a, b, c = newItem(21), newItem(22), newItem(23)
    HB.attachedItems = {a, b}
    check("valid swap", q:canSwap(a, 1))
    G.busy = b
    check("busy target", not q:canSwap(a, 1))
    G.busy = nil
    check("wrong source", not q:canSwap(c, 1))
    local function swap(mp, mode)
        HB.availableSlot[1] = slot("Back")
        HB.attachedItems = {a, b}
        G.mp, G.queue, G.attached, G.last = mp, {}, nil, nil
        b.carried = true
        q:swapFrom(a,1)
        check("one native pair", #G.queue == 2 and G.queue[2].slotIndex == 2)
        G.queue[1]:perform()
        check("native detach", not HB.attachedItems[1] and G.last == G.queue[1])
        if mode == "occupied" then HB.attachedItems[1] = c end
        if mode == "belt" then HB.availableSlot[1].slotType = "Pocket" end
        if mode == "lost" then b.carried = false end
        G.queue[2]:perform()
        check("native attach", HB.attachedItems[2] == a and G.last == G.queue[2])
        if mode == "ok" then
            check("second item moves once", G.attached == b and G.index == 1 and G.synced == b)
        else
            check("no stale restore: " .. mode, not G.attached)
        end
    end
    for _,mp in ipairs({false,true}) do
        swap(mp, "ok")
        swap(mp, "occupied")
        swap(mp, "belt")
        swap(mp, "lost")
    end
    G.queue = nil
    s:close()
end

reset()
do
    local s = G.start()
    G.frame(s)
    local outside = {isInCharacterInventory = function() return false end, getContainingItem = function() end}
    local bag = {getWeightReduction = function() return 50 end}
    local inner = {isInCharacterInventory = function() return true end, getContainingItem = function() return bag end}
    local outsideItem = {weight = 5, getContainer = function() return outside end}
    local own = {weight = 2, getContainer = function() return inner end}
    G.equipped = bag
    KnoxDrag.entity = {items = {outsideItem}}
    KnoxDrag.extras = {{entity = {items = {own}}}}
    s.ownContainerUnderMouse = function() return inner end
    s.lootUnderMouse = function() return false end
    check("weight incoming with reduction", s:dragWeightDelta(PLAYER) == 2.5)
    check("weight leaving loot", s:lootWeightDelta(outside,PLAYER) == -5)
    s.ownContainerUnderMouse = function() end
    s.lootUnderMouse = function() return true end
    check("weight leaving character", s:dragWeightDelta(PLAYER) == -1)
    check("weight going to loot", s:lootWeightDelta(outside,PLAYER) == 2)
    s.lootUnderMouse = function() end
    check("weight on empty space", not s:dragWeightDelta(PLAYER) and not s:lootWeightDelta(outside,PLAYER))
    KnoxDrag.extras = {}
    KnoxDrag.cancel()
    s:close()
end

reset()
do
    local s = G.start()
    G.frame(s)
    local a = newItem(25)
    S.known, KnoxGridView.fresh = {[25]=true}, {[a]=true}
    local die = Events.OnPlayerDeath.list[1]
    local second = {isLocalPlayer = PLAYER.isLocalPlayer, getPlayerNum = function() return 1 end}
    die(second)
    check("other player's death", S.instance == s and KnoxGridView.fresh[a])
    G.dead = true
    die(PLAYER)
    check("player death", not S.instance and not S.known and not KnoxGridView.fresh[a])
    S.known, KnoxGridView.fresh = {[25]=true}, {[a]=true}
    die(PLAYER)
    check("death after closing", not S.known and not KnoxGridView.fresh[a])
    G.dead = false
    s = G.start()
    G.missing = true
    s:prerender()
    check("player removed while open", not S.instance and not G.open)
    G.missing = false
    s = G.start()
    G.frame(s)
    T.modules.inventory = false
    s:prerender()
    check("module disabled while open", not S.instance and not G.open)
    T.modules.inventory = true
    T.modules.hotbar = false
    HB:setVisible(true)
    s = G.start()
    check("vanilla hotbar hidden only during inventory", not HB:getIsVisible())
    s:close()
    check("vanilla hotbar back on close", HB:getIsVisible())
end

-- DEV: execute the entire module again before checking IDs and screen ownership.
reset()
local s = G.start()
s.searchBox:setText("abc")
G.frame(s)
G.frame(s)
G.previous, G.class, G.listCount = s, S, T.listCount
