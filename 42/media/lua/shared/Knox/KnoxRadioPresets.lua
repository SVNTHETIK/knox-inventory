-- Author, 2026-12-30. B42.23 RadioDeviceDataState 5 only overwrites
-- or extends the old list. Sending a shorter list leaves the last station
-- behind on the server and every other client. Keep station edits ordered
-- and change only DevicePresets, never the channel, sound or power.
require "Knox/KnoxCommandOrder"

KnoxRadioPresets = KnoxRadioPresets or {}
local P = KnoxRadioPresets
local TTL, MAX = 5000, 64
local function int(n)
    return type(n) == "number" and n >= -2147483648 and n <= 2147483647 and n == math.floor(n)
end

local function label(s)
    return type(s) == "string" and #s <= 256
end

local function title(f)
    local zr = getZomboidRadio and getZomboidRadio()
    local name = zr and zr:getChannelName(f)
    if label(name) and name ~= "" then return name end
    local v = math.floor(f / 100 + 0.5) / 10
    return (v == math.floor(v) and tostring(math.floor(v)) .. ".0" or tostring(v)) .. " MHz"
end

-- The four address fields also identify the command stream. A car's
-- network id can be reused. Pair it with its lock and installed radio.
local function address(w)
    local d = w.device
    if w.kind == "InventoryItem" then
        return {index = d:getID(), kind = d:getFullType()}
    elseif w.kind == "VehiclePart" then
        local car, it = d:getVehicle(), d:getInventoryItem()
        if car and it then
            return {x = car:getId(), y = car:getKeyId(), index = it:getID(), kind = it:getFullType()}
        end
    elseif w.kind == "IsoObject" then
        local sq = d:getSquare()
        if sq then
            return {x = sq:getX(), y = sq:getY(), z = sq:getZ(), index = d:getObjectIndex(), kind = d:getSpriteName() or ""}
        end
    end
end

local function valid(q)
    if type(q) ~= "table" or not int(q.index) or not label(q.kind) then return false end
    if q.x == nil then return q.y == nil and q.z == nil end
    if not int(q.x) or not int(q.y) then return false end
    if q.z == nil then return q.x >= 0 and q.x <= 32767 end
    return int(q.z) and q.index >= 0
end

-- A recipient needn't be operating this set. Only the operator can
-- initiate an edit, with actual access checked again by the server.
local function device(p, q, edit)
    if edit and (not p or p:isDead() or p:isAsleep()) then return end
    local d
    if q.x == nil then
        if not p then return end
        local inv = p:getInventory()
        d = inv and inv:getItemWithIDRecursiv(q.index)
        if not d or not instanceof(d, "Radio") or d:getFullType() ~= q.kind then return end
        if edit and d ~= p:getPrimaryHandItem() and d ~= p:getSecondaryHandItem()
                and d ~= p:getClothingItem_Back() then return end
    elseif q.z == nil then
        if edit and (not p:getVehicle() or p:getVehicle():getId() ~= q.x) then return end
        local car = getVehicleById(q.x)
        if not car or car:getKeyId() ~= q.y or (edit and (p:getVehicle() ~= car or car:getSeat(p) < 0)) then return end
        d = car:getPartById("Radio")
        local it = d and d:getInventoryItem()
        if not it or it:getID() ~= q.index or it:getFullType() ~= q.kind then return end
    else
        local here = edit and p:getCurrentSquare()
        if edit and (not here or p:getVehicle() or here:getZ() ~= q.z
                or math.abs(here:getX() - q.x) > 1 or math.abs(here:getY() - q.y) > 1) then return end
        local sq = getCell():getGridSquare(q.x, q.y, q.z)
        if not sq or (edit and (not here:canReachTo(sq) or not SafeHouse.isSafehouseAllowInteract(sq, p))) then return end
        local objects = sq:getObjects()
        d = q.index < objects:size() and objects:get(q.index)
        if not d or not instanceof(d, "IsoWaveSignal") or d:getSquare() ~= sq or d:getObjectIndex() ~= q.index
                or (d:getSpriteName() or "") ~= q.kind then return end
    end
    local data = d:getDeviceData()
    if data and not data:getIsTelevision() and data:getDevicePresets() then return d, data end
end

