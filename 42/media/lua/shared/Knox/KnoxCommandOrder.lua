-- Author, 2026-12-30. B42 ClientCommand is reliable, not ordered.
-- Link only rapid controls in one window. No ticks, retries or player refs.
KnoxCommandOrder = KnoxCommandOrder or {}
local O = KnoxCommandOrder
local MAX_LINKS = 32

function O.stamp(window, q, ttl, now, dial)
    now = now or getTimestampMs()
    O.serial = math.max(now, (O.serial or 0) + 1)
    -- Bound the chain at its source too. A long burst on a dial must
    -- never push OFF past the server's last free slot.
    -- In one uninterrupted wheel gesture, only the first and newest
    -- absolute dial settings need a place behind a delayed packet.
    -- Never combine switches, different controls or separate windows.
    local anchor = dial and dial == window.dial and window.anchor or nil
    local more = anchor and anchor ~= window.last
    if window.first and now >= window.at and now - window.at < ttl
            and (more or (window.links or 0) < MAX_LINKS) then
        q.prev = window.last
        q.wheel = anchor
        if not more then window.links = (window.links or 0) + 1 end
    else
        window.first, window.links, q.prev = O.serial, 0, nil
    end
    q.first, q.n = window.first, O.serial
    window.dial, window.anchor = dial, dial and (q.wheel or q.n)
    window.last, window.at = q.n, now
end

local function serial(v)
    return type(v) == "number" and v >= 1 and v <= 9007199254740991 and v == math.floor(v)
end

-- Author, 2026-12-30. Closing a panel does not cancel its packets.
-- Compare the monotone first stamp, even if a newer window arrived
-- first. Nearby appliances have independent queues. Only keep numeric
-- addresses and the server's own connection number, never a player.
-- Do not reset the order on a gap in delivery: a late ON may be
-- precisely the predecessor of an OFF already in the queue.
local function channel(recent, player, q, ttl, now)
    local id = player:getOnlineID()
    local r = KnoxNet and KnoxNet.receivers and KnoxNet.receivers[player]
    local stream = r and r.id
    local user = recent[id]
    if not user or (user.stream and user.stream ~= stream) then
        if getPlayerByOnlineID then
            for who in pairs(recent) do
                if not getPlayerByOnlineID(who) then recent[who] = nil end
            end
        end
        user = {}
        recent[id] = user
    end
    user.stream = stream
    local slot, oldest
    for i, s in ipairs(user) do
        if s.x == q.x and s.y == q.y and s.z == q.z and s.index == q.index then
            if q.first < s.first then return end
            if q.first == s.first then return s end
            slot = i
            break
        end
        if not oldest or s.at < user[oldest].at then oldest = i end
    end
    if not slot then
        if user.before and q.first <= user.before then return end
        if #user >= 8 then
            local old = user[oldest]
            if now >= old.at and now - old.at < ttl * 2 then return end
            if q.first <= old.first then return end
            user.before = math.max(user.before or 0, old.first)
            slot = oldest
        end
    end
    local s = {at = now, count = 0, first = q.first, x = q.x, y = q.y, z = q.z, index = q.index}
    user[slot or #user + 1] = s
    return s
end

-- Only a bounded, validated copy of a delayed control can survive the
-- call. The module checks the target again just before actually using it.
function O.receive(recent, player, q, ttl, copy, apply, wheel)
    if not serial(q.n) or not serial(q.first) or q.first > q.n then return end
    if q.prev == nil then
        if q.n ~= q.first then return end
    elseif not serial(q.prev) or q.prev < q.first or q.prev >= q.n then return end
    if wheel and (not q.prev or not serial(wheel) or wheel < q.first or wheel > q.prev) then return end
    local now = getTimestampMs()
    local s = channel(recent, player, q, ttl, now)
    if not s or (s.last and q.n <= s.last) then return end
    local prev = q.prev
    if wheel and prev ~= s.last then
        -- Earlier packets in this gesture may turn up after the final
        -- stop. The stove will check that our last result still stands.
        if s.last and s.last >= wheel then prev = s.last else prev = wheel end
    end
    if prev and prev ~= s.last then
        local old = s.wait and s.wait[prev]
        if old then
            if not wheel or old.wheel ~= wheel or old.n >= q.n then return end
        elseif (s.last and prev < s.last) or s.count >= MAX_LINKS then return end
        local held = copy(player, q)
        if not held then return end
        held.at, held.n, held.prev, held.wheel = now, q.n, prev, wheel
        s.wait = s.wait or {}
        s.wait[prev] = held
        s.at, s.count = now, s.count + (old and 0 or 1)
        return
    end
    local held
    while q do
        local previous = s.last
        s.at, s.last = now, q.n
        -- Skip an expired dial edit without breaking its successor's
        -- link. Keep power switches ordered until the server can check
        -- the target and current state. Only copy() can set this flag.
        if not held or held.switch or (now >= held.at and now - held.at < ttl) then
            s.result = apply(player, q, now, s.result, previous)
        else
            s.result = nil
        end
        q = s.wait and s.wait[s.last]
        if q then
            held, s.wait[s.last], s.count = q, nil, s.count - 1
            if s.count == 0 then s.wait = nil end
        end
    end
end

return KnoxCommandOrder
