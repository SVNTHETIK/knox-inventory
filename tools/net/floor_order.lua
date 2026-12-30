-- Author's MP audit, 2026-12-30. A direct world bag has no server
-- container. A has no floor wrapper, B has B42's temporary floor list.
local n, g, t = KnoxNet, KnoxGrid, KnoxTheme
local old = {order = KnoxOrder, placer = g.placer, cat = t.categoryOf, choice = t.choice,
    client = sendClientCommand, server = sendServerCommand, receivers = n.receivers,
    online = getOnlinePlayers, ready = n.ready, sounds = getSoundManager, halo = HaloTextHelper}
local function check(ok, what)
    assert(ok, what)
    verified = verified + 1
end
loadOrder()
local o = KnoxOrder
n.receivers, n.ready = {}, true
local id, sounds, denied = -24022, 0, 0
local views, packets, replies, num = {}, {}, {}, {A = 0, B = 0}
local role
local function use(w) role = w useWorld(w) end
t.categoryOf = function() return "misc" end
t.choice = function() return "layout" end
getSoundManager = function() return {playUISound = function() sounds = sounds + 1 end} end
HaloTextHelper = {addBadText = function() denied = denied + 1 end}
getOnlinePlayers = function()
    return {size = function() return 2 end, get = function(_, i) return i == 0 and player0 or player1 end}
