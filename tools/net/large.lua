-- Worst-case UTF-8 keys, layout and both directions of the personal data
-- in the same frame. Use B42's actual command serializer (audit, 2026-12-30).
local function check(ok, what)
    assert(ok, what)
    verified = verified + 1
end
local N = KnoxNet
local previous = {client = sendClientCommand, server = sendServerCommand, store = N.storeOf,
    config = N.serverConfig, me = N.me, delta = N.delta}
useWorld("A")
N.me, N.delta = {known = {}, locks = {}, seen = {}}, nil
local layout, text = {cols = 4, e = {}}, string.rep("雪", 120)
for i = 1, 405 do
    layout.e[i] = {t = text, tex = text .. text, c = string.sub(text, 1, 8), x = 1, y = i,
        w = 1, h = 2, r = 1}
end
check(N.setPocketsLayout(layout), "405 full UTF-8 entries should fit")
local d = N.delta
for i = 1, N.CHUNK do
    d.known[i] = i
    d.lock[i], d.lock[-i] = true, false
end
local prefix = string.sub(text, 1, 117)
for i = 1, 800 do d.seen[prefix .. i] = i <= 400 end
d.order = {}
for i = 1, 64 do d.order[i] = text end
d.active = text .. string.sub(text, 1, 80)
local sent, received, up, down
sendClientCommand = function(p, module, command, args)
    check(p == owner and module == "Knox" and command == "me" and not sent, "one delta")
    sent, up = wireCommand(args)
end
N.flushMe()
check(#sent.known == 2000 and #sent.lock == 2000 and #sent.unlock == 2000 and #sent.seen == 400
    and #sent.unseen == 400 and #sent.order == 64 and sent.active == d.active, "all delta fields")

useWorld("S")
local store = {known = {}, locks = {}, seen = {}}
N.storeOf = function() return store end
N.serverConfig = function() return {scale = 100, overrides = {}} end
N.serverMe(player0, sent)
sendServerCommand = function(p, module, command, args)
    if command ~= "me" then return end
    check(p == player0 and module == "Knox" and not received, "one welcome")
    received, down = wireCommand(args)
end
N.serverHello(player0, {session = 789})
check(received and received.last and received.session == 789 and #received.known == 2000
    and #received.locks == 2000 and #received.seen == 400 and #received.order == 64
    and received.active == d.active, "all welcome fields")
check(#received.layout.e == 405 and received.layout.e[405].y == 405
    and received.layout.e[405].tex == text .. text, "layout and Unicode round trip")
useWorld("A")
local packets, itemBytes = 0, 0
sendClientCommand = function(p, module, command, args)
    local data, bytes = wireCommand(args)
    packets = packets + 1
    itemBytes = math.max(itemBytes, bytes)
    check(#data.list == (packets == 1 and N.MAX_ITEMS or 1) and #data.list[#data.list].v.main.e == 405,
        "complete layout in each command")
end
for i = 1, N.MAX_ITEMS + 2 do
    local entry = {id = i, k = "knoxP", v = {k = text, x = 1, y = 405, r = 0}, x = 1, y = 1, z = 0, a = 1}
    if i >= N.MAX_ITEMS then entry.k, entry.v = "knoxT", {main = layout} end
    N.out[i], N.outOrder[i] = entry, i
end
N.flush()
check(packets == 3, "large layouts separated")
-- Worst confirmation: every free cell differs from the original pending
-- one, so even the longest keys have to travel twice beside a layout.
local receiptBytes
sendClientCommand = function(p, module, command, args)
    local data, bytes = wireCommand(args)
    check(not receiptBytes and #data.list == N.MAX_ITEMS and data.list[N.MAX_ITEMS].v.main.e[405].t == text,
        "complete layout beside confirmations")
    local last = data.list[N.MAX_ITEMS - 1]
    check(last.c == 128 and last.v.k == text and last.v.r == 1 and last.d.k == text and last.d.y == 8000,
        "full pending cell in B42 packet")
    receiptBytes = bytes
end
for i = 1, N.MAX_ITEMS - 1 do
    N.out[i] = {id = i, k = "knox", v = {k = text, x = 1, y = 405, r = 1}, x = 1, y = 1, z = 0, a = 1,
        pending = {k = text, x = 200, y = 8000, r = 0}, seq = 128}
    N.outOrder[i] = i
end
N.out[N.MAX_ITEMS] = {id = N.MAX_ITEMS, k = "knoxT", v = {main = layout}, x = 1, y = 1, z = 0}
N.outOrder[N.MAX_ITEMS] = N.MAX_ITEMS
N.flush()
largeStats = "large commands: delta " .. up .. " bytes, welcome " .. down .. " bytes, item metadata " .. itemBytes
    .. " bytes, confirmations " .. receiptBytes .. " bytes"
useWorld("S")
sendClientCommand, sendServerCommand = previous.client, previous.server
N.storeOf, N.serverConfig, N.me, N.delta = previous.store, previous.config, previous.me, previous.delta

-- The server's receipt stamp stays in memory. A real B42 packet and
-- save carry only the usual four coordinates, even on a shared shelf.
do
    local prev, sync = N.receivers, syncItemModData
    N.receivers, syncItemModData = {}, syncNative
    local id = 64203
    local item = spawn(shelf, "Nails", id)
    sendAddItemToContainer(shelf, item)
    check(deliver() == 1, "shared drop fixture")
    local key = KnoxGrid.containerKey(shelf, player0, true)
    local function cell(p, seq, pending, x, request, changed)
        useWorld("S")
        local e = {id = id, k = pending and "knoxP" or "knox", v = {k = key, x = x, y = 1, r = 0},
            x = 0, y = 0, z = 0}
        if request then e.a, e.c, e.d = 1, request, 1 end
        local msg = wireCommand({life = 1798600811368, seq = seq, list = {e}})
        check(N.serverItems(p, msg) == changed and deliver() == changed, "receipt packets " .. seq)
    end
    local function verify(x, pending)
        useWorld("S")
        local function read(c)
            local md = c:getItemWithID(id):getModData()
            check((md.knox and md.knox.x) == x and (md.knoxP and md.knoxP.x) == pending, "cell saved or replicated")
            if pending then
                local count = 0
                for _ in pairs(md.knoxP) do count = count + 1 end
                check(count == 4 and not getmetatable(md.knoxP), "private receipt not persisted")
            end
        end
        read(savedCopy(shelf))
        for _, role in ipairs({"A", "B"}) do useWorld(role) read(shelf) end
    end
    cell(player0, 1, true, 5, nil, 1)
    verify(nil, 5)
    cell(player0, 3, false, 7, nil, 1)
    cell(player0, 2, false, 5, 1, 1)
    verify(7, nil)
    cell(player0, 4, true, 3, nil, 1)
    cell(player1, 1, true, 3, nil, 1)
    cell(player0, 5, false, 3, 4, 0)
    verify(7, 3)
    cell(player1, 2, false, 3, 1, 1)
    verify(3, nil)
    cell(player0, 6, true, 2, nil, 1)
    cell(player0, 9, false, 5, 8, 1)
    cell(player0, 7, false, 2, 6, 0)
    cell(player0, 8, true, 5, nil, 0)
    verify(5, nil)
    useWorld("S")
    shelf:Remove(item)
    sendRemoveItemFromContainer(shelf, item)
    check(deliver() == 1, "receipt fixture cleanup")
    N.receivers, syncItemModData = prev, sync
end