-- Preview rapid presses in the window only. A refusal, timeout or lost
-- device cannot leave a local-only station in the game's saved data.
function P.edit(w, remove, f)
    local p = w.player
    if not isClient() or not KnoxTheme.on("devices") or getSpecificPlayer(0) ~= p
            or not KnoxNet.ready or not KnoxNet.lastStream then return false end
    local q = address(w)
    if not valid(q) then return false end
    local d, data = device(p, q, true)
    if not d or d ~= w.device or data ~= w.data then return false end
    local old = w:presets()
    if remove > 0 and (not old[remove] or old[remove].freq ~= f) then return false end
    q.remove, q.freq, q.count, q.stream = remove, f, #old, KnoxNet.lastStream
    if not int(f) or #old > MAX or (remove == 0 and #old >= math.min(w:maxPresets(), MAX)) then return false end
    if remove > 0 and old[remove].entry then q.name = old[remove].name end
    local preview = {}
    for i, e in ipairs(old) do if i ~= remove then preview[#preview+1] = e end end
    if remove == 0 then preview[#preview+1] = {freq=f, name=title(f)} end
    w.stationOrder = w.stationOrder or {}
    KnoxCommandOrder.stamp(w.stationOrder, q, TTL)
    w.stationPlan = {out=preview, n=q.n, untilMs=getTimestampMs()+TTL}
    sendClientCommand(p, "Knox", "radioPresets", q)
    return true
end

local recent = {}
local function copy(p, q)
    if not device(p, q, true) then return end
    return {x=q.x, y=q.y, z=q.z, index=q.index, kind=q.kind, freq=q.freq, name=q.name,
        count=q.count, remove=q.remove, stream=q.stream}
end

local function change(data, list, q)
    if q.count ~= list:size() then return false end
    if q.remove > 0 then
        local e = list:get(q.remove-1)
        if e:getFrequency() ~= q.freq or (q.name and e:getName() ~= q.name) then return false end
        list:remove(e)
    else
        if list:size() >= math.min(MAX, data:getDevicePresets():getMaxPresets())
                or q.freq < data:getMinChannelRange() or q.freq > data:getMaxChannelRange() then return false end
        for i = 0, list:size()-1 do if list:get(i):getFrequency() == q.freq then return false end end
        list:add(PresetEntry.new(title(q.freq), q.freq))
    end
    return true
end

local function apply(p, q, now)
    local _, data = device(p, q, true)
    local list = data and data:getDevicePresets():getPresets()
    local msg = {n=q.n, actor=p:getOnlineID(), stream=q.stream}
    if not list or list:size() > MAX then sendServerCommand(p, "Knox", "radioPresets", msg) return end
    for i = 0, list:size()-1 do
        if not label(list:get(i):getName()) then sendServerCommand(p, "Knox", "radioPresets", msg) return end
    end
    local changed = change(data, list, q)
    P.revision = math.max(now, (P.revision or 0) + 1)
    msg.x, msg.y, msg.z, msg.index, msg.kind = q.x, q.y, q.z, q.index, q.kind
    msg.rev, msg.list = P.revision, {}
    for i = 0, list:size()-1 do
        local e = list:get(i)
        msg.list[i+1] = {freq=e:getFrequency(), name=e:getName()}
    end
    sendServerCommand(p, "Knox", "radioPresets", msg)
    if not changed or q.x == nil then return end
    -- Other players can have the car or world set loaded. The portable
    -- set belongs to its owner and needs no public address or broadcast.
    msg.actor, msg.stream, msg.n = nil, nil, nil
    local online = getOnlinePlayers()
    for i = 0, online:size()-1 do
        local other = online:get(i)
        if other ~= p and other:getRelevantAndDistance(p:getX(), p:getY(), 20) < math.huge then
            sendServerCommand(other, "Knox", "radioPresets", msg)
        end
    end
end

function P.server(p, q)
    if not isServer() or not p or not valid(q) or not int(q.freq) or not int(q.count)
            or q.count < 0 or q.count > MAX or not int(q.remove) or q.remove < 0 or q.remove > q.count
            or (q.name ~= nil and not label(q.name)) or getPlayerByOnlineID(p:getOnlineID()) ~= p then return end
    local r = KnoxNet.receivers and KnoxNet.receivers[p]
    if r and r.id == q.stream then KnoxCommandOrder.receive(recent, p, q, TTL, copy, apply) end
end

-- B42 server replies can overtake one another. Keep a bounded set of
-- revision numbers only, never references to streamed objects or players.
local heard, floor = {}, 0
local function newer(q)
    if type(q.rev) ~= "number" or q.rev <= floor then return false end
    local oldest
    for i, s in ipairs(heard) do
        if s.x == q.x and s.y == q.y and s.z == q.z and s.index == q.index then
            if q.rev <= s.rev then return false end
            s.rev = q.rev
            return true
        end
        if not oldest or heard[oldest].rev > s.rev then oldest = i end
    end
    if #heard >= 64 then
        if q.rev <= heard[oldest].rev then return false end
        floor = heard[oldest].rev
        table.remove(heard, oldest)
    end
    heard[#heard+1] = {x=q.x, y=q.y, z=q.z, index=q.index, rev=q.rev}
    return true
end

function P.reply(q)
    if not isClient() or type(q) ~= "table" then return end
    local p = getSpecificPlayer(0)
    if not p then return end
    local w = KnoxRadioWindow and KnoxRadioWindow.instance
    if q.actor == p:getOnlineID() then
        if not KnoxNet.ready or q.stream ~= KnoxNet.lastStream then return end
        if w and w.stationPlan and w.stationPlan.n == q.n then w.stationPlan = nil end
    elseif q.x == nil then return end
    if not valid(q) or type(q.list) ~= "table" or #q.list > MAX then return end
    local d, data = device(p, q, false)
    if not data then return end
    for i = 1, #q.list do
        local e = q.list[i]
        if type(e) ~= "table" or not label(e.name) or not int(e.freq) then return end
    end
    if not newer(q) then return end
    local list = data:getDevicePresets():getPresets()
    list:clear()
    for _, e in ipairs(q.list) do list:add(PresetEntry.new(e.name, e.freq)) end
    if w and w.device == d then w.presetsOf, w.hoverMark, w.hoverPreset = nil, nil, nil end
    -- A client playing with the stock window still needs the shorter list.
    local all = ISRadioWindow and (q.x and ISRadioWindow.instancesIso or ISRadioWindow.instances)
    local stock = all and all[0]
    if stock and stock.device == d and stock:isVisible() then
        for _, module in ipairs(stock.modules) do
            local tab = module.element.subpanel
            if tab and tab.readPresets and tab.deviceData == data and not tab.presetMode then tab:readPresets() end
        end
    end
end

return KnoxRadioPresets
