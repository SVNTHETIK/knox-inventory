-- Knox in a game with others (B42 multiplayer, a dedicated server or a host).
--
-- What the game does there (its own code, 42.21): things are moved by the server
-- (item transactions); a thing that has moved comes to the client as a new object
-- with the server's modData, wiping the client's (AddInventoryItemToContainer,
-- SyncItemModData). A client can't give the server the modData of a thing in a
-- cupboard, a car or on a body; only the server can send a thing's modData out
-- (syncItemModData). So whatever Knox wrote on a thing on the client - its place,
-- the place it was dropped at, its stack - was this client's alone, gone at the
-- next look, and a thing dropped into another container lay at the first free cell.
--
-- Here (decided by the author, 2026-10-20):
--   * what belongs to the world goes through the server: a thing's place in its
--     grid (knox, knoxP, knoxH), its stack (knoxS), a bag's layout (knoxT). The client
--     writes at once (the grid answers at once), then tells the server, which
--     finds the thing itself, writes it and sends it to the players near. The
--     grid's room is the client's to check, as alone; the server only keeps.
--     A place the grid found by itself is kept only if the thing had none in that
--     container yet (the first look of anyone lays a cupboard out for all).
--   * what is the player's own is kept by the server per character: the things
--     the character knows, the containers it has searched, its locks, the order
--     of its sections, the layout of its pockets (KnoxNet.me).
--   * the sizes are the server's: its "Size of bags and pockets" and its own
--     knox_overrides.txt (knox_server.txt, knox_overrides.txt on the
--     server), sent to each player as they come in. Since the item editor
--     (2026-10-25) with the server's presets under them (KnoxPresets: knox_presets
--     on the server), which its admins change from the editor - sent to all again.
-- Alone (no server) none of this runs: the things' modData as before.

