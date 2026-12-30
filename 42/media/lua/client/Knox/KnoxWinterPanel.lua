-- 23 Dec 2026, author. Same UI element and hit tests as the gear. Drop below
-- the gear where clear, otherwise open above it and leave the news unobscured.
require "Knox/KnoxTheme"
KnoxWinterPanel = KnoxWinterPanel or {}
local P, T = KnoxWinterPanel, KnoxTheme
local function word(id) return getText("IGUI_KnoxWinter_" .. id) end

local function build(size, gap)
    local p = {builder = build, size = size, gap = gap, font = T.fontTile, fade = 0, poll = 0, buttons = {}}
    local off = word("Off")
    local h = math.max(T.fontTileH + 10, math.floor(size * .8))
    local gutter = math.max(6, gap)
    local inset = 3 + math.ceil(1.5*gutter)
    local step = h + gutter
    local function row(key, base, marks, names)
        local r = {key = key, base = base, names = names}
        p[#p+1] = r
        for i, mark in ipairs(marks) do
            local b = {winter = true, row = r, value = base+i-1, mark = mark, text = names[i]}
            r[i] = b
            p.buttons[#p.buttons+1] = b
        end
    end
    row("bar.aa", 0, {off, "4x", "DLAA", "Q", "B", "P", "UP"},
        {off, "MSAA 4x", "DLAA", word("Quality"), word("Balanced"), word("Performance"), word("Ultra")})
    row("bar.fg", 1, {off, "2x"}, {off, word("Twice")})
    row("bar.enabled", 0, {"Legacy", word("New")}, {"Legacy", word("Modern")})
    -- The AA setting has two visual lines, but exactly one active preset.
    p.lines = {
        {word("Smooth"), p[1], 1, 3}, {"DLSS", p[1], 4, 7},
        {"Knox FG", p[2], 1, 2}, {word("Light"), p[3], 1, 2}
    }
    local labels, controls = 0, 5 * h
    for _, line in ipairs(p.lines) do
        labels = math.max(labels, T.measure(p.font, line[1]))
        local n = line[4]-line[3]+1
        for i = line[3], line[4] do
            controls = math.max(controls, (T.measure(p.font, line[2][i].mark)+2*gap)*n + (n-1)*gutter)
        end
    end
    labels = math.ceil(labels)
    local start = inset + labels + 2*gutter
    p.width = math.max(start + math.ceil(controls) + inset, math.ceil(size * 7.5))
    -- Reserve room for the longest explanation before opening the panel.
    for _, key in ipairs({"NoAA", "NoFG", "Low", "Detail", "Reload", "Preview", "RetryAA", "RetryFG",
            "KitHint", "KitMiss", "KitRepair", "Twice", "Ultra", "Performance", "Preparing"}) do
        p.width = math.max(p.width, math.ceil(T.measure(p.font, word(key))) + 4*inset)
    end
    controls = p.width - start - inset
    for index, line in ipairs(p.lines) do
        local y = inset + (index-1)*step
        line.band = {inset, y, labels, h}
        local n = line[4]-line[3]+1
        for i = line[3], line[4] do
            local col = i-line[3]
            local x = math.floor((controls+gutter)*col/n)
            local stop = math.floor((controls+gutter)*(col+1)/n)
            line[2][i].rect = {start+x, y, stop-x-gutter, h}
        end
    end
    p.dividerOffset = 3 + gutter
    local footer = inset + 4*step + p.dividerOffset
    p.height = footer + h + inset + gap
    p.box = {0, 0, p.width, p.height - gap}
    p.hint = {inset, footer, p.width-inset*2, h}
    p.kit = {winter = true, rect = {inset, footer, p.width-inset*2, h}}
    p.kitText = {missing=word("Kit"), busy=word("KitBusy"),
        repair=word("KitRepair"), error=word("KitError"), unpublished=word("KitOffline")}
    p.kitHint, p.kitMiss, p.prompt = word("KitHint"), word("KitMiss"), word("KitPrompt")
    p.noAA, p.noFG, p.low = word("NoAA"), word("NoFG"), word("Low")
    p.classic, p.retry, p.missing = word("Detail"), word("Reload"), word("Preview")
    p.actual, p.preparing = word("Actual"), word("Preparing")
    p.retryAA, p.retryFG = word("RetryAA"), word("RetryFG")
    return p
end

local function poll(p, now)
    if now < p.poll and p.poll - now <= 200 then return end
    p.poll = now + 200
    local kit = knoxWinterKit and knoxWinterKit(false, "") or "unsupported"
    if p.kitState ~= kit then
        p.kitState = kit
        p.kit.mark = p.kitText[kit] or (tonumber(kit) and (p.kitText.busy .. "  " .. kit .. "%")) or p.kitText.error
        p.kit.locked = kit == "busy" or tonumber(kit) ~= nil
        p.kit.shown = kit ~= "unsupported" and kit ~= "ready"
    end
    local phase = knoxWinterState(0)
    local device = phase == 2 and knoxWinterState(12) or 0
    local errors = phase == 2 and knoxWinterState(27) or 0
    local aa, fg = knoxWinterState(1), knoxWinterState(2)
    local high = T.switch("barHigh")
    local enabled = T.settings["bar.enabled"] ~= "0"
    local a = tonumber(T.settings["bar.aa"]) or 1
    local f = (tonumber(T.settings["bar.fg"]) or 1) >= 2 and 2 or 1
    if not p[1][a+1] then a = 1 end
    local cause
    if phase == 4 then cause = p.retry
    elseif not enabled or phase == 3 then cause = p.classic
    elseif not high then cause = p.low
    elseif phase < 0 then cause = p.missing
    elseif phase ~= 2 then cause = p.preparing end
    p[1].selected, p[2].selected, p[3].selected = a, f, enabled and 1 or 0
    for _, b in ipairs(p.buttons) do
        b.reason, b.retry = nil, nil
        local n = b.value
        if b.row == p[1] then
            b.reason = cause or (n >= 2 and (device < 0 or device % 2 < 1) and p.noAA or nil)
            if n == a and n >= 2 and (errors == 1 or errors == 3) then b.retry = 1 end
        elseif b.row == p[2] then
            b.reason = cause or (n > 1 and (device < 0 or device % 4 < 2) and p.noFG or nil)
            if n == f and n == 2 and (errors == 2 or errors == 3) then b.retry = 2 end
        elseif n == 1 and phase == 4 then b.retry = 0 end
    end
    if p.aa ~= aa or p.fg ~= fg then
        p.aa, p.fg = aa, fg
        local preset = p[1][aa+1]
        local mode = preset and (aa >= 3 and "DLSS " .. preset.mark or preset.text) or "-"
        local frames = p[2][fg]
        p.running = p.actual .. "  " .. mode .. "   /   Knox FG  " .. (frames and frames.mark or "-")
    end
    p.status = cause or (errors == 1 or errors == 3) and p.retryAA or errors == 2 and p.retryFG or p.running
end

function P.press(tab, b)
    local p = tab.winter
    if not p or not p.open then return end
    p.poll = 0
    poll(p, getTimestampMs())
    if b == p.kit then
        if b.shown and not b.locked and knoxWinterKit then knoxWinterKit(true, p.prompt) end
        return
    end
    if b.reason then return end
    if b.retry and knoxWinterRetry then knoxWinterRetry(b.retry) end
    if b.row.selected ~= b.value then
        T.settings[b.row.key] = tostring(b.value)
        knoxWinterSet(T.settings)
        T.saveSettings()
        b.row.selected = b.value
    end
    p.poll = 0
    getSoundManager():playUISound("UIActivateButton")
end

local function allowed(tab)
    if not tab:getIsVisible() or not T.active or not knoxWinterSet or not knoxWinterState or not knoxJavaVersion
        or (MainScreen and MainScreen.instance and MainScreen.instance.checkSavefileModal)
        or KnoxSettings.instance or KnoxSettingsTab.returnHint or (tab.revealAlpha or 0) <= 0
        or (KnoxEditor and KnoxEditor.instance) or (KnoxTestBench and KnoxTestBench.instance)
        or (KnoxMenuNewsReader and KnoxMenuNewsReader.instance) or (KnoxFirstRun and KnoxFirstRun.busy()) then return false end
    local scene = KnoxMenuScene and KnoxMenuScene.instance
    return not (KnoxMenuScene and (KnoxMenuScene.uiHidden or KnoxMenuScene.swipe))
        and not (scene and (scene.uiAway or scene.uiOff or scene.mode ~= "idle"))
end

-- Keep all original buttons at their screen coordinates as the tab expands.
function P.place(tab, right, gearY)
    local size, gap = tab.toolSize, tab.toolGap
    local p = tab.winter
    if p and (p.builder ~= build or p.size ~= size or p.gap ~= gap or p.font ~= T.fontTile) then p, tab.winter = nil, nil end
    local mx, my = getMouseX(), getMouseY()
    local x = right - tab.coreW
    local gear = mx >= x and mx < x + size and my >= gearY and my < gearY + size
    if (gear or p and p.fade > 0) and allowed(tab) and (tonumber(knoxJavaVersion()) or 0) >= 224 then
        if not p then p = build(size, gap) tab.winter = p end
        local now = getTimestampMs()
        local dt = math.min(100, math.max(0, now - (p.ms or now - 16)))
        p.ms = now
        local cards = KnoxMenuNewsCards and KnoxMenuNewsCards.instance
        local clear = not cards or T.choice("menu.knews") == "hide"
        local down = (clear or gearY < p.height) and gearY + size + p.height <= getCore():getScreenHeight()
        if p.down ~= down then
            local offset = down and size + gap or 0
            local dy = offset - p.box[2]
            p.down, p.box[2], p.hint[2] = down, offset, p.hint[2]+dy
            p.kit.rect[2] = p.kit.rect[2]+dy
            for _, r in ipairs(p.lines) do r.band[2] = r.band[2]+dy end
            for _, b in ipairs(p.buttons) do b.rect[2] = b.rect[2]+dy end
        end
        local top = down and gearY + size or gearY - p.height
        local inside = p.open and mx >= right-p.width and mx < right and my >= top and my < top+p.height
        if gear or inside then p.untilMs = now + 180 end
        p.open = gear or inside or now < (p.untilMs or 0)
        if not T.animOn("anim.place") then p.fade = p.open and 1 or 0
        elseif p.open then p.fade = math.min(1, p.fade + dt / 140)
        else p.fade = math.max(0, p.fade - dt / 120) end
        if p.open then poll(p, now) end
    elseif p then
        p.fade, p.open, p.untilMs, p.ms = 0, false, nil, nil
    end
    local shown = p and p.fade > 0
    local width, height = shown and p.width or tab.coreW, shown and p.height + size or size
    local lift = shown and not p.down and p.height or 0
    if tab:getWidth() ~= width or tab:getHeight() ~= height or tab.tools[1].rect[2] ~= lift then
        tab:setWidth(width)
        tab:setHeight(height)
        for i, entry in ipairs(tab.tools) do
            entry.rect[1], entry.rect[2] = width - tab.coreW + (i-1)*(size+gap), lift
        end
    end
    return right - width, gearY - lift
end

function P.at(tab, x, y)
    local p = tab.winter
    if not p or not p.open then return end
    if p.kit.shown and T.inRect(x, y, p.kit.rect) then return p.kit end
    for _, b in ipairs(p.buttons) do if T.inRect(x, y, b.rect) then return b end end
end

local outer, tile, text = {}, {align = "centre"}, {align = "centre"}
local function plate(tab, r, label, style)
    T.rect(tab, r[1], r[2], r[3], r[4], style.fill, style.a)
    T.tileFrame(tab, r[1], r[2], r[3], r[4], style.edge, style.a, 3)
    if label then
        style.inkRef = label
        T.label(tab, label, r, style.color, style)
    end
end
function P.draw(tab, hovered, opacity)
    local p = tab.winter
    if not p or p.fade <= 0 or opacity <= 0 then return end
    local c = T.color
    local a = opacity * p.fade
    outer.fill, outer.edge, outer.a = c.window, c.tileEdge, a
    plate(tab, p.box, nil, outer)
    text.font, text.a = p.font, a
    for _, r in ipairs(p.lines) do
        local active = hovered and hovered.row == r[2] and hovered.value >= r[2][r[3]].value
            and hovered.value <= r[2][r[4]].value
        text.inkRef = r[1]
        T.label(tab, r[1], r.band, active and c.accent or c.text, text)
    end
    local hint = p.status
    tile.font = p.font
    for _, b in ipairs(p.buttons) do
        local selected = b.row.selected == b.value and not b.reason
        local hot = hovered == b
        if hot then
            hint = b.reason or b.retry == 0 and p.retry or b.retry == 1 and p.retryAA or b.retry == 2 and p.retryFG or b.text
        end
        tile.a = b.reason and a*.48 or a
        tile.fill = selected and c.accent or hot and c.header or c.buttonBg
        tile.edge = (selected or hot) and c.accent or c.tileEdge
        tile.color = selected and c.ink or hot and c.accent or c.text
        plate(tab, b.rect, b.mark, tile)
    end
    local kit = p.kit
    T.rect(tab, p.hint[1], p.hint[2]-p.dividerOffset, p.hint[3], 3, c.tileEdge, a)
    if kit.shown and not (hovered and hovered.row) then
        local hot = hovered == kit and not kit.locked
        tile.fill, tile.edge, tile.color, tile.a = c.header, hot and c.accent or c.tileEdge, c.accent, a
        local title = kit.mark
        if hot and p.kitState == "unpublished" then title = p.kitMiss
        elseif hot and p.kitState == "missing" then title = p.kitHint end
        plate(tab, kit.rect, title, tile)
    else
        local r = p.hint
        text.inkRef = hint
        T.label(tab, hint or "", r, c.accent, text)
    end
end
