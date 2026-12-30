-- KnoxNet outside the game (tools/net/test.ps1): a server and two clients on stand-ins.
-- The "network" copies tables as the game's does; the server's syncItemModData wipes
-- and fills the modData of the same thing on the clients, as SyncItemModDataPacket does.

local N = KnoxNet
local F = KnoxFootprint
local pass, fail = 0, 0
local function check(name, ok, detail)
    if ok then pass = pass + 1 else fail = fail + 1; print("FAIL " .. name .. (detail ~= nil and (" : " .. tostring(detail)) or "")) end
end

check("only finite saved coordinates", N.FIELDS.knox({k = "p", x = 0, y = 0/0}) == nil
    and N.FIELDS.knox({k = "p", x = math.huge, y = 0}) == nil)
local function copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = copy(x) end
    return t
end

-- stand-ins: things, containers, squares, players ------------------------------------
local function list(t)
    local l = {t = t}
    function l:size() return #self.t end
    function l:get(i) return self.t[i + 1] end
    return l
end

-- one world per side (the server's and each client's), the same ids
local function world()
    local w = {items = {}, squares = {}}
    function w:container(kind, sq)
        local c = {items = {}, kind = kind, sq = sq}
        function c:getItems() return list(self.items) end
        function c:getType() return self.kind end
        function c:getContainingItem() return self.holder end
        function c:getOutermostContainer()
            local cc = self
            while cc.holder and cc.holder.container do cc = cc.holder.container end
            return cc
        end
        function c:getSourceGrid() return self.sq end
        function c:getParent() return nil end
        function c:getVehiclePart() return nil end
        function c:getItemWithIDRecursiv(id)
            for _, it in ipairs(self.items) do
                if it.id == id then return it end
                if it.inv then
                    local x = it.inv:getItemWithIDRecursiv(id)
                    if x then return x end
                end
            end
            return nil
        end
        function c:add(it) table.insert(self.items, it) it.container = self return it end
        return c
    end
    function w:item(id, bag)
        local it = {id = id, md = {}}
        function it:getID() return self.id end
        function it:getModData() return self.md end
        function it:getContainer() return self.container end
        function it:getWorldItem() return nil end
        if bag then
            it.inv = w:container("bag", nil)
            it.inv.holder = it
            function it:getInventory() return self.inv end
        end
        w.items[id] = it
        return it
    end
    function w:square(x, y, z)
        local sq = {x = x, y = y, z = z, objects = {}}
        function sq:getX() return self.x end
        function sq:getY() return self.y end
        function sq:getZ() return self.z end
        function sq:getObjects() return list(self.objects) end
        function sq:getDeadBodys() return list({}) end
        function sq:getWorldObjects() return list({}) end
        function sq:getVehicleContainer() return nil end
        w.squares[x .. "," .. y .. "," .. z] = sq
        return sq
    end
    function w:shelf(sq)
        local c = w:container("shelves", sq)
        local obj = {c = c}
        function obj:getContainerCount() return 1 end
        function obj:getContainerByIndex(i) return self.c end
        table.insert(sq.objects, obj)
        return c
    end
    function w:player(name, x, y)
        local p = {kind = "IsoPlayer", name = name, x = x, y = y, z = 0, inv = w:container("none", nil)}
        function p:getInventory() return self.inv end
        function p:getX() return self.x end
        function p:getY() return self.y end
        function p:getZ() return self.z end
        function p:getUsername() return self.name end
        function p:isDead() return self.dead == true end
        function p:getDescriptor()
            if self.noDescriptor then return nil end
            return {getForename = function() return self.first or "Jo" end, getSurname = function() return self.last or self.name end}
        end
        return p
    end
    return w
end

-- the same world built three times: the server's and two clients'
local function build()
    local w = world()
    local sq = w:square(10, 10, 0)
    local shelf = w:shelf(sq)
    for id = 1, 5 do shelf:add(w:item(id)) end
    local bag = shelf:add(w:item(50, true))
    bag.inv:add(w:item(51))
    local a, b = w:player("anna", 11, 10), w:player("boris", 12, 11)
    a.inv:add(w:item(100))
    return w, a, b, shelf
end

local S, sA, sB = build()           -- the server's
local A, aA = build()               -- client A (anna)
local B, _, bB = build()            -- client B (boris)

-- the game's functions, per side --------------------------------------------------------
local side = "server"
local sent = {}          -- client -> server commands waiting
local toClient = {}      -- server -> client commands waiting: {who, module, command, args}

isClient = function() return side ~= "server" end
isServer = function() return side == "server" end
getSpecificPlayer = function() return side == "A" and aA or bB end
sendClientCommand = function(player, module, command, args)
    table.insert(sent, {who = side, module = module, command = command, args = copy(args)})
end
sendServerCommand = function(player, module, command, args)
    if args == nil then
        -- Broadcast to both clients, following a server preset change.
        table.insert(toClient, {who = "A", module = player, command = module, args = copy(command)})
        table.insert(toClient, {who = "B", module = player, command = module, args = copy(command)})
        return
    end
    table.insert(toClient, {who = player == sA and "A" or "B", module = module, command = command, args = copy(args)})
end
getCell = function()
    return {getGridSquare = function(_, x, y, z) return S.squares[x .. "," .. y .. "," .. z] end}
end
local synced = {}
syncItemModData = function(player, item)
    table.insert(synced, item.id)
    -- the players near: both clients get the thing's modData as the server has it
    for _, w in ipairs({A, B}) do
        local it = w.items[item.id]
        if it then
            for k in pairs(it.md) do it.md[k] = nil end      -- (the packet wipes first)
            for k, v in pairs(copy(item.md)) do it.md[k] = v end
        end
    end
end
local stores = {}
ModData = {getOrCreate = function(name) stores[name] = stores[name] or {} return stores[name] end}
local files = {}
getFileReader = function(name)
    local text = files[name]
    if not text then return nil end
    local lines, i = {}, 0
    for l in string.gmatch(text, "[^\n]+") do table.insert(lines, l) end
    return {readLine = function() i = i + 1 return lines[i] end, close = function() end}
end
getFileWriter = function(name)
    local buf = {}
    return {write = function(_, s) table.insert(buf, s) end, close = function() files[name] = table.concat(buf) end}
end

