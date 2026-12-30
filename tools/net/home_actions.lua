-- B42.23 MP return paths (author's audit, 2026-12-30). Run last so a
-- long queue can start in empty pockets with no existing worn items.
local G, H, N, Q, F = KnoxGrid, KnoxHome, KnoxNet, ISTimedActionQueue, KnoxFootprint
local function check(ok, why)
    assert(ok, why)
    verified = verified + 1
end
local function noop() end
local function yes() return true end
local function no() return false end
KnoxTheme.on, KnoxTheme.animOn, KnoxTheme.choice = yes, yes, no
KnoxTheme.switch = function(k) return k == "home" end
KnoxScreen, G.shapeOf, G.free, F.NEST_CAPACITY = nil, noop, no, 50
F.overrides = {["Base.Coat"] = {stack=4}, ["Base.Book"] = {stack=4}, ["Base.Bandage"] = {stack=8}}
F.stack = function(it) return (F.overrides[it:getFullType()] or {}).stack or 1 end
F.get = function() return 1, 1 end
F.isSmoke = no
ISBaseTimedAction.begin = function(a)
    a.action = {setActionAnim=noop, setTime=noop, stopTimedActionAnim=noop, setLoopedAction=noop,
        setWaitForFinished=noop, setAnimVariable=noop, setOverrideHandModelsObject=noop,
        isStarted=yes, getJobDelta=function() return .5 end}
end
local now, pending = 100000, {}
getTimestampMs = function() return now end
local function update()
    now = now + 1000
    G.onFrame()
    if homeTick then homeTick() end
end
for _, role in ipairs({"S", "A"}) do
    useWorld(role)
    local p = owner or player0
    p:setVehicle(nil)
    p:getWornItems():clear()
    local items = p:getInventory():getItems()
    while items:size() > 0 do p:getInventory():Remove(items:get(0)) end
end
local inv, pockets = owner:getInventory(), player0:getInventory()
local q = Q.getTimedActionQueue(owner)
G.fixedSize[inv] = {cols=8, rows=8}
startSession(0)
N.receivers[player0] = {birth=N.lastLife, id=100, ticket=N.lastSession, me={head=0}, items={head=0}}
N.applyMe({session=N.lastSession, life=N.lastLife, stream=100, last=true})
N.gridLoading = nil
sendClientCommand = function(p, module, command, args)
    assert(p == owner and module == N.MODULE and command == "items", "metadata")
    pending[#pending+1] = wireCommand(args)
end
local function flush()
    N.flush()
    useWorld("S")
    for _, args in ipairs(pending) do N.serverItems(player0, args) end
    pending = {}
    check(deliver() == 0, "private data exposed")
    useWorld("A")
end
local function transfer(item, src, dest)
    local a = ISInventoryTransferUtil.newInventoryTransferAction(owner, item, src, dest)
    Q.add(a)
    return a
end
local function native(deny)
    local a = q.queue[1]
    check(a.Type == "ISInventoryTransferAction" and a:isValid() and not a.dontAdd, "native step")
    a.transactionId = nativeTransaction(a, deny and "Reject" or "Done")
    useWorld("S")
    check(deliver() == (deny and 0 or 2), "native delivery")
    useWorld("A")
    if deny then a:stop() else a:perform() end
end
local function bag(id, kind, n, x)
    useWorld("S")
    local pack = spawn(pockets, "Bag", id)
    for i = 1, n or 1 do
        local it = spawn(pack:getInventory(), kind, id+i)
        if x then it:getModData().knox = {k="i"..id, x=x, y=0, r=0} end
    end
    sendAddItemToContainer(pockets, pack)
    check(deliver() == 1, "bag")
    useWorld("A")
    local c = inv:getItemWithID(id):getInventory()
    G.fixedSize[c] = {cols=8, rows=4}
    return c, pack:getInventory()
end

-- A book returns behind another member, after its pocket cell reached
-- the server. Both queued references must track B42's replacement.
do
    local c, server = bag(67000, "Book", 2, 5)
    local t = c:getItemWithID(67001)
    transfer(t, c, inv)
    local read = ISBaseTimedAction.new(ISReadABook, owner)
    read.item = t
    Q.add(read)
    ISCraftingUI.ReturnItemToOriginalContainer(owner, t)
    native()
    local fresh = inv:getItemWithID(67001)
    check(fresh ~= t and read.item == fresh and q.queue[2].item == fresh, "stale book")
    G.build(inv, owner)
    flush()
    read:perform()
    native()
    update()
    G.build(c, owner)
    flush()
    for _, entry in ipairs({c, server}) do
        local md = entry:getItemWithID(67001):getModData()
        check(md.knox.k == "i67000" and md.knox.x == 5 and not md.knoxH and not H.homes[fresh], "book stack")
    end
end

-- Keep the window closed. Delay the commands until after the transfer and
-- the next manual edit. A denial must not retry on reopening the inventory.
for index, deny in ipairs({true, false}) do
    local id = 67100 + 10 * index
    local c, server = bag(id, "Hammer", 1, 5)
    transfer(c:getItemWithID(id+1), c, inv)
    native()
    local it = inv:getItemWithID(id+1)
    update()
    check(q.queue[1] and q.queue[1].item == it, "one automatic return")
    native(deny)
    update()
    check(not H.homes[it] and not G.pending[it] and #q.queue == 0, "closed reservation")
    if not deny then G.writePlace({items={c:getItemWithID(id+1)}}, "i"..id, 7, 0, 0) end
    N.flush()
    pending[1], pending[#pending] = pending[#pending], pending[1]
    flush()
    local md = (deny and pockets or server):getItemWithID(id+1):getModData()
    check(not md.knoxP and not md.knoxH and (deny or md.knox.x == 7), "saved pending cell")
    G.build(inv, owner)
    G.build(c, owner)
    update()
    flush()
    check(#q.queue == 0 and not md.knoxP and (deny or md.knox.x == 7), "return after reopen")
end

-- B42 queues the optional return before Eat. The next pickup uses the
-- same inner bag on the ground, replaced by each server snapshot.
local function nested(a, deny)
    check(a == q.queue[1] and a:isValid() and a.Type == "KnoxNestedTransfer", "nested step")
    a:start()
    local received = request(a)
    local sq = player0:getCurrentSquare()
    if deny then player0:setCurrentSquare(far) end
    check(received.checked and execute(received) == (not deny), "nested verdict")
    if deny then player0:setCurrentSquare(sq) end
    check(deliver() == (deny and 0 or 2), "nested delivery")
    useWorld("A")
    if deny then a:stop() else a:perform() end
end
for n, mode in ipairs({"eaten", "left", "denied", "required", "callback", "cell"}) do
    local id = 67200 + n*10
    useWorld("S")
    local pack = spawn(ground, "Bag", id)
    local food = spawn(pack:getInventory(), "Snack", id+1)
    spawn(pack:getInventory(), "Nails", id+2)
    sendAddItemToContainer(ground, pack)
    sendAddItemToContainer(pockets, spawn(pockets, "Hammer", id+3))
    assert(deliver() == 2, "meal")
    useWorld("A")
    local c = ground:getItemWithID(id):getInventory()
    local old, pin = c:getItemWithID(id+1), c:getItemWithID(id+2)
    local take = transfer(old, c, inv)
    local eat = ISBaseTimedAction.new(ISEatFoodAction, owner)
    eat.item, eat.container, eat.eatAudio, eat.isValidStart = old, c, 0, yes
    Q.add(eat)
    if mode == "cell" then old:getModData().knoxP = {k="i"..id, x=2, y=0, r=0} end
    if mode == "required" then transfer(old, inv, c)
    else ISCraftingUI.ReturnItemToOriginalContainer(owner, old) end
    local back = q.queue[3]
    if mode == "callback" then back:setOnComplete(function() error("stale callback") end, old) end
    if mode == "cell" then check(back.request.places, "expected destination") end
    local tail = transfer(pin, c, inv)
    local extra = transfer(inv:getItemWithID(id+3), inv, cabinet)
    local canceled = 0
    tail.forceCancel = function() canceled = canceled + 1 end
    extra.forceCancel = tail.forceCancel
    nested(take)
    check(q.current == eat and eat.item ~= old and eat.item == back.item and eat.item == inv:getItemWithID(id+1),
        "stale meal")
    if mode ~= "left" and mode ~= "denied" then
        useWorld("S")
        pockets:Remove(food)
        sendRemoveItemFromContainer(pockets, food)
        assert(deliver() == 1, "consumption")
        useWorld("A")
    end
    eat:perform()
    if mode == "eaten" then
        check(back:isValid() and back.Type == "KnoxEmptyReturn" and not back.complete and not request(back),
            "missing optional return must stay local")
        back:perform()
    elseif mode == "required" or mode == "callback" or mode == "cell" then
        check(not back:isValid(), "missing required return")
        back:stop()
    else
        nested(back, mode == "denied")
    end
    if mode == "left" or mode == "eaten" then
        check(q.current == tail and tail:isValid() and tail.item ~= pin and tail.srcContainer ~= c
            and tail.item == ground:getItemWithID(id):getInventory():getItemWithID(id+2), "stale follow-up")
        nested(tail)
        check(q.current == extra, "ordinary transfer missing")
        native()
        check(cabinet:containsID(id+3) and inv:containsID(id+2) and pockets:containsID(id+2) and canceled == 0, "missing follow-up")
    else
        check(canceled == 2 and pockets:containsID(id+3) and not inv:containsID(id+2) and not pockets:containsID(id+2), "genuine stop")
    end
    check(#q.queue == 0 and pockets:containsID(id+1) == (mode == "denied"), "meal terminal state")
    update()
    flush()
end

-- A plain pickup without a chosen cell joins a stack. Keep that cell
-- after consuming its head, and do not send it back into a subsequently
-- acquired bag after clearing the character's in-memory cache.
do
    useWorld("S")
    local source = spawn(ground, "Bag", 67700)
    local taken = spawn(source:getInventory(), "Book", 67701)
    taken:getModData().knox = {k="i67700", x=4, y=1, r=0}
    local lead = spawn(pockets, "Book", 67702)
    lead:getModData().knox = {k="p", x=6, y=5, r=0}
    sendAddItemToContainer(pockets, lead)
    sendAddItemToContainer(ground, source)
    assert(deliver() == 2, "pocket stack")
    useWorld("A")
    local c = ground:getItemWithID(67700):getInventory()
    nested(transfer(c:getItemWithID(67701), c, inv))
    update()
    check(#G.build(inv, owner):cellAt(6,5).items == 2, "not joined")
    flush()
    transfer(ground:getItemWithID(67700), ground, inv)
    native()
    G.fixedSize[inv:getItemWithID(67700):getInventory()] = {cols=8, rows=4}
    H.releasePlayer(owner)
    H.poke()
    update()
    check(not q.queue[1] and taken:getModData().knox.k == "p", "false return after loading")
    useWorld("S")
    pockets:Remove(lead)
    sendRemoveItemFromContainer(pockets, lead)
    assert(deliver() == 1, "consume first")
    useWorld("A")
    check(G.build(inv, owner):cellAt(6,5).item == inv:getItemWithID(67701), "tail jumped")
end

-- The position can be entry 400, with clearing the old home in the
-- next command. Let two successful transfers overtake the latter.
do
    local a = bag(67600, "Hammer", 1, 1)
    local b, server = bag(67610, "Nails", 1, 2)
    transfer(a:getItemWithID(67601), a, inv)
    native()
    flush()
    local t = inv:getItemWithID(67601)
    check(t:getModData().knoxH.k == "i67600", "old origin")
    local filler = bag(68000, "Nails", N.MAX_ITEMS-1, 2)
    for i = 1, N.MAX_ITEMS-1 do N.itemChanged(filler:getItemWithID(68000+i), "knox") end
    KnoxDrag.moveTo(owner, {item=t, items={t}, w=1, h=1}, nil, G.build(b, owner, true), 6, 2, 0)
    local first = table.remove(pending, 1)
    check(first.list[N.MAX_ITEMS].k == "knoxP" and pending[1].list[1].k == "knoxH", "split command")
    useWorld("S")
    N.serverItems(player0, first)
    assert(deliver() == 0, "private split")
    useWorld("A")
    native()
    update()
    G.build(b, owner)
    N.flush()
    local live = b:getItemWithID(67601)
    check(not live:getModData().knoxH and live:getModData().knox.x == 6, "stale home after delivery")
    transfer(live, b, inv)
    native()
    update()
    check(q.current and q.current.item == inv:getItemWithID(67601) and q.current.destContainer == b
        and q.current.item:getModData().knoxP.x == 6, "wrong origin on repeated pickup")
    flush()
    native()
    update()
    G.build(b, owner)
    flush()
    local md = server:getItemWithID(67601):getModData()
    check(not md.knoxH and not md.knoxP and md.knox.x == 6 and md.knox.k == "i67610", "final saved origin")
end

-- An editor permits clean coats to stack. The selected tail has a
-- stale individual cell. The bag has no other free cell.
for n, repeatWear in ipairs({false, true}) do
    local id = 67400 + n*10
    local c, server = bag(id, "Coat", 2, 0)
    G.fixedSize[c] = {cols=1, rows=1}
    local jacket = ItemBodyLocation.JACKET
    useWorld("S")
    local old = spawn(pockets, "Coat", id+3)
    player0:getWornItems():setItem(jacket, old)
    sendAddItemToContainer(pockets, old)
    assert(deliver() == 1, "old coat")
    useWorld("A")
    local before, chosen = inv:getItemWithID(id+3), c:getItemWithID(id+2)
    chosen:getModData().knox.x = 6
    owner:getWornItems():setItem(jacket, before)
    transfer(chosen, c, inv)
    local wear = ISWearClothing:new(owner, chosen)
    Q.add(wear)
    if repeatWear then Q.add(ISWearClothing:new(owner, before)) end
    native()
    local fresh = inv:getItemWithID(id+2)
    local seen, replaced = nil, KnoxEquip.replacedBy
    KnoxEquip.replacedBy = function(p, it, flag) seen = it return replaced(p, it, flag) end
    wear:start()
    KnoxEquip.replacedBy = replaced
    check(seen == fresh and fresh ~= chosen and wear.item == fresh, "stale selection at start")
    local function equip(a)
        local remote = request(a)
        check(remote:isValid() and execute(remote), "wear action")
        useWorld("A")
        owner:getWornItems():setItem(jacket, a.item)
        a:perform()
    end
    equip(wear)
    check(fresh:getModData().knoxH.x == 0, "selected tail origin")
    if repeatWear then
        check(#q.queue == 1 and q.current.item == before, "queued stale second return")
        equip(q.current)
    end
    update()
    local displaced = repeatWear and fresh or before
    check(q.current and q.current.item == displaced and displaced:getModData().knoxP.x == 0, "coat queue")
    flush()
    native()
    update()
    G.build(c, owner)
    flush()
    local md = server:getItemWithID(displaced:getID()):getModData()
    check(not md.knoxH and not md.knoxP and md.knox.x == 0 and not q.queue[1], "coat saved")
    if not repeatWear then H.forget(fresh) end
end

-- B42 executes the recipe on the server. Supply the actual replacement
-- packets on either side of perform; do not claim a late or ambiguous one.
ISInventoryPage.dirtyUI, showDebugInfoInChat = noop, noop
getScriptManager = function() return {FindItem=function() return {getStaticModel=noop} end} end
for i, mode in ipairs({"success", "late", "replaced"}) do
    local id = 67500 + i*10
    useWorld("S")
    local dirty = spawn(pockets, "BandageDirty", id)
    sendAddItemToContainer(pockets, dirty)
    if i == 1 then
        local first = spawn(pockets, "Bandage", 67501)
        first:getModData().knoxS = "clean"
        sendAddItemToContainer(pockets, first)
    end
    deliver()
    useWorld("A")
    local t = inv:getItemWithID(id)
    local a = ISBaseTimedAction.new(ISHandcraftAction, owner)
    local function name() return "CleanBandage" end
    a.craftRecipe, a.eatPercentage = {getName=name, getTranslationName=name}, 0
    local inputs = {get=function() return t end, size=function() return 1 end}
    HandcraftLogic = {new=function() return {setContainers=noop, setRecipe=noop, setTargetVariableInputRatio=noop,
        getModelHandOne=noop, getModelHandTwo=noop, getRecipeData=function()
            return {getAllInputItems=function() return inputs end} end} end}
    Q.add(a)
    a:start()
    if mode == "late" then a:perform() end
    useWorld("S")
    pockets:Remove(dirty)
    sendRemoveItemFromContainer(pockets, dirty)
    if mode == "replaced" then sendAddItemToContainer(pockets, spawn(pockets, "BandageDirty", id)) end
    local clean = spawn(pockets, "Bandage", id+1)
    sendAddItemToContainer(pockets, clean)
    deliver()
    useWorld("A")
    if mode ~= "late" then a:perform() end
    update()
    flush()
    local expected = mode == "success" and "clean" or nil
    check(clean:getModData().knoxS == expected and inv:getItemWithID(id+1):getModData().knoxS == expected,
        "wash "..mode)
end

-- Same-square leftovers remain subject to the game's movement check.
for _, disable in ipairs({true, false}) do
    useWorld("S")
    local id = disable and 67800 or 67801
    sendAddItemToContainer(pockets, spawn(pockets, "Snack", id))
    assert(deliver() == 1, "surface food")
    useWorld("A")
    local sq, it = owner:getCurrentSquare(), inv:getItemWithID(id)
    local world = IsoWorldInventoryObject.new(getCell())
    world:setSquare(sq)
    it:setWorldItem(world)
    local eat = ISBaseTimedAction.new(ISEatFoodAction, owner)
    eat.item, eat.container, eat.eatAudio = it, inv, 0
    Q.add(eat)
    ISCraftingUI.ReturnItemToOriginalContainer(owner, it)
    it:setWorldItem(nil)
    eat:perform()
    local switch = KnoxTheme.switch
    if disable then KnoxTheme.switch = no end
    q.current:perform()
    KnoxTheme.switch = switch
    if disable then
        check(not q.current, "disabled world return")
    else
        local place = q.current
        check(place and place:isValid() and place.sq == sq, "same square")
        owner:setCurrentSquare(far)
        check(not place:isValid(), "placed from afar")
        owner:setCurrentSquare(sq)
        place:stop()
    end
end

-- Take a stack and then the bag without once opening the inventory.
-- The old world address must not turn into a personal home after loading.
for _,role in ipairs({"S", "A"}) do
    useWorld(role)
    local c = owner and inv or pockets
    local items = c:getItems()
    while items:size() > 0 do c:Remove(items:get(0)) end
end
H.releasePlayer(owner)
F.overrides["Base.Nails"] = {stack=10}
for i, pause in ipairs({false, true}) do
    local id = 67900 + 10 * i
    useWorld("S")
    local pack = spawn(ground, "Bag", id)
    for j = 1, 2 do
        local md = spawn(pack:getInventory(), "Nails", id+j):getModData()
        md.knox, md.knoxS = {k="i"..id, x=4, y=1, r=0}, "old"..id
    end
    sendAddItemToContainer(ground, pack)
    assert(deliver() == 1, "world bag")
    useWorld("A")
    local c = ground:getItemWithID(id):getInventory()
    local first = transfer(c:getItemWithID(id+1), c, inv)
    transfer(c:getItemWithID(id+2), c, inv)
    nested(first)
    check(#first.request.ids == 2, "one stack")
    if pause then update() end
    transfer(ground:getItemWithID(id), ground, inv)
    native()
    G.fixedSize[inv:getItemWithID(id):getInventory()] = {cols=8, rows=4}
    update()
    check(not q.queue[1], "reclaimed after taking bag")
    flush()
    H.releasePlayer(owner)
    H.poke()
    update()
    local a, b = pockets:getItemWithID(id+1):getModData(), pockets:getItemWithID(id+2):getModData()
    check(not q.queue[1] and not a.knoxH and not b.knoxH and a.knox.k == "p" and b.knox.k == "p"
        and a.knox.x == b.knox.x and a.knox.y == b.knox.y, "reclaimed after loading")
end
