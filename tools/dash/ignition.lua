-- Author, 2026-12-30. Two inventories, one physical key. The game is
-- responsible for each transfer and car command. Replies may be delayed,
-- rejected or repeated. Run the actual dashboard, reader and KnoxNet routes.
function verifyIgnition(ok)
    clock = 1798600811368 -- real B42 millisecond counter, beyond signed int32
    local D, I = KnoxDashboard, KnoxIgnition
    local active, asked, reply, action, calls, sends
    local function container(holder)
        local c = {list={}, holder=holder}
        function c:getItems()
            local items = self.list
            return {size=function() return #items end, get=function(_,i) return items[i+1] end}
        end
        function c:getItemWithID(id)
            for _, k in ipairs(self.list) do if k.id == id then return k end end
        end
        function c:getContainingItem() return self.holder end
        function c:isRemoveItemAllowed() return not self.lock end
        function c:isItemAllowed() return not self.reject end
        function c:hasRoomFor() return not self.full end
        function c:haveThisKeyId(id)
            if self.other then return self.other end
            for _, k in ipairs(self.list) do if k.key == id then return k end end
        end
        return c
    end
    local function item(c, id, key)
        local it = {id=id, key=key, c=c, class=key and "Key" or "InventoryContainer"}
        function it:getID() return self.id end
        function it:getKeyId() return self.key end
        function it:getContainer() return self.c end
        function it:getWorldItem() return nil end
        function it:getInventory() return self.inv end
        function it:getFullType() return self.kind or "Base.CarKey" end
        function it:getIsCraftingConsumed() return self.consumed end
        function it:isHidden() return self.hidden end
        if not key then it.inv = container(it) end
        if c then table.insert(c.list, it) end
        return it
    end
    local function actor()
        local p, v = {inv=container(), md={}}, {id=31, key=20}
        p.v = v
        function p:getInventory() return self.inv end
        function p:getModData() return self.md end
        function p:isDead() return self.dead end
        function p:isAsleep() return self.sleep end
        function p:getVehicle() return self.v end
        function v:getId() return self.id end
        function v:getKeyId() return self.key end
        function v:isDriver(chr) return chr == p and not p.passenger end
        function v:isEngineRunning() return self.run end
        function v:isEngineStarted() return self.run end
        function v:isHotwired() return self.hot end
        function v:isKeysInIgnition() return self.ign ~= nil end
        function v:getCurrentKey() return self.ign end
        return p, v
    end
    function isClient() return true end
    function instanceof(it, k) return it.class == k end
    function getVehicleById(id) return active and active.id == id and active end
    function sendClientCommand(p, module, command, a)
        assert(module == "Knox" and command == "ignition")
        asked, sends = a, sends + 1
    end
    function sendServerCommand(p, module, command, a)
        assert(module == "Knox" and command == "ignition")
        reply = a
    end
    ISInventoryTransferUtil = {}
    function ISInventoryTransferUtil.newInventoryTransferAction(p,k,src,dest)
        local a = {item=k, srcContainer=src, destContainer=dest}
        function a:setOnComplete(f, arg) self.cb, self.arg = f, arg end
        function a:isValid() return not self.rejected end
        function a:stop() self.stopped = true end
        return a
    end
    ISTimedActionQueue = {add=function(a) action = a end,
        getTimedActionQueue=function() return {queue={action}} end}
    local d, v, p, outer, ring, bag, k, saved
    local function reset()
        if d then I.cancel(d) end
        p, v = actor()
        saved = {}
        outer = item(p.inv, 41)
        ring = item(outer.inv, 42)
        bag = ring.inv
        k = item(bag, -99, v.key)
        active, asked, reply, action, calls, sends = v, nil, nil, nil, 0, 0
        d = setmetatable({vehicle=v, character=p, shownAt=clock, press={}}, {__index=D})
        D.instance = d
        function d:game(fn)
            if fn ~= "onClickKeys" then return end
            calls = calls + 1
            if v.ign then
                v.ign.c = p.inv
                table.insert(p.inv.list, v.ign)
                v.ign = nil
            else
                v.ign = p.inv:haveThisKeyId(v.key)
                if v.ign then
                    v.ign.c = nil
                    for i, t in ipairs(p.inv.list) do if t == v.ign then table.remove(p.inv.list, i); break end end
                end
            end
        end
    end
    local function finish()
        local a = action
        action = nil
        assert(a and a:isValid())
        local list = a.srcContainer.list
        for i, t in ipairs(list) do if t == a.item then table.remove(list,i); break end end
        a.item.c = nil
        -- B42 can replace the object. The item's persistent ID survives.
        local result = item(a.destContainer, a.item.id, a.item.key)
        a.cb(a.arg)
        return result
    end
    local function answer(reject)
        local other, remote = actor()
        other.md = saved
        local b = item(other.inv, 41)
        item(b.inv, 42)
        remote.id = v.id
        if asked.put then remote.ign = item(nil, reject and -98 or -99, 20)
        else item(other.inv, reject and -98 or -99, 20) end
        active, reply = remote, nil
        KnoxNet.onClientCommand("Knox", "ignition", other, asked)
        active = v
        assert(reply)
        return reply
    end
    local function deliver(a) KnoxNet.onServerCommand("Knox", "ignition", a) end
    local function insert()
        d:act("ign")
        finish()
        deliver(answer())
        assert(v.ign and not I.pending)
    end
    reset()
    local loose = item(outer.inv, -91, v.key)
    ok("same key as SP when a ring precedes a loose duplicate", D.carriedKey(p,v) == loose)
    d:act("ign")
    ok("insertion chooses the hinted loose key", action and action.item == loose)
    reset()
    local stale = item(outer.inv, -91, v.key)
    stale.c = nil
    ok("detached duplicate does not hide a valid key", D.carriedKey(p,v) == k)
    reset()
    ok("MP ignition hint sees a keyring in the backpack", D.carriedKey(p,v) == k)
    d:act("ign")
    ok("MP ignition waits for the game's transfer", action and action.item == k and calls == 0 and not asked)
    local first = action
    d:act("ign")
    ok("only one action on repeated click", action == first)
    local out = finish()
    ok("the actual arrival is inserted once", calls == 1 and v.ign == out and out ~= k and asked and asked.put)
    local a = answer()
    ok("server checks its own ignition before remembering", a.ok and p.md.knoxIgnitionOrigins == nil)
    ok("only confirmed, owned path saved on server", saved.knoxIgnitionOrigins["-99"].path[2] == 42)
    ok("real timestamp confirmation", a.n == clock and a.n > 2147483647)
    deliver(a)
    d:act("ign", true)
    ok("ejected into the pocket until server confirms", not asked.put and calls == 2 and not action and out.c == p.inv)
    deliver(a)
    ok("stale reply ignored", not action and I.pending)
    local b = answer()
    ok("confirmed removal clears the server origin", not saved.knoxIgnitionOrigins["-99"])
    deliver(b)
    local last = action
    deliver(b)
    ok("only one return after duplicate replies", last and action == last and action.destContainer == bag)
    local home = finish()
    ok("key back in its own ring, no duplicate", home.id == -99 and #bag.list == 1 and #p.inv.list == 1
        and not v.ign and not I.pending and calls == 2 and sends == 2)

    reset(); insert(); v.id = 254
    p.md = {knoxIgnitionOrigins={["-99"]=saved.knoxIgnitionOrigins["-99"]}}
    d:act("ign",true); deliver(answer())
    ok("new vehicle network ID after reload", action and action.destContainer == bag and asked.veh == 254)
    reset(); insert(); v.key = 369; d:act("ign",true)
    ok("different lock code never inherits an origin", not action and not I.pending and sends == 1)
    reset(); insert(); p.md = {}; d:act("ign",true)
    ok("another character has no saved origin", not action and not I.pending and sends == 1)
    reset(); v.key, k.key, k.id = -2147483648, -2147483648, -2147483648
    d:act("ign"); finish(); reply = nil
    KnoxNet.onClientCommand("Knox", "ignition", p, asked)
    ok("signed integer lower bounds survive validation", reply and reply.ok)
    asked.n = clock + .5; reply = nil
    KnoxNet.onClientCommand("Knox", "ignition", p, asked)
    ok("fractional timestamp never acknowledged", not reply)
    reset(); d:act("ign"); finish(); asked.path = {41,55}; deliver(answer())
    ok("unowned bag rejected by server", not I.pending and not saved.knoxIgnitionOrigins)
    reset(); insert(); d:act("ign",true); saved = {}; deliver(answer())
    ok("a client-only marker is insufficient to return the key", not action and not I.pending and p.inv:getItemWithID(-99))

    reset(); d:act("ign"); action:stop()
    ok("cancel calls B42 stop and releases the ticket", action.stopped and not I.pending and calls == 0)
    reset(); d:act("ign"); first = action; action = nil; d:act("ign")
    ok("retry immediately after clearing a queued transfer", action and action ~= first and I.pending.action == action)
    first.cb(first.arg)
    ok("old completion cannot affect the new attempt", calls == 0 and I.pending.action == action)
    action = nil; I.expire(d, clock + 250)
    ok("cleared queue no longer retains the old ticket", not I.pending and k.c == bag)
    reset(); d:act("ign"); p.v = nil
    ok("exit before transfer invalidates it", not action:isValid() and not v.ign)
    reset(); d:act("ign"); p.passenger = true
    ok("seat change invalidates transfer", not action:isValid())
    reset(); d:act("ign"); active = nil
    ok("vehicle unloaded", not action:isValid())
    reset(); d:act("ign"); v.run = true
    ok("engine started", not action:isValid())
    reset(); d:act("ign"); outer.inv.list = {}; item(outer.inv, ring.id)
    ok("replaced bag, even the same ID, invalidates the action", not action:isValid())
    reset(); d:act("ign"); outer.inv.list = {}
    ok("removed keyring invalidates transfer", not action:isValid())
    reset(); d:act("ign"); k.kind = "Other.DuplicateKey"
    ok("changed key type refused", not action:isValid())
    reset(); d:act("ign"); action.cb(action.arg)
    ok("callback without an actual arrival cannot insert a key", calls == 0 and not I.pending)
    reset(); d:act("ign"); p.inv.other = item(nil, 2, v.key); finish()
    ok("a second key that would be picked first blocks insertion", calls == 0 and p.inv:getItemWithID(-99))
    reset(); d:act("ign"); D.hideFor(nil); action.cb(action.arg)
    ok("hidden dashboard cancels a late callback", calls == 0 and not I.pending)
    reset(); d:act("ign"); finish(); deliver(answer(true))
    ok("different server key does not register origin", not I.pending and not p.md.knoxIgnitionOrigins)
    reset(); insert(); d:act("ign",true); deliver(answer(true))
    ok("different returned ID, leave key in pocket", not I.pending and not action and p.inv:getItemWithID(-99))
    reset(); insert(); d:act("ign",true); clock = clock + 5001; deliver(answer())
    ok("delayed reply never triggers a return", not action and calls == 2 and p.inv:getItemWithID(-99))
    reset(); insert(); d:act("ign",true); clock = clock + 5001; I.expire(d, clock)
    ok("lost reply times out without a new click", not I.pending and not action and calls == 2 and sends == 2)
    reset(); insert(); d:act("ign",true); bag.full = true; deliver(answer())
    ok("full keyring leaves it in the pocket", not action and p.inv:getItemWithID(-99))
    reset(); insert(); d:act("ign",true); p.v = nil; deliver(answer())
    ok("exit before reply leaves key in pocket", not action and p.inv:getItemWithID(-99))
    reset(); insert(); d:act("ign",true); outer.inv.list = {}; deliver(answer())
    ok("missing ring before reply", not action and p.inv:getItemWithID(-99))
    reset(); insert(); outer.inv.list = {}; d:act("ign", true)
    ok("removed bag before ejection uses vanilla", sends == 1 and not action and p.inv:getItemWithID(-99))
    reset(); item(p.inv, 1, v.key); d:act("ign")
    ok("pocket key goes through vanilla directly", calls == 1 and not action and not asked and v.ign.id == 1)
    reset(); k.hidden = true; d:act("ign")
    ok("hidden key never moved", not action and not asked)
    reset(); KnoxNet.onClientCommand("Knox", "ignition", p, {put=true, n=0/0})
    ok("malformed confirmation is ignored", not reply)
end