--- Deliver what is waiting, as the network would (the server runs the clients' commands).
local function deliver()
    local s = sent
    sent = {}
    side = "server"
    for _, c in ipairs(s) do
        local player = c.who == "A" and sA or sB
        N.onClientCommand(c.module, c.command, player, c.args)
    end
    local t = toClient
    toClient = {}
    for _, c in ipairs(t) do
        side = c.who
        N.onServerCommand(c.module, c.command, c.args)
    end
end

-- 1. a place the player picks goes to the server and to the other player -------------------
side = "A"
local itA = A.items[3]
itA.md.knox = {k = "w10,10,0,shelves", x = 4, y = 1, r = 0}
N.itemChanged(itA, "knox")
N.flush()
deliver()
check("place: on the server", S.items[3].md.knox and S.items[3].md.knox.x == 4, S.items[3].md.knox and S.items[3].md.knox.x)
check("place: at the other player", B.items[3].md.knox and B.items[3].md.knox.x == 4)
check("place: one sync for one thing", #synced == 1 and synced[1] == 3, #synced)

-- 2. the place a thing is dropped at is on the server before it is moved -------------------
synced = {}
side = "A"
local own = A.items[100]
own.md.knoxP = {k = "w10,10,0,shelves", x = 0, y = 2, r = 1}
N.itemChanged(own, "knoxP")         -- (sent at once: no flush called)
check("pending: sent without waiting for the tick", #sent == 1, #sent)
deliver()
check("pending: on the server's thing in the pockets", S.items[100].md.knoxP and S.items[100].md.knoxP.r == 1)
check("a private placement is not echoed to neighbours", #synced == 0 and not B.items[100].md.knoxP)

-- A remote character does not have our inventory tree. On B42.23 broadcasting
-- a carried bag's contents throws in SyncItemModDataPacket on every neighbour.
do
    local serverBag, bag = sA.inv:add(S:item(110, true)), aA.inv:add(A:item(110, true))
    local count = 178
    side, synced = "A", {}
    for i = 1, count do
        serverBag.inv:add(S:item(9500 + i))
        local item = bag.inv:add(A:item(9500 + i))
        item.md.knox = {k = "i110", x = i % 4, y = math.floor(i / 4), r = 0}
        N.itemChanged(item, "knox", true)
    end
    N.flush()
    deliver()
    check("carried bag has no world packets", #synced == 0)
    check("server retains all private placements", S.items[9501].md.knox.k == "i110"
        and S.items[9500 + count].md.knox.y == math.floor(count / 4))
end

-- A delayed packet can still find the item in the next shelf. Only the
-- current container's confirmed cell should survive on both clients.
do
    local oldInstance = instanceof
    instanceof = function(o, name) return o.kind == name end
    local function shelf(w, x)
        local sq = w:square(x, 13, 0)
        local c = w:shelf(sq)
        local parent = {getSquare = function() return sq end}
        function c:getParent() return parent end
        return c
    end
    for _, w in ipairs({S, A, B}) do shelf(w, 10):add(w:item(83010)) end
    side, sent = "A", {}
    local it = A.items[83010]
    local first = KnoxGrid.containerKey(it.container)
    KnoxGrid.writePlace({items = {it}}, first, 1, 1, 0, true)
    N.flush()
    for _, w in ipairs({S, A, B}) do
        local c = w.items[83010]:getContainer()
        shelf(w, 11):add(table.remove(c.items))
    end
    side = "B"
    local current = KnoxGrid.containerKey(B.items[83010].container)
    KnoxGrid.writePlace({items = {B.items[83010]}}, current, 6, 3, 1)
    N.flush()
    side = "server"
    local server = S.items[83010]
    check("new shelf accepts the requested cell", N.serverItems(sB, sent[2].args) == 1 and server.md.knox.x == 6)
    check("old shelf cannot overwrite its neighbour", N.serverItems(sA, sent[1].args) == 0
        and server.md.knox.k == current and it.md.knox.x == 6 and B.items[83010].md.knox.x == 6)
    local car = server.container:getParent()
    car.kind = "BaseVehicle"
    function car:getSqlId() return 55 end
    function car:getMechanicalID() return 42 end
    function car:getKeyId() return 29436020 end
    server.md.knox.k = "mk29436020,shelves"
    check("MP vehicle key on server, SQL key in solo", KnoxGrid.containerKey(server.container) == "v55,shelves"
        and N.serverItems(sA, sent[1].args) == 0 and server.md.knox.k == "mk29436020,shelves")
    sent[1].args.list[1].k = "knoxP"
    check("pending cell belongs to the destination", N.serverItems(sA, sent[1].args) == 1 and server.md.knoxP.k == first)
    instanceof, sent = oldInstance, {}
end

-- Both clients confirm an arrival. The observer's late automatic update
-- must not win over a subsequent manual move, even with an unrelated gap.
do
    local receivers, dst = N.receivers, "w10,10,0,shelves"
    N.receivers = {}
    for _, w in ipairs({S, A, B}) do w.items[5].md.knoxP = {k = dst, x = 0, y = 0, r = 0} end
    local function layout(w, x, auto)
        side, sent = w == A and "A" or "B", {}
        KnoxGrid.writePlace({items = {w.items[5]}}, dst, x, 0, 0, auto)
        N.flush()
        return sent[1].args
    end
    local function send(p, seq, args)
        side = "server"
        args.seq, args.life = seq, 1700000000000
        return N.serverItems(p, args)
    end
    local first, late = layout(A, 0, true), layout(B, 0, true)
    local md = S.items[5].md
    check("first shared acknowledgement", send(sA, 1, first) == 1 and not md.knoxP)
    check("manual move after arrival", send(sA, 2, layout(A, 4)) == 1 and md.knox.x == 4)
    check("other player's late auto cannot replace manual cell", send(sB, 1, late) == 0
        and md.knox.x == 4 and A.items[5].md.knox.x == 4 and B.items[5].md.knox.x == 4)
    check("gap in another player's stream is not a request", send(sB, 3, late) == 0 and md.knox.x == 4)
    send(sB, 2, {list = {}})
    local wanted = {k = dst, x = 6, y = 1, r = 1}
    send(sA, 3, {list = {{id = 5, k = "knoxP", v = wanted, x = 10, y = 10, z = 0}}})
    check("late automatic clear cannot cancel a new drop", send(sB, 4, late) == 0 and md.knoxP.x == 6 and md.knox.x == 4)
    check("a confirmed fallback cell may differ from the request", send(sB, 5, layout(B, 3, true)) == 1
        and not md.knoxP and md.knox.x == 3)
    for _, w in ipairs({S, A, B}) do w.items[5].md = {} end
    N.receivers, sent = receivers, {}
end

-- 3. a place found by the grid: the first look of anyone wins ---------------------------------
synced = {}
-- (both clients share one KnoxNet here: each sends its own queue before the other writes)
side = "A"
A.items[1].md.knox = {k = "w10,10,0,shelves", x = 0, y = 0, r = 0}
N.itemChanged(A.items[1], "knox", true)
N.flush()
side = "B"
B.items[1].md.knox = {k = "w10,10,0,shelves", x = 6, y = 3, r = 0}
N.itemChanged(B.items[1], "knox", true)
N.flush()
deliver()
check("auto: the first one kept", S.items[1].md.knox.x == 0, S.items[1].md.knox.x)
check("auto: the second client gets the first one's", B.items[1].md.knox.x == 0, B.items[1].md.knox.x)
-- ...but a place the player picks always goes
side = "B"
B.items[1].md.knox = {k = "w10,10,0,shelves", x = 7, y = 3, r = 0}
N.itemChanged(B.items[1], "knox")
N.flush()
deliver()
check("auto: the player's own place over it", S.items[1].md.knox.x == 7 and A.items[1].md.knox.x == 7, S.items[1].md.knox.x)
-- the player's place and then the grid's for the same thing in one tick: the player's goes as the player's
side = "A"
A.items[2].md.knox = {k = "w10,10,0,shelves", x = 1, y = 1, r = 0}
N.itemChanged(A.items[2], "knox")
N.itemChanged(A.items[2], "knox", true)
check("auto: a pick stays a pick in the queue", N.out["2|knox"] and N.out["2|knox"].a == nil)
N.flush()
deliver()

-- 4. what the server refuses -----------------------------------------------------------------
side = "server"
local before = S.items[4].md.knox
N.serverItems(sA, {list = {
    {id = 4, k = "knox", v = {k = "w", x = 9999, y = 0}, x = 10, y = 10, z = 0},       -- off any grid
    {id = 4, k = "knoxLock", v = true, x = 10, y = 10, z = 0},                          -- not a field it takes
    {id = 5, k = "knox", v = "garbage", x = 10, y = 10, z = 0},
}})
check("refused: a place off any grid", S.items[4].md.knox == before)
check("refused: a field it doesn't take", S.items[4].md.knoxLock == nil)
check("refused: not a place", S.items[5].md.knox == nil)
-- too far away: boris standing 40 squares off
sB.x = 52
N.serverItems(sB, {list = {{id = 5, k = "knoxS", v = "far", x = 10, y = 10, z = 0}}})
check("refused: out of reach", S.items[5].md.knoxS == nil)
sB.x = 12
-- another player's pockets are not "p"
N.serverItems(sB, {list = {{id = 100, k = "knoxS", v = "theirs", p = 1}}})
check("refused: another player's thing as one's own", S.items[100].md.knoxS == nil)
-- taken away
N.serverItems(sA, {list = {{id = 3, k = "knox", v = "-", x = 10, y = 10, z = 0}}})
check("taken away: '-'", S.items[3].md.knox == nil)

-- 5. a thing in a bag on the shelf -----------------------------------------------------------
do
    local sq = A:square(11, 12, 0)
    local dropped = A:item(8004, true)
    local world = {getSquare = function() return sq end}
    function dropped:getWorldItem() return world end
    local case = dropped.inv:add(A:item(8005, true))
    local it = case.inv:add(A:item(8006))
    local ref = N.refOf(it, aA)
    check("dropped bag without a UI floor", ref and ref.x == 11 and ref.y == 12 and ref.z == 0)
    local floor = A:container("floor", nil)
    floor:add(dropped)
    ref = N.refOf(it, aA)
    check("same dropped bag with UI floor", ref and ref.x == 11 and ref.y == 12 and ref.z == 0)
    check("no temporary floor address for loose items", not N.refOf(dropped, aA))
    sA.dead = true
    check("a dead sender cannot change the layout", N.serverItems(sA, {list = {
        {id = 3, k = "knoxS", v = "late", x = 10, y = 10, z = 0}}}) == 0)
    sA.dead = false
end
side = "A"
A.items[51].md.knoxS = "s1"
N.itemChanged(A.items[51], "knoxS")
N.flush()
deliver()
check("in a bag on the shelf: found by the server", S.items[51].md.knoxS == "s1")
check("in a bag on the shelf: sent by the shelf's square", B.items[51].md.knoxS == "s1")
-- a bag's layout
side = "A"
A.items[50].md.knoxT = {main = {cols = 4, e = {{t = "Base.Nails", x = 0, y = 0, r = 0, w = 1, h = 1, c = "mat"}}}}
N.itemChanged(A.items[50], "knoxT")
N.flush()
deliver()
local tpl = S.items[50].md.knoxT
check("layout: kept by the server", tpl and tpl.main and tpl.main.cols == 4 and #tpl.main.e == 1)

-- A grid without a bottom may have more than 400 entries or rows.
do
    local deep = {cols = 4, e = {}}
    for i = 1, 2004 do
        deep.e[i] = {t = "Base.Nails", x = (i - 1) % 4, y = math.floor((i - 1) / 4), w = 1, h = 1, r = 0}
    end
    side = "A"
    A.items[50].md.knoxT = {main = deep}
    N.itemChanged(A.items[50], "knoxT")
    N.flush()
    N.setPocketsLayout(deep)
    N.flushMe()
    deliver()
    local bag, profile = B.items[50].md.knoxT.main, N.storeOf(sA)
    check("layout: no clipped bag or pocket after 400 entries", #bag.e == 2004 and #profile.layout.e == 2004)
    check("layout: deep rows retained", bag.e[2004] and bag.e[2004].y == 500)
    local target = N.accept("knoxP", {k = "i50", x = 1, y = 500})
    check("layout: keep the actual drop row too", target and target.y == 500)
    check("layout: reject non-integral and extreme rows", not N.accept("knox", {k = "p", x = 0, y = 1.5})
        and not N.accept("knoxP", {k = "i50", x = 0, y = 99999999}))

    -- One unusually long item type/texture pair, repeated until the
    -- native command would be too big even without any other fields.
    local huge, row = {cols = 4, e = {}}, {t = string.rep("X", 120), tex = string.rep("t", 240), x = 1, y = 0, w = 1, h = 1}
    for i = 1, 4000 do huge.e[i] = row end
    local before = profile.layout
    N.serverMe(sA, {layout = huge})
    check("layout: oversized input leaves pocket record intact", profile.layout == before)
    local original = S.items[50].md.knoxT
    local cmd = {id = 50, k = "knoxT", v = {main = huge}, x = 10, y = 10, z = 0}
    check("layout: oversized input cannot corrupt a saved bag", N.serverItems(sA, {list = {cmd}}) == 0 and S.items[50].md.knoxT == original)
    side = "A"
    N.setPocketsLayout(huge)
    N.flushMe()
    check("layout: reject before sending or changing the client", #sent == 0 and N.pocketsLayout() == deep)
    sent = {}
    N.setPocketsLayout(nil)
    N.flushMe()
    deliver()
    check("layout: explicit reset is still possible", not profile.layout)
end

-- 6. the character's own data ---------------------------------------------------------------
side = "A"
N.ready = false
for id = 1, 4500 do N.me.known[id] = nil end
local fake = {}
for id = 1, 4500 do
    fake.id = id
    N.setKnown({getID = function() return id end})
end
N.ready = true
N.setSeen("w10,10,0,shelves", true)
N.setLocked(A.items[2], true)
N.flushMe()
check("own: sent in parts", #sent == 3, #sent)
deliver()
local s = N.storeOf(sA)
local n = 0
for _ in pairs(s.known) do n = n + 1 end
check("own: the server knows what the character knows", n == 4500, n)
check("own: searched kept", s.seen["w10,10,0,shelves"] == true)
check("own: lock kept", s.locks[2] == true)
check("own: per character", N.storeOf(sB).locks[2] == nil)
-- a new game on that server: the data comes back in parts, then it is ready
N.me = {known = {}, seen = {}, locks = {}}
N.ready = false
side = "A"
sendClientCommand(aA, "Knox", "hello", {})
deliver()
local back = 0
for _ in pairs(N.me.known) do back = back + 1 end
check("hello: everything back", back == 4500 and N.me.seen["w10,10,0,shelves"] and N.me.locks[2], back)
check("hello: ready after the last part", N.ready == true)
check("hello: the server's sizes by default", N.scale == 100, N.scale)
-- unlock, unsee
N.setLocked(A.items[2], false)
N.setSeen("w10,10,0,shelves", false)
N.flushMe()
deliver()
check("own: unlocked", N.storeOf(sA).locks[2] == nil)
check("own: unsearched", N.storeOf(sA).seen["w10,10,0,shelves"] == nil)

-- 7. the server's sizes --------------------------------------------------------------------
files["knox_server.txt"] = "# x\ngrid.scale = 150\n"
files["knox_overrides.txt"] = "# notes\nshow_ids = yes\nBase.Katana = 1x5\n"
local got
KnoxFootprint = {useOverrides = function(lines) got = lines end}
side = "B"
sendClientCommand(bB, "Knox", "hello", {})
deliver()
check("config: the server's scale", N.scale == 150, N.scale)
check("config: its overrides, without comments or show_ids", got and #got == 1 and got[1] == "Base.Katana = 1x5", got and #got)
files["knox_server.txt"] = nil
side = "server"
N.serverConfig()
check("config: a template written for the server's admin", files["knox_server.txt"] ~= nil)
check("config: the template has the music lines", files["knox_server.txt"] and string.find(files["knox_server.txt"], "music.max_mb = 15", 1, true) ~= nil)
local m = N.serverMusic()
check("music: the template's values", m.share == 1 and m.files == 1 and m.max_mb == 15 and m.rate_kb == 128 and m.total_kb == 512 and m.cache_mb == 64)
files["knox_server.txt"] = "grid.scale = 100\nmusic.share = 0\nmusic.max_mb = 999\nmusic.rate_kb = 64\nmusic.cache_mb = 8\n"
m = N.serverMusic()
check("music: set, out of bounds kept at the default", m.share == 0 and m.max_mb == 15 and m.rate_kb == 64, m.max_mb)
check("music: the cache holds a file of the largest", m.cache_mb >= 21, m.cache_mb)
files["knox_server.txt"] = nil
check("music: no file, the defaults", N.serverMusic().share == 1)

-- 7b. a stack id tried and put back in one tick (KnoxActions.grab's dry run): the server
-- gets the one put back, not the one tried ----------------------------------------------------
side = "server"
S.items[5].md.knoxS = "s1"
A.items[5].md.knoxS = "s1"
side = "A"
sent = {}
N.out, N.outOrder = {}, {}
A.items[5].md.knoxS = "s9"
N.itemChanged(A.items[5], "knoxS", true)    -- (placeIn: joined a stack on a grid of its own)
A.items[5].md.knoxS = "s1"
N.itemChanged(A.items[5], "knoxS", true)    -- (put back, and told)
check("stack put back: one entry waiting", #N.outOrder == 1, #N.outOrder)
N.flush()
deliver()
check("stack put back: the server keeps the old one", S.items[5].md.knoxS == "s1", S.items[5].md.knoxS)
check("stack put back: the other player too", B.items[5].md.knoxS ~= "s9", B.items[5].md.knoxS)
-- none before the try: none after
side = "A"
A.items[4].md.knoxS = "s9"
N.itemChanged(A.items[4], "knoxS", true)
A.items[4].md.knoxS = nil
N.itemChanged(A.items[4], "knoxS", true)
N.flush()
deliver()
check("stack put back to none: none on the server", S.items[4].md.knoxS == nil, S.items[4].md.knoxS)

-- A grid drop must enqueue the whole stack before the first transfer, even
-- when it straddles the native per-command limit. An automatic confirmation
-- must not replace the originally requested cell with a stale one.
do
    side, sent = "A", {}
    local tile = {items = {}}
    for i = 1, N.MAX_ITEMS + 1 do
        tile.items[i] = aA.inv:add(A:item(6000 + i))
        sA.inv:add(S:item(6000 + i))
    end
    KnoxGrid.writePending(tile, "bag", 4, 2, 1)
    check("two commands for a pending stack", #sent == 2 and #sent[1].args.list == N.MAX_ITEMS and #sent[2].args.list == 1, #sent)
    deliver()
    check("first and last cells already on server", S.items[6001].md.knoxP.x == 4 and S.items[6000 + #tile.items].md.knoxP.y == 2)
    S.items[6001].md.knox = {k = "bag", x = 1, y = 0, r = 0}
    side = "A"
    KnoxGrid.writePlace(tile, "bag", 4, 2, 1, true)
    N.flush()
    check("batched confirmations", #sent == 3, #sent)
    deliver()
    local md = S.items[6001].md
    check("confirmation of a requested cell beats a previous placement", not md.knoxP and md.knox.x == 4 and md.knox.r == 1)
end

-- Several edits before the next tick, then the first welcome arriving late.
do
    side = "A"
    N.me = {known = {}, seen = {}, locks = {}}
    N.ready = true
    local key, item = "w10,10,0,shelves", A.items[2]
    N.setLocked(item, true)
    N.setSeen(key, true)
    N.flushMe()
    deliver()
    side = "A"
    N.setLocked(item, false)
    N.setLocked(item, true)
    N.setSeen(key, false)
    N.setSeen(key, true)
    N.flushMe()
    check("one final state per lock and search", #sent == 1 and not sent[1].args.unseen and not sent[1].args.unlock)
    deliver()
    check("double toggle keeps the lock and search on the server", s.locks[2] and s.seen[key])
    side = "A"
    N.ready = false
    N.setLocked(item, false)
    N.setSeen(key, false)
    N.setActiveKey("i18")
    N.order()[1] = "i18"
    N.orderChanged()
    N.setPocketsLayout(nil)
    N.flushMe()
    N.applyMe({locks = {2}, seen = {key}, active = "i12", order = {"i12"}, layout = {cols = 4, e = {}}, last = true})
    check("late welcome respects lock and search edits", not N.isLocked(item) and not N.isSeen(key))
    check("late welcome respects bag and layout edits", N.activeKey() == "i18" and N.order()[1] == "i18" and not N.pocketsLayout())
    deliver()
    check("late welcome changes commit on server", not s.locks[2] and not s.seen[key] and s.active == "i18" and s.order[1] == "i18")
    local ok = pcall(N.applyMe, {known = {"bad", 901}, locks = {false, 902}, seen = {3, "good"}})
    check("ignore damaged records but keep valid entries", ok and N.me.known[901] and N.me.locks[902] and N.me.seen.good and not N.me.seen[3])
    side, sent = "A", {}
    getTimestampMs = function() return 100 end
    local priorSearch, resets = KnoxSearch, 0
    KnoxSearch = {resetCharacter = function() resets = resets + 1 end}
    Events.OnCreatePlayer.fire(0)
    Events.OnTick.fire()
    local prior = sent[1].args
    N.itemChanged(A.items[1], "knoxS")
    Events.OnCreatePlayer.fire(0)
    Events.OnCreatePlayer.fire(1)
    check("reset the search only on local player zero's entry and respawn", resets == 2)
    KnoxSearch = priorSearch
    Events.OnTick.fire()
    check("no item from previous character", #sent == 2 and sent[2].command == "hello")
    local current = sent[2].args
    sent = {}
    side = "server"
    N.onClientCommand("Knox", "hello", sA, prior)
    deliver()
    check("late welcome of the previous character discarded", not N.ready and not N.me.locks[2] and not N.activeKey())
    side = "server"
    local other = N.storeOf(sB)
    for i = 1, 2001 do other.known[i] = true end
    N.onClientCommand("Knox", "hello", sB, current)
    local welcome = toClient
    toClient = {}
    side = "B"
    N.applyMe(welcome[3].args)
    N.applyMe(welcome[3].args)
    check("last fragment and its duplicate are not sufficient", not N.ready)
    N.applyMe(welcome[2].args)
    local count = 0
    for _ in pairs(N.me.known) do count = count + 1 end
    check("new character receives own data, last part first", N.ready and count == 2001 and not N.activeKey())
end

-- B42.23 dedicated calls OnCharacterDeath before IsoPlayer.OnDeath
-- returns. Its OnPlayerDeath event is for the local client only.
do
    local oldInstance = instanceof
    instanceof = function(o, kind) return o.kind == kind or (o.kind == "IsoAnimal" and kind == "IsoPlayer") end
    local died = Events.OnCharacterDeath.fire
    check("dedicated: native character death hook installed", died ~= nil)
    check("dedicated: only one death handler after reload", Events.OnCharacterDeath.count == 1 and died == N.onCharacterDeath)
    local one, two = S:player("same", 11, 10), S:player("same", 11, 10)
    two.first = "Other"
    side, toClient = "server", {}
    local all = stores.KnoxPersonal
    all["same|Jo same"] = {known = {[12] = true}, seen = {shelf = true}, locks = {[19] = true}, n = 1}
    local legacy = N.storeOf(one)
    N.serverMe(two, {lock = {20}})
    check("legacy character retains locks and searches", legacy.locks[19] and legacy.seen.shelf and legacy.known[12])
    if died then
        died(one)
        died({kind = "IsoZombie"})
        local pet = S:player("same", 11, 10)
        pet.dead, pet.kind = true, "IsoAnimal"
        died(pet)
        side, one.dead = "A", true
        died(one)
        side = "server"
        check("no reset on a living player, a zombie or a client", all["same|Jo same"] == legacy)
        died(one)
    end
    N.serverMe(one, {lock = {21}})
    N.serverHello(one)
    check("late packets from the dead player cannot recreate the record or welcome", not all["same|Jo same"] and #toClient == 0)
    local fresh = N.storeOf(S:player("same", 11, 10))
    check("same-name respawn starts fresh", not fresh.locks[19] and not fresh.locks[21] and not fresh.known[12] and not fresh.seen.shelf)
    check("another character on the account keeps its locks", N.storeOf(two).locks[20] == true)
    local p, q = S:player("A|B", 11, 10), S:player("A", 11, 10)
    p.last, q.first, q.last = "C", "B|Jo", "C"
    N.serverMe(p, {lock = {100}})
    local other = N.storeOf(q)
    check("ambiguous legacy separators never cross accounts", not other or not other.locks[100])
    q.noDescriptor = true
    all["A| "] = {known = {[99] = true}, locks = {}, seen = {}}
    toClient = {}
    N.serverHello(q)
    local empty = toClient[#toClient]
    check("missing descriptor still completes an empty welcome", empty.command == "me" and empty.args.last and #(empty.args.known or {}) == 0)
    N.serverMe(q, {lock = {200}})
    check("no shared fallback writes", not all["A| "].locks[200])
    local broken = S:player("broken", 11, 10)
    all["broken|Jo broken"] = {seen = true, locks = {[33] = true}}
    local ok = pcall(N.serverMe, broken, {seen = {"bag"}, known = {13}})
    local fixed = N.storeOf(broken)
    check("repair missing personal tables without discarding locks", ok and fixed.known[13] and fixed.seen.bag and fixed.locks[33])
    instanceof, toClient = oldInstance, {}
end

-- Real preset parser and in-memory files. The client and the dedicated
-- server check the same capability, not a custom role's display name.
do
    side, KnoxFootprint = "server", F
    local admin = false
    Capability = {SandboxOptions = "sandbox"}
    local role = {hasCapability = function(_, cap) return admin and cap == Capability.SandboxOptions end}
    function sA:getRole() return role end
    function sA:getAccessLevel() return "Survivor" end
    check("ordinary named role is not an editor", not N.isAdmin(sA))
    check("legacy permission", N.isAdmin({getAccessLevel = function() return "Admin" end}))
    check("legacy read-only role", not N.isAdmin({getAccessLevel = function() return "observer" end}))
    admin = true
    check("vanilla sandbox editor", N.isAdmin(sA))
    local P = KnoxPresets
    local good = {index = {"preset = Test.txt on", "edit = Test.txt"}, files = {["Test.txt"] = {"# name = Test", "Base.Test = 1x4"}}}
    local oldAccess = sB.getAccessLevel
    function sB:getAccessLevel() return "admin" end
    N.serverPresetsGet(sA, 12)
    N.serverPresetsGet(sB, 13)
    local base, other = toClient[1].args.version, toClient[2].args
    check("both editors open on one revision", base and base == other.version)
    toClient = {}
    side = "A"
    check("client preset upload", N.putPresets(aA, good.index, good.files, 1700000000000, base) and #sent == 1 and sent[1].args.version == base)
    side = "server"
    N.onClientCommand(sent[1].module, sent[1].command, sA, sent[1].args)
    sent = {}
    local saved = files[P.DIR .. "Test.txt"]
    check("admin preset committed", saved and string.find(saved, "Base.Test = 1x4", 1, true) and N.serverStore().edit == "Test.txt")
    check("all players receive the edit", #toClient == 3 and toClient[1].command == "config" and toClient[2].command == "config" and toClient[3].command == "presets")
    check("save acknowledgement identifies request", toClient[3].args.request == 1700000000000)
    local version = toClient[3].args.version
    check("changed revision", version and version ~= base)
    toClient = {}
    N.onClientCommand("Knox", "presetsGet", sA, {request = 31})
    check("read acknowledgement identifies request", #toClient == 1 and toClient[1].args.request == 31
        and toClient[1].args.version == version and not toClient[1].args.saveFailed)
    toClient = {}
    local index = files[P.INDEX]
    N.serverPresetsPut(sB, {index = other.index, files = other.files, request = 33, version = other.version})
    check("stale second admin cannot remove new files", #toClient == 1 and toClient[1].args.conflict and toClient[1].args.saveFailed
        and toClient[1].args.request == 33 and files[P.INDEX] == index and files[P.DIR .. "Test.txt"] == saved and N.serverStore().edit == "Test.txt")
    toClient = {}
    N.serverPresetsPut(sB, {index = good.index, files = {["Test.txt"] = {"Base.Test = 2x2"}}, request = 34})
    check("no blind overwrites", #toClient == 1 and toClient[1].args.conflict and files[P.DIR .. "Test.txt"] == saved)
    toClient = {}
    N.serverPresetsPut(sA, {index = good.index, files = good.files, request = 35, version = base})
    check("lost confirmation: same save acknowledged without broadcast", #toClient == 1 and toClient[1].args.request == 35
        and not toClient[1].args.saveFailed and toClient[1].args.version == version)
    sB.getAccessLevel, toClient = oldAccess, {}
    local function rejected(name, msg)
        msg.request, msg.version = 777, version
        N.serverPresetsPut(sA, msg)
        check(name, #toClient == 1 and toClient[1].args.saveFailed and not toClient[1].args.conflict and toClient[1].args.request == 777
            and files[P.INDEX] == index and files[P.DIR .. "Test.txt"] == saved)
        toClient = {}
    end
    rejected("broken preset index", {index = {"preset = Missing.txt on"}, files = {}})
    rejected("damaged file", {index = good.index, files = {["Test.txt"] = {4, "Base.Test = 1x4"}}})
    rejected("missing index", {index = {}, files = {}})
    rejected("reserved name", {index = {"preset = InDeX.txt"}, files = {["InDeX.txt"] = {"# name = Test"}}})
    rejected("invalid item data", {index = good.index, files = {["Test.txt"] = {"Base.Test = invalid"}}})
    rejected("split index row", {index = {"preset = Test.txt\nedit = Test.txt"}, files = good.files})
    rejected("sparse item data", {index = good.index, files = {["Test.txt"] = {[1] = "# name = Test", [3] = "Base.Test = 1x4"}}})
    rejected("unlisted file is not a request to delete everything", {index = P.indexLines({list = {}}), files = good.files})
    rejected("blank index cannot delete a preset", {index = {"   "}, files = {}})
    rejected("incomplete index cannot delete a preset", {index = {"edit = Test.txt"}, files = {}})
    rejected("oversized canonical reply fails before writing", {index = good.index, files = {["Test.txt"] = {string.rep("X", 10918) .. "=1x2"}}})
    check("oversized packet refused before sending", not N.putPresets(aA, good.index, {["Test.txt"] = {string.rep("x", 40000)}}) and #sent == 0)
    admin = false
    rejected("no write with ordinary role", {index = good.index, files = {["Test.txt"] = {"Base.Test = 2x2"}}})
    N.onClientCommand("Knox", "presetsGet", sA, {request = 32})
    check("revoked permission explicitly reported", #toClient == 1 and toClient[1].args.request == 32 and toClient[1].args.saveFailed)
    toClient = {}

    -- Former cutoffs were 4000 input lines and 2000 effective overrides.
    -- Retain the previous profile until every part of the new one arrives.
    admin = true
    local lines = {"# name = Test"}
    for i = 1, 4001 do lines[i+1] = "Base.Wire" .. tostring(i) .. " = 2x3" end
    N.serverPresetsPut(sA, {index = good.index, files = {["Test.txt"] = lines}, request = 81, version = version})
    check("all edits stored and broadcast", #toClient == 7 and toClient[7].args.request == 81 and N.serverStore().list[1].n == 4001)
    version = toClient[7].args.version
    local changes = 0
    N.onChanged = function() changes = changes + 1 end
    side = "A"
    local first, middle, last = toClient[1].args, toClient[3].args, toClient[5].args
    N.applyConfig(last)
    N.applyConfig(first)
    N.applyConfig(first)
    check("partial delivery leaves sizes untouched", changes == 0 and not F.overrides["Base.Wire1"])
    N.applyConfig(middle)
    check("all sizes applied at once", changes == 1 and F.overrides["Base.Wire1"].w == 2 and F.overrides["Base.Wire4001"].h == 3)
    N.applyConfig({revision = last.revision - 1, part = 1, parts = 1, overrides = {"Base.Wire1 = 1x1"}})
    check("delayed old sizes ignored", changes == 1 and F.overrides["Base.Wire1"].w == 2)
    N.onChanged, toClient = nil, {}
    side = "server"
    N.serverPresetsPut(sA, {index = P.indexLines({list = {}}), files = {}, request = 82, version = version})
    local reply = toClient[#toClient].args
    check("explicitly remove the last preset", #N.serverStore().list == 0 and not reply.saveFailed and reply.request == 82)
    toClient = {}
end

-- B42.23 ClientCommand is reliable but unordered. Interleave a full
-- welcome, a retry, independent edits and a same-slot respawn.
do
    local oldClock, oldConfig, oldInstance = getTimestampMs, N.serverConfig, instanceof
    local lookup = getPlayerByOnlineID
    local now, connected = 1798600811368, nil
    getTimestampMs = function() return now end
    N.serverConfig = function() return {scale = 153, overrides = {}} end
    instanceof = function(o, name) return o.kind == name end
    function sA:getOnlineID() return 1 end
    function sB:getOnlineID() return 2 end
    getPlayerByOnlineID = function(id) if id == 10 then return connected end end
    local function join()
        local p = S:player("rejoin", 11, 10)
        function p:getOnlineID() return 10 end
        p.inv:add(S:item(100))
        connected = p
        return p
    end
    local p, first, own = join(), A.items[1], A.items[100]
    local saved = N.storeOf(p)
    for i = 1, N.CHUNK + 1 do saved.known[i] = true end
    saved.locks[1], saved.seen.shelf, saved.active = true, true, "old"
    local function request(msg, player)
        side = "server"
        N.onClientCommand(msg.module, msg.command, player or p, msg.args)
    end
    local function reply(msg)
        side = "A"
        N.onServerCommand(msg.module, msg.command, msg.args)
    end
    local function field(key, value)
        own.md[key] = value
        N.itemChanged(own, key)
        N.flush()
    end
    side, sent, toClient = "A", {}, {}
    Events.OnCreatePlayer.fire(0)
    N.setLocked(first, false)
    N.setSeen("shelf", false)
    N.setActiveKey("new")
    Events.OnTick.fire()
    check("personal edits wait for the stamp", #sent == 1 and sent[1].command == "hello" and N.delta)
    field("knoxP", {k = "i18", x = 1, y = 2, r = 0})
    check("a pending cell does not wait", #sent == 2 and sent[2].command == "items")
    local initial, earlyItem = sent[1], sent[2]
    request(earlyItem)
    request(initial)
    local stale = toClient
    reply(stale[2])
    check("one fragment does not publish", not N.ready and not N.me.known[1234])
    sent, toClient, now = {}, {}, now + 10001
    Events.OnTick.fire()
    local retry = sent[1]
    check("retry replaces the ticket only", #sent == 1 and retry.args.life == initial.args.life
        and retry.args.session ~= initial.args.session)
    request(retry)
    local welcome = toClient
    toClient = {}
    request(initial)
    check("late hello cannot replace a retry", #toClient == 0)
    for _, m in ipairs(stale) do reply(m) end
    check("old reply cannot finish a retry", not N.ready and N.delta)
    for i = #welcome, 1, -1 do reply(welcome[i]) end
    check("retry receives every fragment and no stale edits", N.ready and N.me.known[1234] and N.me.known[2001]
        and not N.isSeen("shelf") and not N.isLocked(first) and N.activeKey() == "new")
    check("pending cell before first welcome retained", S.items[100].md.knoxP.k == "i18")
    sent = {}
    N.flushMe()
    request(sent[1])
    local r = N.receivers[p]
    check("early edits committed once with the same stamp", not saved.locks[1] and not saved.seen.shelf
        and saved.active == "new" and r.id == sent[1].args.stream and r.items.head == 1 and r.me.head == 1)
    side, sent = "A", {}
    N.setKnown({getID = function() return 91001 end})
    N.setLocked(first, true)
    N.setLocked(A.items[2], true)
    N.setSeen("shelf", true)
    N.setSeen("other", true)
    N.setActiveKey("i10")
    N.order()[1] = "i10"
    N.orderChanged()
    N.setPocketsLayout({cols = 4, e = {}})
    N.flushMe()
    N.setLocked(first, false)
    N.setSeen("shelf", false)
    N.setActiveKey("i11")
    N.order()[1] = "i11"
    N.orderChanged()
    N.setPocketsLayout(nil)
    N.flushMe()
    request(sent[2])
    request(sent[2])
    request(sent[1])
    request(sent[1])
    check("reversed toggles keep the latest lock and search", not saved.locks[1] and not saved.seen.shelf)
    check("reversed deltas still apply unrelated fields", saved.known[91001] and saved.locks[2] and saved.seen.other)
    check("latest layout, order and bag", not saved.layout and saved.order[1] == "i11" and saved.active == "i11")
    check("no history after closing the gap", r.me.head == 3 and not r.me.ahead and not r.me.fields)

    side, sent = "A", {}
    field("knoxP", nil)
    field("knoxP", {k = "i20", x = 2, y = 2, r = 0})
    field("knoxP", nil)
    field("knox", {k = "p", x = 1, y = 4, r = 1})
    field("knoxS", "separate")
    field("knox", {k = "p", x = 2, y = 3, r = 0})
    for i = #sent, 1, -1 do request(sent[i]) end
    local md = S.items[100].md
    check("late pending cannot undo cancellation", not md.knoxP)
    check("latest manual cell and independent stack", md.knox.x == 2 and md.knox.y == 3 and md.knoxS == "separate")
    check("item histories released too", not r.items.ahead and not r.items.fields)
    side, sent = "A", {}
    KnoxGrid.writePending({items = {own}}, "p", 3, 5, 1)
    KnoxGrid.writePlace({items = {own}}, "p", 3, 5, 1, true)
    N.flush()
    check("one atomic confirmation tied to its sender", #sent[2].args.list == 1
        and sent[2].args.list[1].c == sent[1].args.seq and sent[2].args.list[1].d == 1)
    request(sent[2])
    request(sent[1])
    check("auto acknowledgement overtaking the request", not md.knoxP and md.knox.x == 3 and md.knox.r == 1)
    side, sent = "A", {}
    KnoxGrid.writePending({items = {own}}, "p", 2, 5, 0)
    KnoxGrid.writePlace({items = {own}}, "p", 2, 5, 0, true)
    KnoxGrid.writePlace({items = {own}}, "p", 7, 4, 1)
    N.flush()
    request(sent[2])
    request(sent[1])
    check("manual edit replaces a queued confirmation but clears the request", not md.knoxP and md.knox.x == 7)
    -- More than one full packet, including a fallback location. Deliver
    -- all confirmations before any request, inside each group in reverse.
    side, sent = "A", {}
    local tile = {items = {}}
    for i = 1, N.MAX_ITEMS + 1 do
        local id = 20000 + i
        tile.items[i] = aA.inv:add(A:item(id))
        p.inv:add(S:item(id)).md.knox = {k = "p", x = 5, y = 1, r = 0}
    end
    KnoxGrid.writePending(tile, "p", 4, 3, 0)
    KnoxGrid.writePlace(tile, "p", 6, 1, 1, true)
    N.flush()
    check("large stack confirmation cannot split the clear", #sent == 4
        and #sent[3].args.list == N.MAX_ITEMS and #sent[4].args.list == 1
        and sent[3].args.list[1].c == sent[1].args.seq and sent[4].args.list[1].c == sent[2].args.seq)
    for i = #sent, 1, -1 do request(sent[i]) end
    local all = true
    for i = 1, #tile.items do
        local savedItem = S.items[20000 + i].md
        if savedItem.knoxP or savedItem.knox.x ~= 6 or savedItem.knox.r ~= 1 then all = false end
    end
    check("every stack member confirmed once", all and not r.items.ahead and not r.items.fields)
    side, sent = "A", {}
    KnoxGrid.writePending({items = {own}}, "p", 4, 2, 0)
    for i = 1, 128 do field("knoxS", "wait") end
    KnoxGrid.writePlace({items = {own}}, "p", 4, 2, 0, true)
    N.flush()
    check("expired requests cannot claim a later gap", not sent[#sent].args.list[1].c)
    for _, msg in ipairs(sent) do request(msg) end
    check("late acknowledgement still valid against actual pending", not md.knoxP and md.knox.x == 4)

    -- Only a receipt supersedes a request. A manual move on the next
    -- tick updates the position but does not replace that receipt.
    -- Exercise every packet order, including a return from a bag to an
    -- occupied cell, and a pending or canceled second transfer.
    local function orders(count, bag, last)
        local tile, order, used = {items = {own}}, {}, {}
        local function visit(pos)
            if pos <= count then
                for i = 1, count do
                    if not used[i] then
                        order[pos], used[i] = i, true
                        visit(pos + 1)
                        used[i] = nil
                    end
                end
                return
            end
            side, sent = "A", {}
            local before = {k = "p", x = 1, y = 0, r = 0}
            own.md.knox, own.md.knoxP, md.knoxP, md.knox = before, nil, nil, before
            if bag then
                KnoxGrid.writePending(tile, "i20", 2, 1, 0)
                KnoxGrid.writePlace(tile, "i20", 2, 1, 0, true)
                N.flush()
            end
            local x = bag and 6 or 5
            KnoxGrid.writePending(tile, "p", 5, 0, 0)
            KnoxGrid.writePlace(tile, "p", x, 1, 1, true)
            N.flush()
            if last == "manual" then
                x = 7
                KnoxGrid.writePlace(tile, "p", x, 1, 0)
                N.flush()
            elseif last then
                KnoxGrid.writePending(tile, "i20", 4, 1, 0)
                if last == "cancel" then field("knoxP", nil) end
            end
            assert(#sent == count, "unexpected placement packet count")
            for _, k in ipairs(order) do request(sent[k]) end
            check("manual position and pending order", md.knox and md.knox.k == "p" and md.knox.x == x
                and md.knox.r == (last == "manual" and 0 or 1)
                and (md.knoxP and md.knoxP.x) == (last == "next" and 4 or nil)
                and not r.items.ahead and not r.items.fields, table.concat(order))
        end
        visit(1)
    end
    orders(3, false, "manual")
    orders(4, true)
    orders(5, true, "manual")
    orders(3, false, "next")
    orders(4, false, "cancel")

    -- The shared shelf receives a different player's later request. Even
    -- an identical destination belongs to the new sender, not to an old
    -- cancellation or a confirmation bundled with a manual move.
    do
        local id, key, seq = 5, "w10,10,0,shelves", 0
        local tile, shared = {items = {A.items[id]}}, S.items[id].md
        local function queue(mode)
            side, sent = "A", {}
            KnoxGrid.writePending(tile, key, 5, 0, 0)
            if mode == "cancel" then
                A.items[id].md.knoxP = nil
                N.itemChanged(A.items[id], "knoxP")
            elseif mode == "direct" then
                KnoxGrid.writePlace(tile, key, 6, 2, 1)
            else
                KnoxGrid.writePlace(tile, key, 5, 0, 0, true)
                if mode == "merge" then KnoxGrid.writePlace(tile, key, 6, 2, 1) end
            end
            N.flush()
            assert(#sent == 2, "shared receipts")
        end
        local function later(x)
            seq = seq + 1
            side = "server"
            local v = {k = key, x = x, y = 0, r = 0}
            local msg = {seq = seq, life = now, list = {{id = id, k = "knoxP", v = v, x = 10, y = 10, z = 0}}}
            assert(N.serverItems(sB, msg) == 1, "other player's request")
            return shared.knoxP
        end
        for _, mode in ipairs({"cancel", "direct", "merge", "auto"}) do
            for _, x in ipairs({5, 8}) do
                for _, late in ipairs({false, true}) do
                    queue(mode)
                    if not late then request(sent[1]) end
                    local protected = later(x)
                    request(sent[2])
                    if late then request(sent[1]) end
                    check("future request protected " .. mode, shared.knoxP == protected
                        and A.items[id].md.knoxP and A.items[id].md.knoxP.x == x
                        and B.items[id].md.knoxP and B.items[id].md.knoxP.x == x)
                end
            end
        end
        local other = N.receivers[sB]
        local function oldReceipt()
            return N.serverItems(sB, {seq = seq + 1, stream = other.id, list = {{id = id, k = "knox",
                v = {k = key, x = 8, y = 0, r = 0}, x = 10, y = 10, z = 0, a = 1, c = seq, d = 1}}})
        end
        side, sB.dead = "server", true
        Events.OnCharacterDeath.fire(sB)
        check("second player's death removes its receipt stream", not N.receivers[sB] and oldReceipt() == 0)
        sB.dead = nil
        local prev = shared.knoxP
        N.serverHello(sB, {session = 1, life = now + 1, sizesOnly = true})
        check("old second-player receipt after respawn", oldReceipt() == 0 and shared.knoxP == prev)
        local active = N.receivers[sB]
        local receipt = {id = id, k = "knox", v = {k = key, x = 8, y = 0, r = 0}, x = 10, y = 10, z = 0, a = 1, d = 1}
        check("shared arrival after respawn", N.serverItems(sB, {seq = 1, stream = active.id, list = {receipt}}) == 1
            and not shared.knoxP and shared.knox.x == 8)
        toClient = {}
        for _, w in ipairs({S, A, B}) do w.items[id].md = {} end
    end
    side, sent = "A", {}
    N.setActiveKey("old-life")
    N.flushMe()
    field("knoxS", "old-life")
    local prior = sent
    side, p.dead = "server", true
    Events.OnCharacterDeath.fire(p)
    check("death retires the server stamp", not N.receivers[p])
    local fresh = join()
    side, sent, toClient = "A", {}, {}
    Events.OnCreatePlayer.fire(0)
    Events.OnTick.fire()
    request(retry, fresh)
    request(prior[1], fresh)
    request(prior[2], fresh)
    local before = #toClient
    request(sent[1], fresh)
    request(retry, fresh)
    request(prior[1], fresh)
    request(prior[2], fresh)
    request(earlyItem, fresh)
    local f = N.storeOf(fresh)
    check("same slot, old edits rejected before and after hello", not f.active and not f.locks[2]
        and not S.items[100].md.knoxS and not S.items[100].md.knoxP)
    check("same slot has a new stamp", N.receivers[fresh].id ~= r.id and #toClient == before + 2)
    for i = 1, before do reply(toClient[i]) end
    check("the previous life cannot finish the welcome", not N.ready)
    for i = before + 1, #toClient do reply(toClient[i]) end
    check("fresh character ready", N.ready and not N.activeKey() and not N.isLocked(A.items[2]))
    local freshState = N.receivers[fresh]
    side, sent = "A", {}
    N.setActiveKey("alive")
    N.flushMe()
    request(sent[1], fresh)
    check("new edits accepted", f.active == "alive")
    request({module = "Knox", command = "hello", args = {session = freshState.ticket, life = freshState.birth, sizesOnly = true}}, fresh)
    check("sizes-only hello keeps order", N.receivers[fresh] == freshState and freshState.me.head == 1)
    for i = 1, 200 do
        N.serverMe(fresh, {seq = i * 2 + 1, stream = freshState.id, lock = {i}})
        N.serverMe(fresh, {seq = i * 2, stream = freshState.id, unlock = {i}})
    end
    check("200 reversed pairs leave no marks", f.locks[1] and f.locks[200] and freshState.me.head == 401
        and not freshState.me.ahead and not freshState.me.fields)
    for i = 1, 1000 do N.serverMe(fresh, {seq = 401 + i * 2, stream = freshState.id, lock = {i}}) end
    local n = 0
    for _ in pairs(freshState.me.ahead) do n = n + 1 end
    check("a sender skipping numbers does not grow the window forever", n <= 128 and f.locks[1000])
    for i = 1, 16 do
        local nextPlayer = join()
        N.serverHello(nextPlayer, {session = 1, life = now + i})
    end
    n = 0
    for _ in pairs(N.receivers) do n = n + 1 end
    check("no retained players after reconnects", n == 1 and N.receivers[connected] and not N.receivers[fresh])
    getPlayerByOnlineID, getTimestampMs, N.serverConfig, instanceof = lookup, oldClock, oldConfig, oldInstance
    sent, toClient = {}, {}
end

-- 8. alone nothing goes out -----------------------------------------------------------------
do
    local clock = 0
    getTimestampMs = function() return clock end
    side, sent = "A", {}
    Events.OnCreatePlayer.fire(0)
    for i = 1, 6 do
        Events.OnTick.fire()
        clock = clock + 10000
    end
    check("six initial attempts", #sent == 6 and not N.ready)
    local ticket = sent[#sent].args.session
    N.applyMe({session = ticket, part = 1, known = {741}, locks = {742}, seen = {"before"}})
    check("no partial search or lock before final packet", not N.me.known[741]
        and not N.me.locks[742] and not N.isSeen("before"))
    Events.OnTick.fire()
    check("no permanent ten second poll", #sent == 6)
    clock = clock + 60000
    Events.OnTick.fire()
    local last = sent[#sent].args.session
    check("late reconnection has a fresh ticket", #sent == 7 and last ~= ticket)
    N.applyMe({session = ticket, part = 2, last = true, seen = {"stale"}})
    N.applyConfig({session = ticket, revision = 888, part = 1, parts = 1, scale = 158, overrides = {}})
    check("an old reply cannot finish the new login", not N.ready and not N.isSeen("stale") and N.scale ~= 158)
    N.applyMe({session = last, part = 2, last = true, known = {743}})
    N.setKnown(A.items[1])
    N.setLocked(A.items[2], false)
    N.applyMe({session = last, part = 1, known = {744}, locks = {2}, seen = {"after"}})
    check("new data is complete, not combined with earlier fragments", N.ready and N.isSeen("after")
        and not N.isSeen("before") and N.me.known[743] and N.me.known[744] and N.me.known[1]
        and not N.me.known[741] and not N.me.locks[2])
    N.flushMe()
    sent = {}
    clock = clock + 60000
    Events.OnTick.fire()
    check("missing bag sizes also recover", #sent == 1 and sent[1].command == "hello"
        and sent[1].args.sizesOnly and sent[1].args.session == last)
    N.applyConfig({session = last, revision = 889, part = 2, parts = 2, scale = 131, overrides = {}})
    check("first grid remains a preview until every size arrives", N.ready and N.gridLoading and N.scale ~= 131)
    N.applyConfig({session = last, revision = 889, part = 1, parts = 2, scale = 131, overrides = {}})
    check("complete sizes release grid writes", not N.gridLoading)
    clock = clock + 60000
    Events.OnTick.fire()
    check("a complete reply stops all polling", #sent == 1 and N.scale == 131)
    N.applyConfig({revision = 890, part = 2, parts = 2, scale = 132, overrides = {}})
    Events.OnTick.fire()
    check("do not ask for a large broadcast twice", #sent == 1 and N.scale == 131 and not N.gridLoading)
    N.applyConfig({revision = 890, part = 1, parts = 2, scale = 132, overrides = {}})
    Events.OnTick.fire()
    check("complete broadcast has no extra traffic", #sent == 1 and N.scale == 132)
end
side = "server"   -- isClient() false: a game alone looks so too
sent = {}
N.out, N.outOrder = {}, {}
local alone = A.items[4]
alone.md.knox = {k = "x", x = 1, y = 1, r = 0}
N.itemChanged(alone, "knox")
N.flush()
check("alone: nothing sent", #sent == 0 and #N.outOrder == 0, #sent)
Events.OnTick.fire()
check("no idle tick on a dedicated server", not Events.OnTick.fire)

print(string.format("DONE pass=%d fail=%d", pass, fail))
if fail > 0 then error("network regressions") end