if not KnoxStorage then require "Knox/KnoxStorage" end
require "Knox/KnoxPerf"   -- (first: Knox's performance counter times the handlers this file adds, when dev.perf=1)

KnoxNet = KnoxNet or {}
local N = KnoxNet

N.MODULE = "Knox"
N.MAX_ITEMS = 400         -- entries in one command (the server takes no more of them)
N.REACH = 8               -- how far from the player a thing may be for the server to take its place
N.KNOWN_MAX = 30000       -- things a character knows, kept by the server (then they are let go of)
N.CHUNK = 2000            -- ids in one message of the character's own data
-- Leave room for an entire pocket layout in the first message. Keys are
-- up to 120 characters, unlike an ID sent as a double.
local KEY_CHUNK = 400
-- Leave half of B42's 1 MB command for the rest of the welcome/delta
-- and cap the work a remote coordinate can cause in a bottomless grid.
local LAYOUT_LIMIT, MAX_ROW = 500000, 8000

--- A client of a server (the host's own game is one too)?
function N.mp()
    return isClient ~= nil and isClient() == true
end

--- The server of such a game?
function N.server()
    return isServer ~= nil and isServer() == true
end

-- Values ---------------------------------------------------------------------------
-- Only these fields of a thing go through the server, each checked for what it may
-- hold (a client is not trusted with anything else of a thing's modData).

local function int(v, lo, hi)
    v = tonumber(v)
    if not v or not (v >= lo and v <= hi) or v ~= math.floor(v) then return nil end
    return v
end

local function str(v, max)
    if type(v) ~= "string" or #v > max then return nil end
    return v
end

local function place(v)
    if type(v) ~= "table" then return nil end
    local k, x, y = str(v.k, 120), int(v.x, 0, 200), int(v.y, 0, MAX_ROW)
    if not (k and x and y) then return nil end
    return {k = k, x = x, y = y, r = (tonumber(v.r) == 1) and 1 or 0}
end

local function stackId(v)
    return str(v, 40)
end

--- A layout of a bag (KnoxOrder): {sub = {cols, e = {{t, x, y, r, w, h, tex, c}...}}}.
local function layouts(v)
    if type(v) ~= "table" then return nil end
    local out, n, size = {}, 0, 0
    for sub, tpl in pairs(v) do
        n = n + 1
        if n > 4 or not str(sub, 20) or type(tpl) ~= "table" or type(tpl.e) ~= "table" then return nil end
        local t = {cols = int(tpl.cols, 1, 40), e = {}}
        if not t.cols then return nil end
        size = size + 128
        -- Count typed keys, doubles, table headers and worst-case UTF-8.
        -- A free grid can easily exceed 400 tiles. Refuse an incomplete
        -- layout as a whole instead of silently cutting off the last rows.
        local len, count = #tpl.e, 0
        for i, en in pairs(tpl.e) do
            if type(i) ~= "number" or i < 1 or i > len or i ~= math.floor(i) or type(en) ~= "table" then return nil end
            local e = {t = str(en.t, 120), x = int(en.x, 0, 200), y = int(en.y, 0, MAX_ROW), r = (tonumber(en.r) == 1) and 1 or 0,
                       w = int(en.w, 1, 20), h = int(en.h, 1, 20), tex = str(en.tex, 240), c = str(en.c, 8)}
            if not (e.t and e.x and e.y and e.w and e.h) or (en.tex and not e.tex) or (en.c and not e.c) then return nil end
            size = size + 128 + (#e.t + #(e.tex or "") + #(e.c or "")) * 3
            if size > LAYOUT_LIMIT then return nil end
            t.e[i], count = e, count + 1
        end
        if count ~= len then return nil end
        out[sub] = t
    end
    return out
end

function N.canSendLayout(tpl)
    return tpl == nil or layouts({main = tpl}) ~= nil
end

N.FIELDS = {knox = place, knoxP = place, knoxS = stackId, knoxT = layouts,
    knoxH = place}   -- (the place in a bag a thing the game took out goes back to: KnoxHome, 2026-11-07)

--- A thing's field as it goes over the network: a copy; "-" for none.
local function wire(key, v)
    if v == nil then return "-" end
    return N.FIELDS[key](v)
end

--- A thing's field as the server takes it: checked; nil - taken away; false - refused.
function N.accept(key, v)
    local check = N.FIELDS[key]
    if not check then return false end
    if v == "-" or v == nil then return nil end
    local ok = check(v)
    if ok == nil then return false end
    return ok
end

-- Client: a thing's fields to the server --------------------------------------------

N.out, N.outOrder = {}, {}

-- A welcome has a new ticket on retry, but the character and the order
-- of edits do not change. B42's ClientCommand is reliable, unordered
-- and addressed by the local slot, which survives a death (2026-12-30).
local session = N.lastSession or 0
local life, stream, sequence
local floorStates = {}
local WINDOW = 128
-- A shared bag can deliver the same pending cell to several players. Only
-- the sender can confirm a request that hasn't reached the server yet.
-- Retain IDs and coordinates for the reorder window, never item objects.
local issued, bySequence = {}, {}
local function samePlace(a, b)
    return a.k == b.k and a.x == b.x and a.y == b.y and (a.r == 1) == (b.r == 1)
end

local function remember(id, v)
    local seq = sequence.items + 1
    local places = bySequence[seq]
    if not places then places = {} bySequence[seq] = places end
    places[id], issued[id] = v, seq
end

local function forgetRequest(id)
    local seq = issued[id]
    if seq then bySequence[seq][id], issued[id] = nil, nil end
end

-- A native ItemTransaction can beat the unordered ClientCommand
-- carrying its cell. B42 can then deliver a new copy without it or
-- with an earlier request. Restore only our exact request on our item
-- in its actual destination, before building that grid (2026-12-30).
function N.receivedMove(old, md, target)
    if not stream and (not life or N.ready) then return end
    local id = old:getID()
    local seq = issued[id]
    if not seq or not samePlace(bySequence[seq][id], md.knoxP) then return end
    local player = getSpecificPlayer(0)
    local dest = target.container
    if not player or not KnoxGrid.onCharacter(dest, player) then return end
    local item = dest:getItemWithID(id)
    if not item or item:getContainer() ~= dest or item:getFullType() ~= old:getFullType()
            or KnoxGrid.containerKey(dest, player) ~= target.key then return end
    local data = item:getModData()
    -- The pending cell and the stack/home can straddle a command boundary.
    if type(data.knoxP) ~= "table" or not samePlace(data.knoxP, md.knoxP) then data.knoxP = md.knoxP end
    if data.knoxH then
        data.knoxH = nil
        N.itemChanged(item, "knoxH")
    end
    if data.knoxS ~= md.knoxS then
        data.knoxS = md.knoxS
        N.itemChanged(item, "knoxS")
    end
end

local function newLife()
    floorStates = {}
    session = session + 1
    life = math.max((N.lastLife or 0) + 1, getTimestampMs and getTimestampMs() or 0)
    N.lastSession, N.lastLife = session, life
    stream, sequence = nil, {items = 0, me = 0}
    issued, bySequence = {}, {}
end

local function sendEdits(player, lane, msg)
    if stream or (life and not N.ready and lane == "items") then
        -- Pending cells must precede the transfer, even on the first
        -- frame before the welcome. Personal edits can wait for it.
        sequence[lane] = sequence[lane] + 1
        msg.seq, msg.stream = sequence[lane], stream
        if not stream then msg.life = life end
        if lane == "items" then
            local expired = msg.seq - WINDOW
            local places = bySequence[expired]
            if places then
                for id in pairs(places) do
                    if issued[id] == expired then issued[id] = nil end
                end
                bySequence[expired] = nil
            end
        end
    end
    sendClientCommand(player, N.MODULE, lane, msg)
end

-- B42's world bag itself has no ContainerID. Its contents still use
-- the usual paths. Match this one bag on this exact square, on both
-- ends of a layout edit (author's MP audit, 2026-12-30).
local function floorBag(player, m)
    local here = player and not player:isDead() and player:getCurrentSquare()
    local x, y = int(m.x, 0, 100000), int(m.y, 0, 100000)
    if not here or not x or not y or m.z ~= here:getZ() or math.abs(x - here:getX()) > 1
            or math.abs(y - here:getY()) > 1 or not str(m.kind, 240) then return end
    local sq = getCell():getGridSquare(x, y, m.z)
    local objects = sq and sq:getWorldObjects()
    for i = 0, (objects and objects:size() or 0) - 1 do
        local world = objects:get(i)
        local bag = world:getItem()
        if bag and bag:getID() == m.id and bag:getFullType() == m.kind and instanceof(bag, "InventoryContainer")
                and bag:getInventory() and bag:getInventory():getContainingItem() == bag
                and world:getSquare() == sq and KnoxNestedTransfer.onGround(player, bag) == world then
            local c = bag:getContainer()
            if not c or c:getType() == "floor" then return bag end
        end
    end
end

-- Keep only numbers and flags for recent open bags, never an item,
-- window or template. An old answer must not replace a manual save.
local function floorState(p, id)
    local key = "i" .. tostring(id) -- KnoxGrid.containerKey for an item
    local entry = floorStates[key]
    if not entry then
        local n, old = 0, nil
        for k, s in pairs(floorStates) do
            n = n + 1
            if not old or s.at < floorStates[old].at then old = k end
        end
        if n >= 64 then floorStates[old] = nil end
        entry = {}
        floorStates[key] = entry
    end
    local who = p:getOnlineID()
    local state = entry[who]
    if not state then state = {revision = 0} entry[who] = state end
    entry.at = getTimestampMs()
    return state, entry.at
end

local function templateRevision(t)
    local stamp = type(t) == "table" and getmetatable(t)
    if type(stamp) == "table" then return int(stamp.knoxLayout, 1, 9007199254740991) end
end

local function templateOf(bag)
    local all = bag:hasModData() and bag:getModData().knoxT
    return type(all) == "table" and all.main or nil
end

local function applyTemplate(bag, tpl, revision)
    if not tpl and not templateOf(bag) then return end
    local md = bag:getModData()
    if type(md.knoxT) ~= "table" then md.knoxT = {} end
    if tpl then setmetatable(tpl, {knoxLayout = revision}) end
    md.knoxT.main = tpl
end

function N.floorLayout(container, read, tpl, fresh)
    local bag = container and container:getContainingItem()
    if not bag or not bag.getWorldItem or not bag:getWorldItem() or not N.mp() or not sendClientCommand then return false end
    if not read and tpl ~= nil then
        local clean = layouts({main = tpl})
        if not clean then return false end
        tpl = clean.main
    end
    local p = getSpecificPlayer(0)
    if not p or not KnoxNestedTransfer or p:isDead() or not instanceof(bag, "InventoryContainer")
            or bag:getInventory() ~= container then return false end
    local sq, id = bag:getWorldItem():getSquare(), bag:getID()
    if not sq then return false end
    local state, now = floorState(p, id)
    local m = {id = id, kind = bag:getFullType(), x = sq:getX(), y = sq:getY(), z = sq:getZ()}
    if floorBag(p, m) ~= bag then state.ready = false return false end
    -- Reopening while a write is in flight must not replace its ticket.
    if read and state.write and now - state.request < 10000 then return true end
    N.lastFloor = math.max((N.lastFloor or 0) + 1, now)
    m.n, state.request, state.write = N.lastFloor, N.lastFloor, not read
    if read then
        m.read, state.ready = true, false
        if not fresh then m.have = templateRevision(templateOf(bag)) end
    else
        m.v = tpl or "-"
        N.flush()
    end
    sendEdits(p, "items", {list = {}, floor = m})
    return true
end

-- Viewpoint builds for search order without opening a grid. Neither
-- that pass nor an opening grid should commit unverified auto-places.
function N.floorPreview(container, player, view, key)
    local entry = floorStates[key]
    -- Ordinary grids need no Java calls.
    if not entry and (view or string.sub(key, 1, 1) ~= "i") then return false end
    local bag = container:getContainingItem()
    if not bag or not bag.getWorldItem or not bag:getWorldItem() or not N.mp() then return false end
    if not view and not KnoxGrid.liveGrids[container] then return true end
    local state = entry and entry[player:getOnlineID()]
    return not state or not state.ready
end

local function receiveLayout(m)
    local p = getSpecificPlayer(0)
    if not p or not KnoxNestedTransfer or not int(m.id, -2147483648, 2147483647) then return end
    local state = floorState(p, m.id)
    local saved = m.n and state.write
    if m.n then
        if m.n ~= state.request then return end
        state.request, state.write = nil, nil
        if m.failed then
            if saved and HaloTextHelper then HaloTextHelper.addBadText(p, getText("IGUI_Knox_Order_LayoutFailed")) end
            return
        end
    end
    local bag = floorBag(p, m)
    if not bag or not int(m.rev, 1, 9007199254740991) or m.rev < state.revision
            or (not m.n and m.rev == state.revision) then return end
    if m.same then
        -- A native packet can replace the local item during this read.
        if templateRevision(templateOf(bag)) ~= m.rev then N.floorLayout(bag:getInventory(), true, nil, true) return end
    else
        local tpl = m.v ~= "-" and layouts({main = m.v})
        if m.v ~= "-" and not (tpl and tpl.main) then return end
        applyTemplate(bag, tpl and tpl.main or nil, m.rev)
    end
    state.ready, state.revision = true, m.rev
    if KnoxOrder and KnoxOrder.floorChanged then KnoxOrder.floorChanged(bag:getInventory(), saved) end
end

--- Where a thing lies, for the server to find it: {p = true} - on the player (any
--- depth), or {x, y, z} - the square of the container it is in (or of the bag
--- lying on the ground it is in). nil - nowhere the server could look: lying on
--- the ground itself (the floor is no container on the server - its places stay
--- the client's own).
function N.refOf(item, player)
    local c = item:getContainer()
    if not c or not player then return nil end
    local outer = c:getOutermostContainer() or c
    if outer == player:getInventory() then return {p = true} end
    local sq
    local outerBag = outer:getContainingItem()
    local world = outerBag and outerBag:getWorldItem()
    if world then
        -- On B42 the bag on the ground is its own outermost container
        -- when there is no UI floor list (MP audit, 2026-12-30).
        sq = world:getSquare()
    elseif outer:getType() == "floor" then
        -- in a bag lying on the ground: by that bag
        local bag, cc = nil, c
        for _ = 1, 16 do
            local holder = cc and cc:getContainingItem()
            if not holder then break end
            bag = holder
            cc = holder:getContainer()
            if cc == outer then break end
        end
        if not bag or bag == item then return nil end
        local wi = bag:getWorldItem()
        sq = wi and wi:getSquare()
    else
        sq = outer:getSourceGrid()
        if not sq then
            local parent = outer:getParent()
            sq = parent and parent.getSquare and parent:getSquare()
        end
        if not sq and outer.getVehiclePart then
            local part = outer:getVehiclePart()
            local v = part and part:getVehicle()
            sq = v and v:getSquare()
        end
    end
    if not sq then return nil end
    return {x = sq:getX(), y = sq:getY(), z = sq:getZ()}
end

--- The thing's field `key` has just been written here: tell the server (in a game
--- with others; alone nothing). `auto`: the grid found the place by itself.
function N.itemChanged(item, key, auto, batch)
    if not N.mp() or not N.FIELDS[key] then return end
    -- writeItemPlace follows each confirmation with a clear. On a
    -- negotiated connection it is already part of the preceding edit.
    if key == "knoxP" and auto and stream and not item:getModData().knoxP then
        local id = item:getID()
        local confirmed = N.out[id .. "|knox"]
        if confirmed and confirmed.pending then forgetRequest(id) return end
    end
    local player = getSpecificPlayer(0)
    local ref = player and N.refOf(item, player)
    if not ref then return end
    local data = item:getModData()
    local value = wire(key, data[key])
    if value == nil then return end   -- invalid data is not a request to delete
    local id = item:getID()
    local slot = id .. "|" .. key
    local e = N.out[slot]
    if not e then
        e = {}
        N.out[slot] = e
        table.insert(N.outOrder, slot)
    end
    e.id, e.k, e.p, e.x, e.y, e.z = id, key, ref.p, ref.x, ref.y, ref.z
    e.withMove = nil
    e.v = value
    -- (a place the player picked, waiting with one the grid found: the player's goes)
    if not auto then e.manual = true end
    e.a = (auto and not e.manual) and 1 or nil
    if key == "knox" then
        if e.a and type(value) == "table" and type(data.knoxP) == "table" and data.knoxP.k == value.k then
            e.pending = samePlace(value, data.knoxP) and value or place(data.knoxP)
            local seq = issued[id]
            e.seq = seq and e.pending and samePlace(bySequence[seq][id], e.pending) and seq or nil
        elseif not e.a or type(value) ~= "table" or (e.pending and e.pending.k ~= value.k) then
            -- A manual choice replaced the confirmation in this tick.
            -- Restore just its clear, without scheduling another move.
            if e.pending and stream and not data.knoxP then N.itemChanged(item, "knoxP") end
            e.pending, e.seq = nil, nil
        end
    elseif key == "knoxP" then
        local cell = value == "-" and N.out[id .. "|knox"]
        e.seq = value == "-" and (issued[id] or (cell and cell.seq)) or nil
        e.cell = e.a and cell or nil
        forgetRequest(id)
    end
    -- the place a thing is dropped at must be on the server before the thing is
    -- moved there: at once, not with the next tick
    -- writePending flushes the entire stack before a transfer starts.
    if key == "knoxP" and e.v ~= "-" and not batch then N.flush() end
end

-- KnoxGrid.setStackId queues a change before the player drops the tile.
-- An addressed nested transfer carries it atomically, including a split
-- across several batches. A later manual change can still reuse the slot.
function N.stackWithMove(item)
    local e = N.out[item:getID() .. "|knoxS"]
    if e then e.withMove = true end
end

--- Send what is waiting (in parts of N.MAX_ITEMS).
function N.flush()
    if #N.outOrder == 0 then return end
    local player = getSpecificPlayer(0)
    if not player or not sendClientCommand then
        N.out, N.outOrder = {}, {}
        return
    end
    local batch = {}
    for _, slot in ipairs(N.outOrder) do
        local e = N.out[slot]
        -- Confirm and clear in one edit, even across a packet boundary.
        -- Until the handshake, also send the clear for older servers. A
        -- modern receiver ignores that companion (d = 1 on a clear).
        local companion = e and e.cell and e.cell.pending
        if e and not e.withMove and not (companion and stream) then
            if e.k == "knoxP" and e.v ~= "-" and sequence and (stream or not N.ready) then
                remember(e.id, e.v)
            end
            local d = e.pending and (e.pending == e.v and 1 or e.pending) or nil
            table.insert(batch, {id = e.id, k = e.k, v = e.v, p = e.p and 1 or nil, x = e.x, y = e.y, z = e.z,
                a = e.a, c = e.seq, d = companion and 1 or d})
            -- At most one full layout alongside normal place changes.
            if #batch >= N.MAX_ITEMS or e.k == "knoxT" then
                sendEdits(player, "items", {list = batch})
                batch = {}
            end
        end
    end
    if #batch > 0 then sendEdits(player, "items", {list = batch}) end
    N.out, N.outOrder = {}, {}
end

-- Client: the character's own data ----------------------------------------------------
-- Kept by the server; here a copy, filled when the game starts (N.ready), and the
-- changes sent with the next tick.

N.me = {known = {}, seen = {}, locks = {}, order = nil, layout = nil}
N.ready = false
N.delta = nil
local early = {}
local welcome, receivedAt

local function delta()
    N.delta = N.delta or {known = {}, seen = {}, lock = {}}
    return N.delta
end

-- A welcome can take several packets. It describes the character before
-- changes made locally since connection, even those already flushed.
local function edited(key, id)
    if N.ready then return end
    if id == nil then early[key] = true return end
    early[key] = early[key] or {}
    early[key][id] = true
end

function N.isKnown(item)
    return N.me.known[item:getID()] == true
end

function N.setKnown(item)
    local id = item:getID()
    if N.me.known[id] then return end
    N.me.known[id] = true
    table.insert(delta().known, id)
end

--- Has the character searched the container under this key (KnoxGrid.containerKey)?
function N.isSeen(key)
    return key ~= nil and N.me.seen[key] == true
end

function N.setSeen(key, on)
    if not key then return end
    on = on and true or nil
    if N.me.seen[key] == on and (N.ready or (early.seen and early.seen[key])) then return end
    N.me.seen[key] = on
    edited("seen", key)
    delta().seen[key] = on or false
end

function N.isLocked(item)
    return N.me.locks[item:getID()] == true
end

function N.setLocked(item, on)
    local id = item:getID()
    on = on and true or nil
    if N.me.locks[id] == on and (N.ready or (early.locks and early.locks[id])) then return end
    N.me.locks[id] = on
    edited("locks", id)
    delta().lock[id] = on or false
end

--- The order of the inventory column's sections (a list of container keys).
function N.order()
    N.me.order = N.me.order or {}
    return N.me.order
end

function N.orderChanged()
    edited("order")
    delta().order = N.order()
end

--- The layout of the character's pockets (KnoxOrder), or nil.
function N.pocketsLayout()
    return N.me.layout
end

function N.setPocketsLayout(tpl)
    if not N.canSendLayout(tpl) then return false end
    edited("layout")
    N.me.layout = tpl
    delta().layout = tpl or "-"
    return true
end

--- The active container's key (KnoxActions: a worn bag chosen by its header), or nil: the pockets.
function N.activeKey()
    return N.me.active
end

function N.setActiveKey(key)
    edited("active")
    N.me.active = key
    delta().active = key or "-"
end

-- One final value per lock/search per tick, including a quick off -> on
-- (the server processes all offs last). Copy each ID at most once while
-- splitting a long list, never the entire remainder (audit 2026-12-30).
local function splitFlags(flags)
    local yes, no = {}, {}
    for id, on in pairs(flags) do
        local list = on and yes or no
        list[#list + 1] = id
    end
    return yes, no
end

local function part(list, packet, size)
    local start = (packet - 1) * size + 1
    local n = #list
    if start > n then return nil end
    if start == 1 and n <= size then return list end
    local out = {}
    for i = start, math.min(start + size - 1, n) do out[i - start + 1] = list[i] end
    return out
end

--- Send the changes of the character's own data.
function N.flushMe()
    local d = N.delta
    if not d or (life and not N.ready) then return end
    local player = getSpecificPlayer(0)
    if not player or not sendClientCommand then return end
    N.delta = nil
    -- (in parts: a first look at a shop knows hundreds of things)
    local seen, unseen = splitFlags(d.seen)
    local lock, unlock = splitFlags(d.lock)
    local count = math.ceil(math.max(1, #d.known / N.CHUNK, #seen / KEY_CHUNK, #unseen / KEY_CHUNK,
        #lock / N.CHUNK, #unlock / N.CHUNK))
    for i = 1, count do
        local msg = {known = part(d.known, i, N.CHUNK), seen = part(seen, i, KEY_CHUNK), unseen = part(unseen, i, KEY_CHUNK),
            lock = part(lock, i, N.CHUNK), unlock = part(unlock, i, N.CHUNK)}
        if i == 1 then msg.order, msg.layout, msg.active = d.order, d.layout, d.active end
        sendEdits(player, "me", msg)
    end
end

-- Client: what the server sends ----------------------------------------------------------

--- The server's sizes: its "Size of bags and pockets" (KnoxFootprint.gridScale)
--- and its knox_overrides.txt lines over the player's own.
N.scale = nil
local configPending, configApplied, configReady = nil, 0, false

function N.applyConfig(args)
    -- Large editor profiles arrive in parts. Never resize the grids on
    -- half a profile, or revert to an older one delivered late.
    if (args.session and args.session ~= session) or (args.life and args.life ~= life) then return end
    local lines = {}
    if args.revision then
        local rev = int(args.revision, 1, 2147483647)
        local parts = int(args.parts, 1, 2147483647)
        local index = parts and int(args.part, 1, parts)
        if not rev or not index or rev <= configApplied or type(args.overrides) ~= "table" then return end
        if not configPending or rev > configPending.rev then
            configPending = {rev = rev, parts = parts, scale = args.scale, n = 0}
        end
        local p = configPending
        if p.rev ~= rev or p.parts ~= parts or p.scale ~= args.scale or p[index] then return end
        p[index], p.n = args.overrides, p.n + 1
        if getTimestampMs then receivedAt = getTimestampMs() end
        if p.n < p.parts then return end
        for i = 1, p.parts do
            for _, line in ipairs(p[i]) do
                if type(line) == "string" then lines[#lines + 1] = line end
            end
        end
        configApplied, configPending = rev, nil
    elseif type(args.overrides) == "table" then
        for _, line in ipairs(args.overrides) do
            if type(line) == "string" then lines[#lines + 1] = line end
        end
    end
    N.scale = int(args.scale, 50, 200)
    if KnoxFootprint and KnoxFootprint.useOverrides then KnoxFootprint.useOverrides(lines) end
    configReady = true
    N.gridLoading = nil
    if N.onChanged then N.onChanged() end
end

local function readIds(list, out, skip)
    if type(list) ~= "table" then return end
    for _, raw in ipairs(list) do
        local id = int(raw, -2147483648, 2147483647)
        if id and not (skip and skip[id]) then out[id] = true end
    end
end

local function applyPart(args)
    -- (added to what is here: marks made since the game started are on their way to the server too)
    readIds(args.known, N.me.known)
    readIds(args.locks, N.me.locks, early.locks)
    if type(args.seen) == "table" then
        for _, k in ipairs(args.seen) do
            if str(k, 120) and not (early.seen and early.seen[k]) then N.me.seen[k] = true end
        end
    end
    if not early.order and type(args.order) == "table" then
        local o = {}
        for _, k in ipairs(args.order) do if type(k) == "string" then table.insert(o, k) end end
        N.me.order = o
    end
    if not early.layout and type(args.layout) == "table" then N.me.layout = args.layout end
    if not early.active and type(args.active) == "string" then N.me.active = args.active end
end

function N.applyMe(args)
    if args.life and args.life ~= life then return end
    if args.session and (args.session ~= session or N.ready) then return end
    if stream or (life and N.lastStream and not args.session) then return end
    -- A delayed fragment must not finish the next welcome. Only publish
    -- a complete snapshot, preserving edits made while it was on the way.
    if args.part then
        local index = int(args.part, 1, 2147483647)
        if not index then return end
        welcome = welcome or {n = 0, hi = 0, stream = args.stream}
        if welcome.stream ~= args.stream or welcome[index] or (welcome.last and index > welcome.last) then return end
        welcome[index], welcome.n = args, welcome.n + 1
        if getTimestampMs then receivedAt = getTimestampMs() end
        if index > welcome.hi then welcome.hi = index end
        if args.last then welcome.last = index end
        if welcome.n ~= welcome.last or welcome.hi ~= welcome.n then return end
        for i = 1, welcome.n do applyPart(welcome[i]) end
    else
        applyPart(args)
        if not args.last then return end
    end
    if life and args.life == life and args.session == session then
        stream = int(args.stream, 1, 9007199254740991)
        if stream then N.lastStream = stream end
    end
    N.ready = true
    early, welcome = {}, nil
    if N.onChanged then N.onChanged() end
end

function N.onServerCommand(module, command, args)
    if module ~= N.MODULE or type(args) ~= "table" then return end
    if command == "config" then N.applyConfig(args)
    elseif command == "me" then N.applyMe(args)
    elseif command == "floorLayout" then receiveLayout(args)
    elseif command == "radioPresets" and KnoxRadioPresets then KnoxRadioPresets.reply(args)
    elseif command == "ignition" and KnoxIgnition then KnoxIgnition.reply(args)
    elseif command == "weaponPart" and KnoxGridView and KnoxGridView.weaponPartsChanged then KnoxGridView.weaponPartsChanged()
    elseif command == "magKnown" and KnoxMagKnown then KnoxMagKnown.confirm(getSpecificPlayer(0), args)
    elseif command == "magOut" and KnoxLoad and KnoxLoad.serverMagOut then KnoxLoad.serverMagOut(args)
    elseif command == "presets" and N.onPresets then N.onPresets(args) end
end

--- B42.23 getAccessLevel() returns the role's display name, including
--- ordinary custom roles. Use the same permission as ISAdminPanelUI.
function N.isAdmin(player)
    if not player then return false end
    if player.getRole and Capability and Capability.SandboxOptions then
        local role = player:getRole()
        return role ~= nil and role:hasCapability(Capability.SandboxOptions) == true
    end
    local lvl = player.getAccessLevel and player:getAccessLevel()
    if type(lvl) ~= "string" then return false end
    lvl = string.lower(lvl)
    return lvl == "admin" or lvl == "moderator"
end

-- Server ---------------------------------------------------------------------------

-- A server stamp belongs to the actual live player, never to the
-- username, personal save or reusable slot. Drop detached player
-- references on the next entry, even on a server with no logout event.
N.receivers = N.receivers or {}
local function receiver(player, birth, ticket)
    local old = N.receivers[player]
    if old then
        if birth < old.birth then return end
        if birth == old.birth then
            if ticket and ticket < old.ticket then return end
            old.ticket = ticket or old.ticket
            return old
        end
    end
    if getPlayerByOnlineID then
        for p in pairs(N.receivers) do
            if p ~= player and getPlayerByOnlineID(p:getOnlineID()) ~= p then N.receivers[p] = nil end
        end
    end
    N.nextStream = (N.nextStream or 0) + 1
    local r = {birth = birth, ticket = ticket or 0, id = N.nextStream, me = {head = 0}, items = {head = 0}}
    N.receivers[player] = r
    return r
end

-- Normal delivery costs one counter per lane. Only an overtaking
-- message needs temporary marks, one per changed field. A late packet
-- can still contain unrelated edits, so a single "last seq" would lose
-- data. Retain neither packets, layouts nor items. Bound the window if
-- a sender skips sequence numbers indefinitely (MP audit, 2026-12-30).
local function receiveEdits(player, lane, args)
    if args.seq == nil and args.stream == nil and args.life == nil then return not N.receivers[player] end -- legacy
    local seq = int(args.seq, 1, 9007199254740991)
    if not seq then return false end
    local r = N.receivers[player]
    if args.stream ~= nil then
        if not r or args.stream ~= r.id then return false end
    else
        local birth = lane == "items" and int(args.life, 1, 9007199254740991)
        if not birth then return false end
        r = receiver(player, birth)
        if not r then return false end
    end
    local q = r[lane]
    if seq <= q.head or (q.ahead and q.ahead[seq]) then return false end
    if not q.ahead then
        if seq == q.head + 1 then q.head = seq return true end
        q.ahead, q.fields, q.trim = {}, {}, q.head
    end
    if seq > q.head + WINDOW then
        q.head = seq - WINDOW
        for n in pairs(q.ahead) do if n <= q.head then q.ahead[n] = nil end end
    end
    q.ahead[seq], q.seq = true, seq
    q.hi = math.max(q.hi or 0, seq)
    return true, q
end

local function latest(q, field, key)
    if not q then return true end
    local marks = q.fields[field]
    if not marks then marks = {} q.fields[field] = marks end
    if marks[key] and marks[key] > q.seq then return false end
    marks[key] = q.seq
    return true
end

local function finishEdits(q)
    if not q then return end
    while q.ahead[q.head + 1] do
        q.head = q.head + 1
        q.ahead[q.head] = nil
    end
    if q.head == q.hi then
        q.ahead, q.fields, q.seq, q.hi, q.trim = nil, nil, nil, nil, nil
    elseif q.head >= q.trim + WINDOW then
        -- New gaps can open while older ones close.
        q.trim = q.head
        for _, marks in pairs(q.fields) do
            for key, n in pairs(marks) do if n <= q.head then marks[key] = nil end end
        end
    end
end

--- The thing with this id in a container of the square (furniture, a body, a car,
--- a bag lying there; any depth), or nil.
local function inSquare(sq, id)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if o.getContainerCount then
            for j = 0, o:getContainerCount() - 1 do
                local c = o:getContainerByIndex(j)
                local it = c and c:getItemWithIDRecursiv(id)
                if it then return it end
            end
        end
    end
    local bodies = sq:getDeadBodys()
    for i = 0, (bodies and bodies:size() or 0) - 1 do
        local c = bodies:get(i):getContainer()
        local it = c and c:getItemWithIDRecursiv(id)
        if it then return it end
    end
    local wobs = sq:getWorldObjects()
    for i = 0, (wobs and wobs:size() or 0) - 1 do
        local item = wobs:get(i):getItem()
        local inv = item and item.getInventory and item:getInventory()
        local it = inv and inv:getItemWithIDRecursiv(id)
        if it then return it end
    end
    local v = sq:getVehicleContainer()
    if v then
        for i = 0, v:getPartCount() - 1 do
            local c = v:getPartByIndex(i):getItemContainer()
            local it = c and c:getItemWithIDRecursiv(id)
            if it then return it end
        end
    end
    return nil
end

--- The thing an entry is about, if the player can reach it.
function N.findItem(player, e)
    local id = int(e.id, -2147483648, 2147483647)
    if not id then return nil end
    if e.p then return player:getInventory():getItemWithIDRecursiv(id) end
    local x, y, z = int(e.x, 0, 100000), int(e.y, 0, 100000), int(e.z, -32, 64)
    if not (x and y and z) then return nil end
    if math.abs(player:getX() - x) > N.REACH or math.abs(player:getY() - y) > N.REACH or math.abs(player:getZ() - z) > 2 then
        return nil
    end
    local cell = getCell()
    -- The supplied square is normally exact. Keep the surrounding lookup
    -- for a moving vehicle, without probing four empty squares first.
    local at = cell:getGridSquare(x, y, z)
    local found = at and inSquare(at, id)
    if found then return found end
    for dx = -1, 1 do
        for dy = -1, 1 do
            local sq = (dx ~= 0 or dy ~= 0) and cell:getGridSquare(x + dx, y + dy, z)
            local it = sq and inSquare(sq, id)
            if it then return it end
        end
    end
    return nil
end

local function requestStamp(p)
    local stamp = type(p) == "table" and getmetatable(p)
    if type(stamp) == "table" and type(stamp.knoxSeq) == "number" then return stamp end
end

-- A confirmation does two jobs with independent ordering. A later
-- manual move can supersede its cell without canceling its receipt.
-- An overtaking receipt must also retire its own missing request when
-- someone else's newer pending drop is protected (audit, 2026-12-30).
local function cellOrder(q, sender, id, e, v, cur, p)
    local wanted = type(p) == "table" and p
    local occupied = type(cur) == "table" and cur.k == v.k and not (wanted and wanted.k == v.k)
    local confirm = e.d == 1 and v or type(e.d) == "table" and e.d.k == v.k and e.d
    if not confirm then return occupied end
    local stamp = sender and e.c and requestStamp(wanted)
    local prior = q and q.fields.knoxP
    if prior and prior[id] and prior[id] > q.seq then
        -- A second request (or cancellation) got here first. Keep it
        -- untouched, but the first transfer may still need its final
        -- position, for example if the second one was canceled.
        local own = not wanted or (stamp and stamp.knoxStream == sender.id)
        return not (own and int(e.c, 1, q.seq - 1))
    end
    local missing = q and int(e.c, q.head + 1, q.seq - 1)
    local overtook = missing and not q.ahead[missing]
    local match
    if wanted then
        match = samePlace(confirm, wanted)
        if stamp then
            match = stamp.knoxStream == sender.id and ((stamp.knoxSeq == e.c and match)
                or (overtook and stamp.knoxSeq < missing))
        end
    else
        -- An observer's automatic rebuild must never roll back a manual
        -- cell. Only a gap for this exact sender's request is evidence.
        match = not occupied or overtook
    end
    if q and (match or overtook) then latest(q, "knoxP", id) end
    return not match, match and wanted
end

-- Layouts are read only on opening a ground bag. A version match keeps
-- a large layout out of repeat reads. Notify only players who can open
-- the bag now; those who approach later check it on their own opening.
local function serverLayout(player, q, m)
    if not KnoxNestedTransfer or not sendServerCommand or not int(m.id, -2147483648, 2147483647)
            or not int(m.n, 1, 9007199254740991) or getPlayerByOnlineID(player:getOnlineID()) ~= player then return 0 end
    local bag = not player:isAsleep() and floorBag(player, m)
    local read = m.read == true
    local raw = m.v
    if read then raw = bag and templateOf(bag) or nil end
    local rev = read and templateRevision(raw)
    local same = rev and m.have == rev
    local value = bag and not same and type(raw) == "table" and layouts({main = raw})
    local tpl = value and value.main
    if not bag or (not same and not tpl and not (read and raw == nil) and raw ~= "-")
            or (not read and not latest(q, "knoxT", m.id)) then
        sendServerCommand(player, N.MODULE, "floorLayout", {id = m.id, n = m.n, failed = true})
        return 0
    end
    if not rev then
        N.floorRevision = math.max((N.floorRevision or 0) + 1, getTimestampMs())
        rev = N.floorRevision
        if read then
            if tpl and not getmetatable(raw) then setmetatable(raw, {knoxLayout = rev}) end
        else
            applyTemplate(bag, tpl, rev)
        end
    end
    local out = {id = m.id, kind = m.kind, x = m.x, y = m.y, z = m.z, n = m.n, rev = rev}
    if same then out.same = true else out.v = tpl or "-" end
    sendServerCommand(player, N.MODULE, "floorLayout", out)
    if not read then
        out.n = nil
        local players = getOnlinePlayers()
        for i = 0, players:size() - 1 do
            local other = players:get(i)
            if other ~= player and not other:isDead() and not other:isAsleep() and KnoxNestedTransfer.onGround(other, bag) then
                sendServerCommand(other, N.MODULE, "floorLayout", out)
            end
        end
    end
    return 1
end

--- A player's entries: written on the things, sent to the players near.
function N.serverItems(player, args)
    local list = type(args) == "table" and args.list
    if type(list) ~= "table" or not player or player:isDead() then return 0 end
    local accept, q = receiveEdits(player, "items", args)
    if not accept then return 0 end
    if type(args.floor) == "table" and not list[1] then
        local count = serverLayout(player, q, args.floor)
        finishEdits(q)
        return count
    end
    local touched, bags, done = {}, {}, 0
    local X, inv = KnoxNestedTransfer, player:getInventory()
    local sender, stamp = N.receivers[player]
    local previous, found
    for i, e in ipairs(list) do
        if i > N.MAX_ITEMS then break end
        if type(e) == "table" and N.FIELDS[e.k] and not (e.k == "knoxP" and e.a and e.d == 1 and e.v == "-") then
            -- A tile usually sends its place and its stack together. The
            -- lookup is stable within this synchronous metadata-only pass.
            if not previous or e.id ~= previous.id or e.p ~= previous.p
                    or e.x ~= previous.x or e.y ~= previous.y or e.z ~= previous.z then
                previous, found = e, N.findItem(player, e)
            end
            local item = found
            local v = item and N.accept(e.k, e.v)
            if item and v ~= false then
                -- A bag in furniture, on a body, or deeper than B42's native
                -- address in a car or dropped bag has no network index.
                -- Resolve it again from the same root as a timed transfer.
                local root, top, owner
                local c = item:getContainer()
                if not e.p and X and c and c:getContainingItem() then
                    local path
                    root, path, top = X.address(c, inv)
                    owner = root and X.owner(player, root)
                    if not owner or root == inv or X.resolve(root, path) ~= c then
                        v = false
                    elseif not X.needsPath(root, path, inv) then
                        top = nil
                    elseif not top then
                        v = false
                    end
                end
                local md = item:getModData()
                local cur = md[e.k]
                local id = q and item:getID()
                local keep, clear
                if e.k == "knox" and v and e.a then
                    keep, clear = cellOrder(q, sender, id, e, v, cur, md.knoxP)
                end
                -- The square lookup includes neighbours for moving cars.
                -- An old shelf's cell must not overwrite a confirmed cell
                -- after a transfer to the next shelf. knoxP is deliberately
                -- addressed to a future container.
                if not keep and e.k == "knox" and v and type(cur) == "table" and cur.k ~= v.k
                        and c and KnoxGrid and cur.k == KnoxGrid.containerKey(c, player, true) then keep, clear = true, nil end
                local write = v ~= false and not keep and (not q or latest(q, e.k, id))
                if write and sender and e.k == "knoxP" then
                    if v then
                        -- One stamp per packet, shared by all its fresh
                        -- cells. Saves and packets serialize fields only.
                        -- No references to players or items.
                        if not stamp then stamp = {knoxStream = sender.id, knoxSeq = tonumber(args.seq)} end
                        setmetatable(v, stamp)
                    elseif e.c then
                        local prior = requestStamp(cur)
                        if prior then
                            -- A cancellation can also overtake the drop.
                            write = prior.knoxStream == sender.id and int(e.c, prior.knoxSeq, tonumber(args.seq) - 1) ~= nil
                        end
                    end
                end
                if write or clear then
                    if write then md[e.k] = v end
                    if clear then md.knoxP = nil end
                    if top then
                        -- The move publishes the pending cell and stack with
                        -- the item. Publish manual rearrangements once per
                        -- bag, never echo a grid rebuild back to itself.
                        if not e.a and e.k ~= "knoxP" then
                            local old = bags[item]
                            if not old or old[3] == "knoxS" then bags[item] = {root, top, e.k, owner} end
                        end
                    elseif not e.p then
                        -- The owner wrote this before sending it. B42's syncItemModData
                        -- broadcasts to every neighbour, even for carried bags they do
                        -- not have. 178 exceptions for 178 nails in MP (2026-12-30).
                        -- The server copy travels with the item on its next move.
                        touched[item] = true
                    end
                    done = done + 1
                end
            end
        end
    end
    finishEdits(q)
    if syncItemModData then
        for item in pairs(touched) do syncItemModData(player, item) end
    end
    local sent = {}
    for item, entry in pairs(bags) do
        local root, top, key = entry[1], entry[2], entry[3]
        if not sent[top] and not (key == "knoxS" and item:getModData().knoxP) then
            sent[top] = true
            X.publish(root, top, entry[4])
        end
    end
    return done
end

-- Keep the existing world's keys. Neither an uninitialised descriptor nor
-- an ambiguous account/name boundary may select somebody else's record.
local function personalKey(player)
    local name = player:getUsername()
    local desc = player:getDescriptor()
    if not desc or not name or name == "" or string.find(name, "|", 1, true) then return nil end
    local first, last = desc:getForename() or "", desc:getSurname() or ""
    if (first == "" and last == "") or string.find(first, "|", 1, true) or string.find(last, "|", 1, true) then return nil end
    return name .. "|" .. first .. " " .. last
end

-- Dedicated B42.23 fires OnCharacterDeath from IsoGameCharacter.OnDeath
-- before IsoPlayer.OnDeath returns. OnPlayerDeath is local only. Clear
-- exactly this life even when the next survivor has the very same name.
local function characterDeath(player)
    if not N.server() or not ModData or not player or not instanceof(player, "IsoPlayer") then return end
    if instanceof(player, "IsoAnimal") or not player:isDead() then return end
    N.receivers[player] = nil
    local who = personalKey(player)
    if who then ModData.getOrCreate("KnoxPersonal")[who] = nil end
end

function N.storeOf(player)
    if not ModData or not player or player:isDead() then return nil end
    local who = personalKey(player)
    if not who then return nil end
    local all = ModData.getOrCreate("KnoxPersonal")
    local s = all[who]
    if type(s) ~= "table" then
        s = {known = {}, seen = {}, locks = {}, n = 0}
        all[who] = s
    else
        if type(s.known) ~= "table" then s.known, s.n = {}, 0 end
        if type(s.seen) ~= "table" then s.seen = {} end
        if type(s.locks) ~= "table" then s.locks = {} end
        if type(s.n) ~= "number" then
            s.n = 0
            for _ in pairs(s.known) do s.n = s.n + 1 end
        end
    end
    return s
end

function N.serverMe(player, args)
    if type(args) ~= "table" or not player or player:isDead() then return end
    local accept, q = receiveEdits(player, "me", args)
    if not accept then return end
    local s = N.storeOf(player)
    if not s then finishEdits(q) return end
    local function ids(list, f)
        if type(list) ~= "table" then return end
        for i, id in ipairs(list) do
            if i > N.CHUNK then break end
            id = int(id, -2147483648, 2147483647)
            if id then f(id) end
        end
    end
    local function keys(list, f)
        if type(list) ~= "table" then return end
        for i, k in ipairs(list) do
            if i > N.CHUNK then break end
            k = str(k, 120)
            if k then f(k) end
        end
    end
    ids(args.known, function(id)
        if not s.known[id] then
            s.known[id] = true
            s.n = (s.n or 0) + 1
        end
    end)
    -- (a character that has seen a town: let go of, as the client's cache does)
    if (s.n or 0) > N.KNOWN_MAX then s.known, s.n = {}, 0 end
    keys(args.seen, function(k) if latest(q, "seen", k) then s.seen[k] = true end end)
    keys(args.unseen, function(k) if latest(q, "seen", k) then s.seen[k] = nil end end)
    ids(args.lock, function(id) if latest(q, "locks", id) then s.locks[id] = true end end)
    ids(args.unlock, function(id) if latest(q, "locks", id) then s.locks[id] = nil end end)
    if type(args.order) == "table" and latest(q, "profile", "order") then
        local o = {}
        keys(args.order, function(k) if #o < 64 then table.insert(o, k) end end)
        s.order = o
    end
    if args.layout == "-" and latest(q, "profile", "layout") then
        s.layout = nil
    elseif type(args.layout) == "table" then
        local l = layouts({pockets = args.layout})
        if l and latest(q, "profile", "layout") then s.layout = l.pockets end
    end
    if type(args.active) == "string" and #args.active <= 200 and latest(q, "profile", "active") then
        if args.active == "-" then s.active = nil else s.active = args.active end
    end
    finishEdits(q)
end

--- The server's sizes: knox_server.txt ("grid.scale = 100") and its
--- knox_overrides.txt (as a player's, read again when a player comes in).
local SERVER_FILE = "knox_server.txt"

local function readLines(name)
    local out = {}
    local r = KnoxStorage.reader(name)
    if not r then return nil end
    local line = r:readLine()
    while line do
        table.insert(out, line)
        line = r:readLine()
    end
    r:close()
    return out
end

function N.serverConfig()
    local scale = 100
    local lines = readLines(SERVER_FILE)
    if not lines then
        local w = KnoxStorage.writer(SERVER_FILE)
        if w then
            w:write("# Knox Inventory on this server. The same for every player:\r\n")
            w:write("#   grid.scale  the size of bags and pockets, 50..200 (% of Knox's own; players' own setting is not used here)\r\n")
            w:write("# Item sizes of the server's own: knox_overrides.txt next to this file (as a player's).\r\n")
            w:write("grid.scale = 100\r\n")
            w:write("# Own music of the car radio, heard by the players near the car (KnoxMusicNet):\r\n")
            w:write("#   music.share     1 on, 0 off (each player's music for themselves only)\r\n")
            w:write("#   music.files     1: a file another player lacks is sent through the server; 0: heard only by those who have it\r\n")
            w:write("#   music.max_mb    the largest file sent, MB\r\n")
            w:write("#   music.rate_kb   the speed of one file going to one player, KB/s\r\n")
            w:write("#   music.total_kb  all the music the server sends at once, KB/s\r\n")
            w:write("#   music.cache_mb  the files the server keeps in memory, MB\r\n")
            w:write("# Every part of a file is a line of the server's cmd log; ClientCommandFilter -KnoxMusic.up leaves them out.\r\n")
            w:write("music.share = 1\r\nmusic.files = 1\r\nmusic.max_mb = 15\r\nmusic.rate_kb = 128\r\nmusic.total_kb = 512\r\nmusic.cache_mb = 64\r\n")
            w:close()
        end
    else
        for _, l in ipairs(lines) do
            local v = string.match(l, "^%s*grid%.scale%s*=%s*(%d+)")
            if v then scale = int(v, 50, 200) or 100 end
        end
    end
    -- the server's presets in use, its knox_overrides.txt over them (comments and the
    -- display switch stay home): every item's whole line
    local store = N.serverStore()
    local hand = {}
    for _, l in ipairs(readLines("knox_overrides.txt") or {}) do
        if not string.find(l, "^%s*#") and not string.find(l, "^%s*$") and not string.find(l, "^%s*show_ids") then
            table.insert(hand, l)
        end
    end
    local overrides = KnoxPresets and KnoxPresets.effectiveLines(store, hand) or hand
    return {scale = scale, overrides = overrides}
end

-- B42 writes a table's numeric keys as typed doubles and its strings as
-- UTF-8. Stay below the native 1,000,000-byte command buffer even for a
-- Unicode profile. A single overlong line cannot be sent by putUTF.
local COMMAND_LIMIT = 960000
local function lineCost(line)
    if type(line) ~= "string" or #line > 10922 or string.find(line, "[\r\n]") then return nil end
    return 12 + #line * 3
end

local function sendConfig(player, ticket, birth)
    local config = N.serverConfig()
    N.configRevision = (N.configRevision or 0) + 1
    local parts, chunk, size = {}, {}, 0
    for _, line in ipairs(config.overrides) do
        local cost = lineCost(line)
        if cost then
            if #chunk >= N.CHUNK or size + cost > COMMAND_LIMIT then
                parts[#parts + 1], chunk, size = chunk, {}, 0
            end
            chunk[#chunk + 1], size = line, size + cost
        else
            print("[Knox] invalid or oversized server override")
        end
    end
    parts[#parts + 1] = chunk
    for i, lines in ipairs(parts) do
        local msg = {scale = config.scale, overrides = lines, revision = N.configRevision,
            part = i, parts = #parts, session = ticket, life = birth}
        if player then sendServerCommand(player, N.MODULE, "config", msg)
        else sendServerCommand(N.MODULE, "config", msg) end
    end
end

-- The server's presets (KnoxPresets), read once, and again when an admin sends them.
local presetStore, presetVersion
function N.serverStore()
    if not KnoxPresets then return nil end
    if presetStore then return presetStore end
    if KnoxFootprint and KnoxFootprint.loadDefaults and not KnoxFootprint.defaultsRead then
        KnoxFootprint.loadDefaults()
        KnoxFootprint.defaultsRead = true
    end
    local ok, store = pcall(KnoxPresets.loadLocal)
    if not ok then
        store = {list = {}, blocked = true}
    elseif not store then
        local ok2, made = pcall(KnoxPresets.migrate)
        store = ok2 and made or {list = {}, blocked = true}
    end
    presetStore = store
    -- This revision belongs to the files, independent of how often
    -- another player connects and is sent the effective sizes.
    presetVersion = getTimestampMs and getTimestampMs() or 1
    return store
end

-- The editor sends whole files. Never truncate a file or drop a malformed
-- row, which could make a failed save look like a successful deletion.
local function presetLines(lines, size)
    if type(lines) ~= "table" or #lines == 0 then return nil end
    local n = 0
    for i, line in pairs(lines) do
        local cost = lineCost(line)
        if not cost or type(i) ~= "number" or i < 1 or i > #lines or i ~= math.floor(i) then return nil end
        n, size = n + 1, size + cost
        if size > COMMAND_LIMIT then return nil end
    end
    if n == #lines then return size end
end

local function presetPacket(index, files)
    if not KnoxPresets or type(files) ~= "table" then return false end
    local size = presetLines(index, 0)
    if not size then return false end
    for file, lines in pairs(files) do
        if not KnoxPresets.validFile(file) or not lineCost(file) then return false end
        size = presetLines(lines, size + lineCost(file))
        if not size then return false end
    end
    return true
end

function N.putPresets(player, index, files, request, version)
    if not player or not sendClientCommand or not presetPacket(index, files) then return false end
    sendClientCommand(player, N.MODULE, "presetsPut", {index = index, files = files, request = request, version = version})
    return true
end

local function presetFailed(player, request, conflict)
    sendServerCommand(player, N.MODULE, "presets", {saveFailed = true, request = request, conflict = conflict})
end

local function presetReply(store, request)
    if not store or store.blocked then return nil end
    local files = {}
    for _, p in ipairs(store.list) do files[p.file] = KnoxPresets.text(p) end
    local index = KnoxPresets.indexLines(store)
    if presetPacket(index, files) then return {index = index, files = files, request = request, version = presetVersion} end
end

local function alreadySaved(current, reply)
    if not KnoxPresets.sameLines(KnoxPresets.indexLines(current), reply.index) then return false end
    for _, p in ipairs(current.list) do
        if not KnoxPresets.sameLines(KnoxPresets.text(p), reply.files[p.file]) then return false end
    end
    return true
end

--- An admin's editor asks for the server's presets: the index and each file's lines.
function N.serverPresetsGet(player, request)
    if not N.isAdmin(player) then return presetFailed(player, request) end
    local reply = presetReply(N.serverStore(), request)
    if not reply then return presetFailed(player, request) end
    sendServerCommand(player, N.MODULE, "presets", reply)
end

--- An admin saved the server's presets: written here, then every player gets the sizes anew.
function N.serverPresetsPut(player, args)
    local request = type(args) == "table" and int(args.request, 0, 9007199254740991) or nil
    if not N.isAdmin(player) or type(args) ~= "table" or not presetPacket(args.index, args.files) then
        return presetFailed(player, request)
    end
    local current = N.serverStore()
    if not current or current.blocked then return presetFailed(player, request) end
    local files = {}
    for _, l in ipairs(args.index) do
        local file = KnoxPresets.indexEntry(l)
        if file then
            files[file] = args.files[file]
            -- Older clients may omit an unchanged file. Only a preset
            -- already in the current store can be reused here.
            if not files[file] then
                local previous = KnoxPresets.find(current, file)
                if not previous then return presetFailed(player, request) end
                files[file] = KnoxPresets.text(previous)
            end
        end
    end
    for file in pairs(args.files) do
        if not files[file] then return presetFailed(player, request) end
    end
    local store = KnoxPresets.storeFrom(args.index, files)
    if store.blocked then return presetFailed(player, request) end
    -- Check the actual files we would save and send back. A damaged
    -- index with just blanks or an edit line must not delete all files.
    local reply = presetReply(store, request)
    if not reply then return presetFailed(player, request) end
    if #store.list == 0 and not KnoxPresets.sameLines(args.index, reply.index) then return presetFailed(player, request) end
    -- Two admins can both have the whole store open. A stale copy would
    -- also delete every file created since it opened (author, 2026-12-30).
    -- A retry after a lost confirmation can be acknowledged without writing.
    if alreadySaved(current, reply) then
        sendServerCommand(player, N.MODULE, "presets", reply)
        return
    end
    if args.version ~= presetVersion then return presetFailed(player, request, true) end
    -- Standalone exports are not in the index the admin downloaded.
    for _, p in ipairs(store.list) do
        if not KnoxPresets.find(current, p.file) then
            local prior = KnoxPresets.readLines(KnoxPresets.DIR .. p.file)
            if prior and #prior > 0 and not KnoxPresets.sameLines(prior, reply.files[p.file]) then
                return presetFailed(player, request)
            end
        end
    end
    local gone = {}
    for _, p in ipairs(current.list) do
        if not KnoxPresets.find(store, p.file) then gone[p.file] = true end
    end
    if not KnoxPresets.saveLocal(store, nil, gone) then return presetFailed(player, request) end
    presetStore = store
    presetVersion = presetVersion + 1
    reply.version = presetVersion
    print("[Knox] presets of the server changed by " .. tostring(player:getUsername()))
    sendConfig()
    sendServerCommand(player, N.MODULE, "presets", reply)
end

--- The server's own music settings (knox_server.txt, music.*; KnoxMusicNet), each
--- kept in its bounds, the defaults for a line not there.
N.MUSIC = {share = 1, files = 1, max_mb = 15, rate_kb = 128, total_kb = 512, cache_mb = 64}
local MUSIC_BOUNDS = {share = {0, 1}, files = {0, 1}, max_mb = {1, 50}, rate_kb = {8, 2048}, total_kb = {16, 8192}, cache_mb = {8, 1024}}

function N.serverMusic()
    local m = {}
    for k, v in pairs(N.MUSIC) do m[k] = v end
    for _, l in ipairs(readLines(SERVER_FILE) or {}) do
        local k, v = string.match(l, "^%s*music%.([%a_]+)%s*=%s*(%d+)")
        local b = k and MUSIC_BOUNDS[k]
        if b then m[k] = int(v, b[1], b[2]) or m[k] end
    end
    -- (the cache holds at least one file of the largest, as base64)
    m.cache_mb = math.max(m.cache_mb, math.ceil(m.max_mb * 1.4))
    return m
end

--- A player has come in: the sizes, then the character's own data, in parts.
function N.serverHello(player, args)
    if not sendServerCommand or not player or player:isDead() then return end
    local ticket = type(args) == "table" and int(args.session, 1, 2147483647) or nil
    local birth = ticket and int(args.life, 1, 9007199254740991)
    local r
    if birth then
        r = receiver(player, birth, ticket)
        if not r then return end
    end
    sendConfig(player, ticket, birth)
    if ticket and args.sizesOnly == true then return end
    local s = N.storeOf(player) or {known = {}, seen = {}, locks = {}}
    local known, seen, locks = {}, {}, {}
    for id in pairs(s.known or {}) do table.insert(known, id) end
    for k in pairs(s.seen or {}) do table.insert(seen, k) end
    for id in pairs(s.locks or {}) do table.insert(locks, id) end
    local count = math.ceil(math.max(1, #known / N.CHUNK, #seen / KEY_CHUNK, #locks / N.CHUNK))
    for i = 1, count do
        local msg = {part = i, session = ticket, life = birth, stream = r and r.id,
            last = i == count or nil, known = part(known, i, N.CHUNK),
            seen = part(seen, i, KEY_CHUNK), locks = part(locks, i, N.CHUNK)}
        if i == 1 then msg.order, msg.layout, msg.active = s.order, s.layout, s.active end
        sendServerCommand(player, N.MODULE, "me", msg)
    end
end

function N.onClientCommand(module, command, player, args)
    if module ~= N.MODULE or not player then return end
    if command == "items" then N.serverItems(player, args)
    elseif command == "me" then N.serverMe(player, args)
    elseif command == "ignition" and KnoxIgnition then KnoxIgnition.server(player, args)
    elseif command == "stove" and KnoxStove then KnoxStove.server(player, args)
    elseif command == "weaponPart" and KnoxWeaponParts then KnoxWeaponParts.server(player, args)
    elseif command == "vehicleBag" and KnoxNestedTransfer and KnoxNestedTransfer.vehicleBag then KnoxNestedTransfer.vehicleBag(player, args)
    elseif command == "radioPresets" and KnoxRadioPresets then KnoxRadioPresets.server(player, args)
    elseif command == "magBag" and KnoxMagKnown then KnoxMagKnown.serverBag(player, args)
    elseif command == "hello" then N.serverHello(player, args)
    elseif command == "presetsGet" then
        local request = type(args) == "table" and int(args.request, 0, 9007199254740991) or nil
        N.serverPresetsGet(player, request)
    elseif command == "presetsPut" then N.serverPresetsPut(player, args) end
end

-- Events ---------------------------------------------------------------------------

-- The character's data is asked for once the character is there (a new one is made
-- after the game has started), again if no answer comes, and anew for a character
-- made after a death (another character, other data).
local helloAt, helloTries = nil, 0
local HELLO_AGAIN_MS, HELLO_TRIES, HELLO_SLOW_MS = 10000, 6, 60000

local function startOver()
    -- A prior character's pending packets and late welcome are not this
    -- one's, including a respawn within the same connection.
    newLife()
    early, welcome = {}, nil
    configPending, configApplied, configReady = nil, 0, false
    N.gridLoading = true
    N.out, N.outOrder = {}, {}
    N.me = {known = {}, seen = {}, locks = {}, order = nil, layout = nil}
    N.ready, N.delta = false, nil
    if KnoxSearch and KnoxSearch.resetCharacter then KnoxSearch.resetCharacter() end
    helloAt, helloTries, receivedAt = nil, 0, nil
end

local function hello()
    if N.ready and configReady and not configPending then return end
    local now = getTimestampMs()
    -- A large welcome can take several seconds. Don't discard a snapshot
    -- that is still arriving, or ask for a broadcast editor update twice.
    if receivedAt and now >= receivedAt and now - receivedAt < HELLO_AGAIN_MS then return end
    local delay = helloTries >= HELLO_TRIES and HELLO_SLOW_MS or HELLO_AGAIN_MS
    if helloAt and now >= helloAt and now - helloAt < delay then return end
    local player = getSpecificPlayer(0)
    if not player or not sendClientCommand or (player.isDead and player:isDead()) then return end
    if not life then
        newLife()
    elseif helloAt and not N.ready then
        session, welcome = session + 1, nil
        N.lastSession = session
    end
    helloAt, helloTries = now, helloTries + 1
    sendClientCommand(player, N.MODULE, "hello", {session = session, life = life, sizesOnly = N.ready or nil})
end

if Events then
    if Events.OnClientCommand then Events.OnClientCommand.Add(N.onClientCommand) end
    if Events.OnServerCommand then Events.OnServerCommand.Add(N.onServerCommand) end
    if Events.OnCharacterDeath then
        -- Replace the dedicated server's own callback on a script reload.
        if N.onCharacterDeath then Events.OnCharacterDeath.Remove(N.onCharacterDeath) end
        N.onCharacterDeath = N.server() and characterDeath or nil
        if N.onCharacterDeath then Events.OnCharacterDeath.Add(N.onCharacterDeath) end
    end
    local function tick()
        if not N.mp() then
            -- A dedicated server has no local OnGameStart.
            if N.server() then Events.OnTick.Remove(tick) end
            return
        end
        hello()
        N.flush()
        N.flushMe()
    end
    if Events.OnTick then Events.OnTick.Add(tick) end
    if Events.OnGameStart then
        Events.OnGameStart.Add(function()
            if N.mp() then
                startOver()
            elseif not N.server() and Events.OnTick then
                Events.OnTick.Remove(tick)   -- (a game alone: nothing to send, ever - 2026-11-06)
            end
        end)
    end
    if Events.OnCreatePlayer then
        Events.OnCreatePlayer.Add(function(playerNum)
            if N.mp() and playerNum == 0 then startOver() end
        end)
    end
end

return KnoxNet
