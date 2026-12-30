local G, T = TEST, KnoxTheme
local function run(w, h, caches)
    clock = 1000
    G.military, G.format, G.hour, G.minute, G.day, G.month = true, 1, 15, 15, 8, 11
    G.num, G.speed, G.weight, G.mp = 3, 1, 7.13, false
    G.hideClock, G.hideDate, G.dev, G.coin = false, false, false, false
    G.busy, G.outItem, G.out, G.into, G.window, G.replaced = nil, nil, nil, nil, nil, nil
    T.listsOff = not caches
    T.settings["hotbar.order"] = ""
    HB.attachedItems = {}
    G.capture(true)
    local s = G.start(w, h)
    local trace = G.trace()
    local frame = 0
    local function step(dt)
        frame = frame + 1
        trace[#trace + 1] = "Frame " .. frame
        G.frame(s, dt)
    end
    step()
    step()
    step()
    G.coin = true
    local tab = s:tabRects()[2]
    s.mx, s.my = tab.x + 5, 6
    step()
    step()
    local box = s.searchBox
    local r = s:searchRect()
    s.mx, s.my = r[1] + 8, r[2] + 6
    step()
    box:focus()
    step()
    box:setText(" ")
    step()
    box:setText("  Knife  ")
    step()
    step()
    step()
    s.mx = r[1] + r[3] - 3
    step()
    local fr = s:foundRect()
    s.mx = fr[1] + 4
    step()
    KnoxFoundWindow.instance = {screen = s}
    step()
    G.num = 13
    step(400)
    step(75)
    step(55)
    step(51)
    step(10)
    G.num = 0
    step(310)
    G.num = 2
    step(310)
    step(75)
    step(130)
    KnoxFoundWindow.instance = nil
    box:unfocus()
    box:setText("")
    step()
    s.mx, s.my = s:settingsRect()
    step()
    step(37)
    s.mx, s.my = 10, 500
    step()
    G.dev = true
    step()
    G.dev = false
    G.minute = 16
    step()
    step(16)
    step(46)
    step(90)
    step(45)
    step(36)
    G.day, G.month, G.military, G.format = 12, 4, false, 2
    step()
    step(200)
    G.hideDate = true
    step()
    G.hideClock = true
    step()
    step(200)
    G.hideClock, G.hideDate = false, false
    step()
    step(200)
    if s.speedRects then
        local speed = s.speedRects[2]
        s.mx, s.my = speed[1], speed[2]
        step()
        G.speed = 2
        step()
    end
    G.mp = true
    step()
    G.mp = false
    step()
    s.mx, s.my = 15, 450
    G.weight = 9.347
    step()
    step(17)
    G.weight = 24
    step()
    step(300)
    s.dragWeightDelta = function() return G.delta end
    G.delta = -0.035
    step()
    step(40)
    G.delta = 2.45
    step()
    step(201)
    G.delta = nil
    step()
    step(240)
    HB.attachedItems[2] = newItem(1)
    step()
    step()
    HB.attachedItems[2] = newItem(7)
    step()
    step(65)
    step(119)
    G.window = HB.attachedItems[2]
    step()
    G.window = nil
    KnoxEquip.replace[HB.attachedItems[2]] = true
    step()
    KnoxEquip.replace[HB.attachedItems[2]] = nil
    s.quickSlots[2].over = true
    step()
    s.quickSlots[2].over = false
    step()
    G.pending.slots[1] = true
    G.out, G.outItem, G.progress = "quick:2", HB.attachedItems[2], 0.6
    step()
    G.out, G.outItem, G.into = nil, nil, "quick:1"
    step()
    G.pending.slots[1] = nil
    G.into, G.busy = nil, HB.attachedItems[2]
    step()
    G.busy = nil
    step()
    s:setTab("Health")
    step()
    step()
    s:setTab("Equipment")
    step()
    T.listEpoch = T.listEpoch + 1
    step()
    step()
    s:close()
    local _, replays = G.trace()
    G.capture(false)
    return table.concat(trace, "\n"), replays, frame, #trace
end
for _,size in ipairs({{1920,1080}, {2560,1440}}) do
    local raw, none, frames, n = run(size[1], size[2], false)
    local cached, replay = run(size[1], size[2], true)
    print("screen " .. size[1] .. " frames=" .. frames .. " draws=" .. (n-frames) .. " replays=" .. replay)
    if tracePath then
        writefile(tracePath .. size[1] .. "-raw.txt", raw)
        writefile(tracePath .. size[1] .. "-cached.txt", cached)
    end
    check("identical replay " .. size[1], raw == cached and n > frames)
    check("list path " .. size[1], none == 0 and replay > frames)
end
