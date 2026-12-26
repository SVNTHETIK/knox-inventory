-- Optional tools/net/test.ps1 -Stress. Start two actions before either
-- finishes, vary completion and delivery order, and cancel some requests.
-- Every round checks each individual item's owner on all three copies.
function runNestedStress(drawerBox, inDrawer, bag, transfer)
    local seed, rounds, n = 20261226, 10000, 22
    local function random(m)
        seed = (seed * 48271) % 2147483647
        return 1 + seed % m
    end
    local places = {}
    useWorld("S")
    local carriedB = spawn(player1:getInventory(), "Bag", -2110)
    sendAddItemToContainer(player1:getInventory(), carriedB)
    for i = 1, n do
        local v = spawn(inDrawer(), "Nails", -15000 - i)
        v:getModData().external = "Keep-" .. i
        places[i] = 5
    end
    sendReplaceItemInContainer(drawer, drawerBox, drawerBox)
    deliver()

    -- 1-5 world bags, 6-7 pockets, 8-9 carried bags. Bags 2 and 3 share
    -- an outer item: one snapshot when moving between them, otherwise two.
    local top = {1, 2, 2, 4, 5, 6, 7, 8, 9}
    local function bins(role)
        useWorld(role)
        local b = {bag(101), bag(-23), bag(103), cabinet:getItemWithID(-8800):getInventory(), inDrawer()}
        if role ~= "B" then
            b[6] = (role == "S" and player0 or owner):getInventory()
            b[8] = b[6]:getItemWithID(110):getInventory()
        end
        if role ~= "A" then
            b[7] = (role == "S" and player1 or owner):getInventory()
            b[9] = b[7]:getItemWithID(-2110):getInventory()
        end
        return b
    end
    local verifiedCount = 0
    local function verify(role)
        local cs, seen = bins(role), {}
        for bin, c in pairs(cs) do
            local all = c:getItems()
            for j = 0, all:size() - 1 do
                local it = all:get(j)
                local i = -15000 - it:getID()
                if places[i] then
                    assert(places[i] == bin and not seen[i] and it:getContainer() == c
                        and it:getModData().external == "Keep-" .. i, "duplicate, wrong owner or data " .. role .. i)
                    seen[i] = true
                end
            end
        end
        for i = 1, n do
            assert((seen[i] == true) == (cs[places[i]] ~= nil), "missing or leaked item " .. role .. i)
            verifiedCount = verifiedCount + 1
        end
    end

    local function pick(p)
        local i = random(n)
        for j = 1, n do
            local pos = places[i]
            if pos <= 5 or pos == p or pos == p + 2 then return i end
            i = i % n + 1
        end
        error("no item to pick")
    end
    local function plan(role, i, p)
        local source = places[i]
        local d = random(source <= 5 and 7 or 5)
        if d > 5 then d = p + (d - 6) * 2 end
        if d == source then d = (d % 5) + 1 end
        local b = bins(role)
        local action = transfer(b[source]:getItemWithID(-15000 - i), b[d])
        assert(action.Type == "KnoxNestedTransfer" and action:isValid(), "routing " .. source .. " to " .. d)
        local r = request(action)
        assert(r.checked, "valid server request")
        return {req = r, id = i, src = source, dest = d, cancel = random(11) == 1}
    end
    local accepted, rejected, canceled, same, packets = 0, 0, 0, 0, 0
    local function complete(p)
        local ok = execute(p.req, p.cancel)
        if p.cancel then
            assert(not ok, "canceled completion")
            canceled = canceled + 1
        elseif places[p.id] ~= p.src then
            assert(not ok, "loser moved item twice")
            rejected = rejected + 1
        else
            assert(ok, "request wrongly rejected")
            accepted = accepted + 1
            places[p.id] = p.dest
            packets = packets + (top[p.src] == top[p.dest] and 1 or 2)
        end
    end
    local function flush()
        assert(deliver() == packets, "packet count mismatch")
        packets = 0
    end
    for turn = 1, rounds do
        local i = pick(6)
        local j = (places[i] <= 5 and random(3) == 1) and i or pick(7)
        if i == j then same = same + 1 end
        local a, b = plan("A", i, 6), plan("B", j, 7)
        if random(2) == 1 then a, b = b, a end
        complete(a)
        if random(3) == 1 then flush() end
        complete(b)
        flush()
        verify("S")
        verify("A")
        verify("B")
    end
    assert(accepted + rejected + canceled == rounds * 2 and rejected > 100 and canceled > 50 and same > 100,
        "insufficient race coverage")
    return "rounds " .. rounds .. ", completed " .. accepted .. ", rejected conflicts " .. rejected
        .. ", canceled " .. canceled .. ", same item " .. same .. ", ownership checks " .. verifiedCount
end
