-- Drive the actual overlay through its public mouse, keyboard and drawing paths.
local pass, fail = 0, 0
local function check(name, ok)
    if ok then pass = pass + 1 else fail = fail + 1 print("FAIL " .. name) end
end
local k = Keyboard
local tileSize, opacity, badFrame, tileEdge
KnoxTheme.color.fits = {}
function KnoxTheme.tileFrame(ui, x, y, w, h, color, alpha, px)
    if px ~= 3 then badFrame = true end
    if w <= ui.cs and y < ui.gy + 12 * ui.cs then
        tileSize, opacity, tileEdge = w, alpha, color
    end
end
function KnoxTheme.closeButton(ui, x, y, side, hover, px)
    if px ~= 3 then badFrame = true end
end
function KnoxTheme.button(ui, rect, caption, opts)
    if opts.framePx ~= 3 then badFrame = true end
end
KnoxSnake.open(host)
local g = host.snake
local gains = {}
local timerCaption
function KnoxTheme.label(ui, text, rect, color, opts)
    if text == ui.words.Choc or text == ui.words.Mint or text == ui.words.Slow then
        timerCaption = {y = rect[2], h = rect[4], ref = opts.inkRef}
    end
    if string.sub(text, 1, 1) == "+" and color ~= KnoxTheme.color.screen then
        gains[text] = {x = rect[1], y = rect[2], alpha = opts.a}
    end
end
KnoxTheme.color.warn = {}
local function frame(dt)
    gains = {}
    clock = clock + (dt or 0)
    g:render()
end
local function click(r)
    g:onMouseDown(r[1] + 1, r[2] + 1)
    g:onMouseUp(r[1] + 1, r[2] + 1)
end
frame()
check("opening", host.blocked and g.phase == "menu" and g.icons[1] == "Base.Apple")
local function centred(box)
    return math.abs(2 * box[1] + box[3] - 2 * g.cx) <= 1
        and math.abs(2 * box[2] + box[4] - 2 * g.cy) <= 1
end
check("centred overlays", centred(g.resultBox) and centred(g.pauseBox))
check("centred close button and single board rim", math.abs(2 * (g.exit[2] - g.wy - 3) + g.exit[4] - g.head) <= 1
    and g.wx + g.ww - 3 - g.exit[1] - g.exit[3] == g.exit[2] - g.wy - 3
    and g.gx - 2 == g.wx and g.ww == 16 * g.cs + 5)
check("compact playfield", g.cs == 42 and g.wh == 12 * g.cs + 11 + g.head + g.foot)
check("mode buttons clear the demo", g.modeBox[2] == g.gy + 9 * g.cs
    and g.left[1] + g.left[3] < g.right[1] and g.right[1] + g.right[3] < g.wx + g.ww)
check("opening from below", g.offset == 12 and lastAlpha == 1)
frame(175)
check("opening midpoint", g.offset == 6 and lastAlpha == 1)
frame(175)
check("opening complete", g.offset == 0 and not g.opened)
check("compact footer and uppercase hints", g.foot == 4 * g.pad
    and g.help.over[1][1] == "ENTER" and g.help.over[2][1] == "ESC")
for mode = 1, 2 do
    g:press(mode == 1 and k.KEY_LEFT or k.KEY_RIGHT)
    frame()
    local demo = g.demo
    check("preview mode", demo.mode == mode and demo.blockCount == (mode == 1 and 0 or 5))
    for i = 1, 60 do
        if demo.phase == "over" then break end
        frame(demo.period)
    end
    check("demo apples and bonuses", demo.phase == "over" and demo.apples == 6 and demo.bonuses == 2)
    check("demo clutter grows", demo.blockCount == (mode == 1 and 0 or 8))
    check("preview leaves records untouched", not g.mode and g.best[mode] == 0 and g.phase == "menu")
    frame(700)
    check("preview loops", demo.phase == "play" and demo.apples == 0)