end
sendClientCommand = function(p, module, name, args)
    check(p == owner and module == "Knox" and name == "items" and args.floor, "layout only")
    num[role] = num[role] + 1
    args.seq, args.life = num[role], 1798600811368
    local q, bytes = wireCommand(args)
    packets[#packets + 1] = {p = role == "A" and player0 or player1, q = q, bytes = bytes}
end
sendServerCommand = function(p, module, name, args)
    check((p == player0 or p == player1) and module == "Knox" and name == "floorLayout", "targeted response")
    local q, bytes = wireCommand(args)
    replies[#replies + 1] = {who = p == player0 and "A" or "B", q = q, bytes = bytes}
end
local function send(k, expect, recipients)
    use("S")
    local m = table.remove(packets, k or 1)
    local before = #replies
    check(n.serverItems(m.p, m.q) == expect and #replies == before + recipients, "floor layout accepted")
end
local function arrive(k)
    local m = table.remove(replies, k or 1)
    use(m.who)
    n.onServerCommand("Knox", "floorLayout", m.q)
end
local function laid(w, x)
    use(w)
    local a = o.layoutOf(ground)
    check((a and a.e[1].x) == x, w .. " layout " .. tostring(x))
end
use("S")
local nail = spawn(ground, "Nails", id)
sendAddItemToContainer(ground, nail)
check(deliver() == 1, "ground setup")
for _, w in ipairs({"A", "B"}) do
    use(w)
    local bag = ground:getContainingItem()
    local c = bag:getContainer()
    check(w == "B" and c and c:getType() == "floor" or w == "A" and not c, "floor wrapper")
    check(not n.refOf(bag, owner), "no floor position address")
    local v = {container = ground, layout = {container = ground, cols = 6, placed = {
        {item = ground:getItemWithID(id), x = 2, y = 1, r = 0, w = 1, h = 1}}}, dirty = 0}
    function v:markDirty() self.dirty = self.dirty + 1 end
    function v:player() return owner end
    g.fixedSize[ground] = {cols = 6, rows = 5}
    local before = g.build(ground, owner)
    check(before.transient and not v.layout.placed[1].item:getModData().knox, "search does not commit before open")
    views[w], g.liveGrids[ground] = v, v
    bag:getModData().knox = {k = "floor", x = w == "A" and 3 or 4, y = 2, r = 1}
    n.itemChanged(bag, "knox")
    n.flush()
    check(#packets == 0, "floor cell stays local")
end
local function save(w, x)
    use(w)
    views[w].layout.placed[1].x = x
    o.saveLayout(views[w])
end
use("A")
check(n.floorLayout(ground, true), "opening")
check(g.build(ground, owner, false, true).transient, "defer until answer")
send(1, 1, 1)
save("A", 2)
laid("A", nil)
check(sounds == 0 and #packets == 1, "no optimistic success")
check(n.floorLayout(ground, true) and #packets == 1, "reopen while waiting")
packets[1].q.floor.knoxS = "foreign"
packets[1].q.floor.v.extra = "foreign"
send(1, 1, 2)
check(not ground:getContainingItem():getModData().knoxS and not o.layoutOf(ground).extra
    and not replies[1].q.knoxS and not replies[1].q.v.extra, "layout fields only")
arrive(2)
arrive(1)
arrive(1)
laid("S", 2)
laid("A", 2)
laid("B", 2)
check(sounds == 1 and views.A.dirty == 1 and views.B.dirty == 1, "one confirmation and both views")
-- The accepted layout now directs placement. A read without an
-- editor still uses the saved template but must not write new cells.
local item = ground:getItemWithID(id)
local after = g.build(ground, owner, false, true)
check(after.placed[1].x == 2 and item:getModData().knox.x == 2, "placed after receipt")
n.out, n.outOrder = {}, {} -- separate the fixture from ordinary content updates
-- A rapid newer save overtakes an old one. Also reverse server replies.
save("B", 3)
save("B", 4)
send(2, 1, 2)
send(1, 0, 1)
arrive(3)
arrive()
arrive()
laid("S", 4)
laid("A", 4)
laid("B", 4)
save("B", 3)
send(1, 1, 2)
save("A", 1)
send(1, 1, 2)
while #replies > 0 do arrive(#replies) end
laid("S", 1)
laid("A", 1)
laid("B", 1)
-- A remote observer keeps their loaded item. They only receive the
-- change once they return and open it. A stale local read then loses.
use("S")
local here = player1:getCurrentSquare()
player1:setCurrentSquare(far)
save("A", 5)
send(1, 1, 1)
arrive()
laid("B", 1)
use("S")
player1:setCurrentSquare(here)
use("B")
check(n.floorLayout(ground, true), "reopen by second player")
send(1, 1, 1)
arrive()
laid("B", 5)
-- Recheck access after the click, not just on the client.
save("B", 2)
use("S")
player1:setCurrentSquare(far)
send(1, 0, 1)
player1:setCurrentSquare(here)
arrive()
laid("B", 5)
check(denied == 1, "refused edit leaves the previous template")
save("B", 2)
use("S")
local moved = ground:getContainingItem()
local wrapper = moved:getWorldItem()
moved:setWorldItem(nil)
send(1, 0, 1)
moved:setWorldItem(wrapper)
arrive()
laid("B", 5)
use("B")
owner:setVehicle(car)
check(not n.floorLayout(ground, true), "unreachable client does not ask")
owner:setVehicle(nil)
save("B", 2)
use("S")
player1:setVehicle(car)
send(1, 0, 1)
player1:setVehicle(nil)
arrive()
laid("S", 5)
-- The real adjacent grid square is reachable until a wall intervenes.
save("B", 2)
use("S")
local adjacent = getCell():getGridSquare(1, 0, 0)
player1:setCurrentSquare(adjacent)
local bagOnFloor = ground:getContainingItem()
check(KnoxNestedTransfer.onGround(player1, bagOnFloor), "one square, same level")
floorBarrier("collideW", true)
check(not KnoxNestedTransfer.onGround(player1, bagOnFloor), "a wall cuts reach")
send(1, 0, 1)
floorBarrier("collideW", false)
player1:setCurrentSquare(here)
arrive()
laid("S", 5)
-- A nearby observer on the other side of a wall gets no template.
save("A", 5)
use("S")
player1:setCurrentSquare(adjacent)
floorBarrier("collideW", true)
send(1, 1, 1)
floorBarrier("collideW", false)
player1:setCurrentSquare(here)
arrive()
save("B", 2)
use("S")
player1:setAsleep(true)
send(1, 0, 1)
player1:setAsleep(false)
arrive()
laid("S", 5)
for _, change in ipairs({"id", "kind", "x", "z", "invalid"}) do
    save("A", 2)
    local m = packets[1].q.floor
    if change == "kind" then m.kind = "Base.Toolbox"
    elseif change == "invalid" then m.v.e[1].y = 1000000
    else m[change] = m[change] + 1 end
    send(1, 0, 1)
    arrive()
    laid("S", 5)
end
use("B")
local bag = ground:getContainingItem()
local world = bag:getWorldItem()
bag:setWorldItem(nil)
check(not n.floorLayout(ground, true), "temporary floor alone is not a world object")
bag:setWorldItem(world)
-- Size at the same limit as a full pocket template. No item payload,
-- resending this version uses just the address and the matching stamp.
local text = string.rep("雪", 120)
local tpl = {cols = 4, e = {}}
for i = 1, 405 do
    tpl.e[i] = {t = text, tex = text .. text, c = string.sub(text, 1, 8), x = 1, y = i,
        w = 1, h = 2, r = 1}
end
-- Header plus 405 full entries and three shorter ones use exactly
-- 128 + 405 * (128 + 368 * 3) + 3 * 128 + 176 * 3 = 500000.
for i = 406, 408 do
    tpl.e[i] = {t = string.rep("雪", 57), tex = "雪", c = "雪", x = 1, y = i, w = 1, h = 2, r = 1}
end
check(not n.floorLayout(ground, false, tpl) and not packets[1], "above layout limit")
tpl.e[408].t = string.rep("雪", 56)
tpl.ignored = text .. text
check(n.floorLayout(ground, false, tpl) and not packets[1].q.floor.v.ignored, "maximum layout, no extra fields")
local up = packets[1].bytes
send(1, 1, 2)
local down = replies[1].bytes
arrive()
arrive()
use("B")
check(#o.layoutOf(ground).e == 408, "large save")
check(n.floorLayout(ground, true), "repeat read")
send(1, 1, 1)
check(replies[1].q.same and replies[1].bytes < 300 and not replies[1].q.v, "repeat metadata only")
largeStats = largeStats .. ", floor " .. up .. "/" .. down .. ", repeated " .. replies[1].bytes .. " bytes"
-- A native packet replaced the local template between read and reply.
use("B")
setmetatable(o.layoutOf(ground), {knoxLayout = 1})
arrive()
check(#packets == 1 and not packets[1].q.floor.have, "lost template stamp requests a fresh copy")
send(1, 1, 1)
arrive()
use("S")
local stored = ground:getContainingItem()
local world = stored:getWorldItem()
stored:setWorldItem(nil)
check(player0:getInventory():AddItem(stored) == stored, "pickup for checkpoint")
local copy = savedCopy(player0:getInventory()):getItemWithID(stored:getID())
local recovered = o.layoutOf(copy:getInventory())
check(recovered and #recovered.e == 408 and recovered.e[405].tex == text .. text and not getmetatable(recovered),
    "template survives pickup and save without runtime stamp")
player0:getInventory():Remove(stored)
stored:setWorldItem(world)
use("B")
o.forgetLayout(views.B)
check(o.layoutOf(ground), "wait for forget confirmation")
send(1, 1, 2)
arrive(2)
arrive()
laid("S", nil)
laid("A", nil)
laid("B", nil)
-- The same bag in single-player remains immediate and local.
local client = isClient
isClient = function() return false end
save("B", 2)
laid("B", 2)
o.forgetLayout(views.B)
laid("B", nil)
isClient = client

check(#packets == 0 and #replies == 0, "no delayed layout commands")
for _, w in ipairs({"A", "B"}) do
    use(w)
    check(ground:getContainingItem():getModData().knox.x == (w == "A" and 3 or 4), "local position kept")
    g.liveGrids[ground], g.fixedSize[ground] = nil, nil
end
use("S")
check(not ground:getContainingItem():getModData().knox, "floor layout did not copy floor positions")
ground:Remove(nail)
sendRemoveItemFromContainer(ground, nail)
check(deliver() == 1, "ground teardown")
KnoxOrder, g.placer, t.categoryOf, t.choice = old.order, old.placer, old.cat, old.choice
n.receivers, n.ready, sendClientCommand, sendServerCommand = old.receivers, old.ready, old.client, old.server
getOnlinePlayers, getSoundManager, HaloTextHelper = old.online, old.sounds, old.halo