end
click(g.left)
frame(80)
check("apple grows and fades in", tileSize and tileSize < g.cs - 1 and opacity > 0 and opacity < 1)
frame(1000)
check("green frame once settled", tileSize == g.cs - 1 and opacity == 1 and tileEdge == KnoxTheme.color.fits)
check("wait for a move", g.phase == "ready" and g.blockCount == 0 and g.elapsed == 0)
g:press(k.KEY_A)
check("no initial reversal", g.phase == "ready")
g:press(k.KEY_RIGHT)
frame()
for i = 1, 3 do frame(g.period) end
check("no early pickup before crossing edge", g.apples == 0 and g.body[1] == 6 * 16 + 9)
frame(g.period / 2)
check("first apple", g.score == 1 and #g.body == 5 and g.apples == 1 and not g.taken[g.apple])
local appleHint = gains["+1"]
check("gain above eaten apple", appleHint and appleHint.x == g.gx + 10 * g.cs
    and appleHint.y < g.gy + 6 * g.cs)
check("score and record roll independently", g.scoreRoll ~= g.bestRoll
    and g.scoreRoll.old == "0" and g.scoreRoll.text == "1"
    and g.bestRoll.old == "0" and g.bestRoll.text == "1")
frame(g.period / 4)
check("gain floats upward", appleHint and gains["+1"] and gains["+1"].y < appleHint.y)
check("bite shrinks and fades", tileSize < g.cs - 1 and opacity > 0 and opacity < 1)
g:press(k.KEY_SPACE)
local before = g.elapsed
frame(9000)
check("pause freezes clock", g.phase == "pause" and g.elapsed == before)
click(g.resume)
g:press(k.KEY_W)
g:press(k.KEY_DOWN)
g:press(k.KEY_LEFT)
frame()
check("gain clears a turn into its slot", gains["+1"] and gains["+1"].y > g.gy + 6 * g.cs)
frame(g.period)
check("reject reversal", g.direction == -16)
frame(g.period)
check("buffer second corner", g.direction == -1)
g:press(k.KEY_S)
frame(g.period)
check("hit body", g.phase == "over" and g.best[1] == 1)
check("result buttons mirror each other", g.left[1] + g.right[1] + g.right[3] == 2 * g.cx
    and g.left[2] == g.right[2] and g.left[3] == g.right[3] and g.left[4] == g.right[4])
click(g.right)
click(g.right)
local function noDeadEnds(blocks)
    for p = 0, 191 do
        if not blocks[p] then
            local exits = 0
            if p % 16 > 0 and not blocks[p - 1] then exits = exits + 1 end
            if p % 16 < 15 and not blocks[p + 1] then exits = exits + 1 end
            if p >= 16 and not blocks[p - 16] then exits = exits + 1 end
            if p < 176 and not blocks[p + 16] then exits = exits + 1 end
            if exits < 2 then return false end
        end
    end
    return true
end
check("clutter start", g.mode == 2 and g.blockCount == 5 and not g.blocks[g.apple])
check("initial clutter leaves a way out", noDeadEnds(g.blocks))
g:press(k.KEY_SPACE)
for i = 1, 3 do
    g.apple = g.body[1] + 1
    frame(g.period)
end
check("new obstacle and rare", g.blockCount == 6 and g.rare and g.kind == 2
    and not g.blocks[g.rare] and not g.taken[g.rare] and g.rare ~= g.apple)
check("new clutter leaves a way out", noDeadEnds(g.blocks))
g.rare = g.body[1] + 1
frame(g.period)
check("chocolate", g.score == 8 and g.bonuses == 1 and not g.rare and #g.body == 7)
g.kind, g.rare = 3, g.body[1] + 1
local fast = g.period
frame(g.period)
check("mint", g.score == 10 and g.period > fast and g.slowUntil == g.elapsed + 8000)
check("consecutive gains coexist", gains["+1"] and gains["+5"] and gains["+2"])
g.blocks[g.body[1] + 1] = 4
frame(g.period)
check("clutter collision", g.phase == "over" and g.best[2] == 10 and g.best[1] == 1)
check("result counters roll from zero", g.appleRoll.old == "0" and g.appleRoll.text == "3"
    and g.bonusRoll.old == "0" and g.bonusRoll.text == "2")
click(g.left)
check("retry", g.phase == "ready" and g.score == 0 and not g.rare and g.mode == 2)
check("retry clears gains", g.gainCount == 0)
check("retry resets rolls", g.scoreRoll.text == "0" and not g.scoreRoll.old
    and g.bestRoll.text == "10" and not g.bestRoll.old)
g:press(k.KEY_SPACE)
-- Legacy corner with a baseball to its right. Stub RNG picks the first candidate.
g.blocks, g.blockCount = {[1] = 6}, 1
g.apple = g.body[1] + 1
frame(g.period)
check("skip the one-way top left corner", g.apple and g.apple ~= 0)
g.body, g.taken = {15, 14, 13, 12}, {[15]=true, [14]=true, [13]=true, [12]=true}
frame(g.period)
check("no wrapping", g.phase == "over")
click(g.exit)
check("exit retains input shield", g.closing and host.blocked and host.snake == g)
frame(150)
check("exit halfway", g.offset == 6 and lastAlpha == 1)
g:press(k.KEY_RETURN)
check("no retry while closing", g.phase == "over")
frame(150)
check("movement released", not host.blocked and not host.snake)
host.blocked = true
KnoxSnake.open(host)
g = host.snake
check("records survive reopen", g.best[1] == 1 and g.best[2] == 10)
click(g.left)
g:press(k.KEY_SPACE)
g.body, g.taken = {17, 33, 34, 18}, {[17]=true, [33]=true, [34]=true, [18]=true}
frame(g.period)
check("enter vacated tail", g.phase == "play" and g.body[1] == 18)
g.rare, g.kind, g.expires = 99, 2, g.elapsed + 1
frame(1)
check("timed bonus expires", not g.rare and g.fadingRare == 99)
frame(2000)
check("expired bonus disappears", not g.fadingRare)
check("auto pause on stall", g.phase == "pause")
click(g.resume)
g.body, g.taken, g.apple, g.direction = {}, {}, 0, -1
for p = 1, 191 do g.body[p], g.taken[p] = p, true end
frame(g.period)
check("last apple wins", g.phase == "over" and g.result == g.words.Win and #g.body == 192)
g:close()
check("other movement lock preserved", host.blocked)
host.blocked = false
KnoxSnake.open(host)
g = host.snake
click(g.left)
g:press(k.KEY_RIGHT)
frame(60)
local from, progress = g.body[1], g.acc
g:press(k.KEY_UP)
frame()
check("turn while still in the starting cell", g.turn == -16 and g.body[1] == from and g.acc == progress)
frame(45)
check("no unwanted straight step", g.body[1] == from - 16 and g.direction == -16)
local elapsed = g.elapsed
g:leave()
frame(45)
check("reverse opening and freeze play", host.snake == g and g.elapsed == elapsed and g.offset > 8)
frame(50)
check("shortened exit during opening", not host.snake and not host.blocked)
-- Track the visible head, not just its eyes or the queued direction.
KnoxSnake.open(host)
g = host.snake
click(g.left)
frame(350)
local rect, hx, hy = KnoxTheme.rect
local radius = math.floor(g.cs * 0.27 + 0.5)
local headBar, footerBar, track
KnoxTheme.color.tileEdge = {}
KnoxTheme.rect = function(ui, x, y, w, h, color)
    if color == KnoxTheme.color.accent and w == 2 * radius and h == w then
        hx, hy = x + radius, y + radius
    elseif h == 3 and color == KnoxTheme.color.tileEdge and y > ui.gy + 12 * ui.cs then
        track = {x = x, y = y, w = w}
    elseif h == 3 and (color == KnoxTheme.color.warn or color == KnoxTheme.color.accent) then
        if y >= ui.gy and y < ui.gy + 12 * ui.cs then headBar = true end
        if y >= ui.gy + 12 * ui.cs + 3 then footerBar = {color = color, x = x, y = y, w = w} end
    end
end
g:press(k.KEY_RIGHT)
frame(g.period / 2 + 10)
local startX, startY, current, stepTime = hx, hy, g.body[1], g.period
local cornerX = g.gx + (current % 16 + 0.5) * g.cs
g:press(k.KEY_UP)
g:press(k.KEY_LEFT)
frame(16)
check("early input queues both turns without cutting the first corner", hx > startX and hy == startY
    and g.turn == -16 and g.nextTurn == -1
    and g.body[1] == current and g.acc == 26 and g.period == stepTime)
frame(stepTime / 2 - 26)
check("first corner reaches centre", hx == cornerX and hy == startY)
frame(16)
check("first corner leaves vertically", hx == cornerX and hy < startY)
frame(stepTime / 2 - 16)
local edgeY = hy
frame(16)
check("queued turn stays vertical past the edge", hx == cornerX and hy < edgeY
    and g.body[1] == current - 16 and g.acc == 16 and g.period == stepTime)
frame(stepTime / 2 - 16)
check("second corner reaches centre", hx == cornerX and hy == startY - g.cs)
frame(16)
check("second corner leaves horizontally", hx < cornerX and hy == startY - g.cs)
g.rare, g.kind, g.expires, g.slowUntil = 99, 2, g.elapsed + 4500, g.elapsed + 8000
frame()
local footY = g.gy + 12 * g.cs + 3
check("bonus ink centred between grid and track", timerCaption and track and timerCaption.ref == g.words.Choc
    and timerCaption.y == footY and timerCaption.y + timerCaption.h == track.y and not g.labelStyle.inkRef)
check("track centred under caption", track and track.w == 8 * g.cs
    and math.abs(2 * track.x + track.w - 2 * g.wx - g.ww) <= 1
    and track.y > footY + g.foot / 2 + 7 and track.y + 3 < footY + g.foot)
check("pickup fills half the track", not headBar and track and footerBar and footerBar.color == KnoxTheme.color.warn
    and footerBar.x == track.x and footerBar.y == track.y and footerBar.w == track.w / 2)
g.expires, g.slowUntil, footerBar = g.elapsed + 1, g.elapsed + 8001, nil
local pickupY = track and track.y
frame(1)
check("mint ink centred without moving track", timerCaption and track and timerCaption.ref == g.words.Slow
    and timerCaption.y == footY and timerCaption.y + timerCaption.h == track.y and track.y == pickupY)
check("mint fills the same track", not headBar and track and footerBar and footerBar.color == KnoxTheme.color.accent
    and footerBar.x == track.x and footerBar.y == track.y and footerBar.w == track.w)
g:close()
-- Five milliseconds before a crossing, compare the actual head pixels.
-- The turn must take effect without moving the head on a zero-time frame.
local function lateTurn(p, second)
    KnoxSnake.open(host)
    g = host.snake
    click(g.left)
    frame(350)
    g.body, g.taken = {}, {}
    for i = 0, 3 do g.body[i + 1], g.taken[p - i] = p - i, true end
    g:press(k.KEY_RIGHT)
    local period = g.period
    frame(period / 2 - 5)
    local x, y = hx, hy
    g:press(k.KEY_UP)
    if second then g:press(k.KEY_LEFT) end
    frame()
    check("late turn starts in place", hx == x and hy == y and g.turn == -16)
    if p >= 16 then
        frame(16)
        check("late turn responds without a lurch", hy < y and math.abs(hx - x) <= g.cs * 0.1
            and y - hy <= g.cs * 0.18 and g.body[1] == p - 16 and g.acc == 11)
        frame(period / 2 - 11)
        check("correction finishes by next centre", not g.driftStart and g.period == period)
        if second then
            frame(period / 2)
            check("second late corner kept", g.body[1] == p - 17 and g.direction == -1)
        end
    end
    g:close()
end
lateTurn(6 * 16 + 6, false)
lateTurn(6 * 16 + 6, true)
lateTurn(6 * 16 + 15, false)
lateTurn(6, false)
KnoxTheme.rect = rect
-- Geometry only: no game fonts or screenshot comparison in this harness.
for _, size in ipairs({{1280,720,32}, {1366,768,34}, {1920,1080,48}, {2560,1440,64}, {3840,2160,96}}) do
    KnoxTheme.cell = size[3]
    host.getWidth = function() return size[1] end
    host.getHeight = function() return size[2] end
    KnoxSnake.open(host)
    g = host.snake
    check("window centred at " .. size[2], math.abs(2 * g.wx + g.ww - size[1]) <= 1
        and math.abs(2 * g.wy + g.wh - size[2]) <= 1)
    check("single grid perimeter at " .. size[2], g.wx == g.gx - 2
        and g.wy + 3 + g.head == g.gy - 2 and g.wy + g.wh - 3 - g.foot == g.gy + 12 * g.cs + 3)
    check("mode insets at " .. size[2], g.classic[1] - g.modeBox[1] == g.pad
        and g.modeBox[1] + g.modeBox[3] - g.clutter[1] - g.clutter[3] == g.pad)
    check("compact overlays at " .. size[2], centred(g.resultBox) and centred(g.pauseBox)
        and g.resultBox[3] < g.ww and g.resultBox[4] < 5 * g.cs)
    g:close()
end
check("three-pixel frames throughout", not badFrame)
-- Kahlua casts the quotient in a remainder to int. Exercise both real tongue
-- draws beyond that boundary, including the first millisecond of each phase.
do
    local oldRect, oldBad = KnoxTheme.rect, KnoxTheme.color.badText
    local red, n = {}, 0
    KnoxTheme.color.badText = red
    KnoxTheme.rect = function(_, _, _, _, _, color) if color == red then n = n + 1 end end
    local function tongue(period, on, segments)
        local base = 2147483650 * period
        clock = base
        KnoxSnake.open(host)
        g = host.snake
        for _, offset in ipairs({0, on - 1, on, period - 1, period}) do
            n, clock = 0, base + offset
            if segments == 1 then KnoxSnake.tongue(host, 0, 0, 32) else g:render() end
            check("tongue " .. period .. " ms at " .. offset, n == ((offset < on or offset == period) and segments or 0))
        end
        g:close()
    end
    tongue(830, 340, 1)
    tongue(1650, 270, 3)
    KnoxTheme.rect, KnoxTheme.color.badText = oldRect, oldBad
end
print("snake: pass=" .. pass .. " fail=" .. fail)
