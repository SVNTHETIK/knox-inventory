-- Snake in the inventory (author, 2026-12-13). The board holds cell numbers,
-- never a container or a player's items. Time here is independent of world speed.
if not KnoxStorage then require "Knox/KnoxStorage" end
require "ISUI/ISUIElement"
require "Knox/KnoxTheme"
require "Knox/KnoxGridView"

KnoxSnake = KnoxSnake or ISUIElement:derive("KnoxSnake")
local S, T = KnoxSnake, KnoxTheme
local C = T.color
local W, H = 16, 12
local F = 3
local N = W * H
local floor, abs = math.floor, math.abs
local RECORDS = "knox_snake.txt"
local ITEMS = {"Base.Apple", "Base.Chocolate", "Base.MintCandy", "Base.ToyCar",
    "Base.MugWhite", "Base.Baseball", "Base.Scotchtape", "Base.Thread", "Base.TinCanEmpty"}
local POINTS, GAIN_TEXT = {1, 5, 2}, {}
for id, points in ipairs(POINTS) do GAIN_TEXT[id] = "+" .. tostring(points) end
local GAIN_MS, MIN_STEP_MS = 650, 88
local RARE_MS, MINT_MS = 9000, 8000

local function readScores(best)
    local f = KnoxStorage.reader(RECORDS)
    if not f then return end
    for i = 1, 2 do best[i] = math.max(0, floor(tonumber(f:readLine() or "") or 0)) end
    f:close()
end

local function writeScores(best)
    local f = KnoxStorage.writer(RECORDS)
    if not f then return end
    f:write(tostring(best[1]) .. "\n" .. tostring(best[2]) .. "\n")
    f:close()
end

local function saveBest(g)
    if g.mode and g.score > g.best[g.mode] then
        g.best[g.mode] = g.score
        pcall(writeScores, g.best)
    end
end

local function cell(x, y) return y * W + x end
local function col(p) return p % W end
local function row(p) return floor(p / W) end

-- Orthogonal neighbours only. A corner has just two exits before clutter.
local adjacent = {}
for p = 0, N - 1 do
    local list = {}
    if col(p) > 0 then list[#list + 1] = p - 1 end
    if col(p) < W - 1 then list[#list + 1] = p + 1 end
    if p >= W then list[#list + 1] = p - W end
    if p < N - W then list[#list + 1] = p + W end
    adjacent[p] = list
end

-- Menu replays (author, 2026-12-13). Only the inputs and item positions are
-- scripted. Both modes use the game's step, collisions, growth and rendering.
-- The bottom rows are reserved for the mode buttons.
local replays = {
    {
        turns = {[cell(13, 3)] = W, [cell(13, 5)] = -1, [cell(2, 5)] = -W,
            [cell(2, 1)] = 1, [cell(6, 1)] = W, [cell(6, 3)] = 1},
        apples = {cell(9, 3), cell(13, 4), cell(10, 5), cell(4, 5), cell(2, 2), cell(6, 1), cell(11, 1)},
        bonuses = {cell(7, 5), cell(7, 3)}
    },
    {
        turns = {[cell(7, 3)] = -W, [cell(7, 1)] = 1, [cell(10, 1)] = W,
            [cell(10, 3)] = 1, [cell(13, 3)] = -W, [cell(13, 1)] = 1, [cell(14, 1)] = W,
            [cell(14, 5)] = -1, [cell(3, 5)] = -W, [cell(3, 3)] = 1},
        apples = {cell(7, 1), cell(10, 3), cell(14, 1), cell(12, 5), cell(5, 5), cell(3, 3), cell(10, 3)},
        bonuses = {cell(14, 4), cell(5, 3)},
        blocks = {cell(8, 3), cell(4, 1), cell(12, 2), cell(6, 4), cell(1, 4),
            cell(2, 1), cell(15, 2), cell(11, 4)}
    }
}

-- Leave an entry and a different exit, including along the walls (author, 2026-12-13).
local function hasExit(g, p, blocked)
    local one = false
    for _, q in ipairs(adjacent[p]) do
        if q ~= blocked and not g.blocks[q] then
            if one then return true end
            one = true
        end
    end
    return false
end

local function canBlock(g, p)
    for _, q in ipairs(adjacent[p]) do
        if not g.blocks[q] and not hasExit(g, q, p) then return false end
    end
    return true
end

-- Prefer pickups reachable now with a way out. The moving tail can open
-- more space later, so a packed board must not be mistaken for a win.
local function markReachable(g)
    local queue, seen = g.queue, g.seen
    for p = 0, N - 1 do seen[p] = false end
    local first, last = 1, 1
    queue[1], seen[g.body[1]] = g.body[1], true
    while first <= last do
        for _, q in ipairs(adjacent[queue[first]]) do
            if not seen[q] and not g.blocks[q] and not g.taken[q] then
                last = last + 1
                queue[last], seen[q] = q, true
            end
        end
        first = first + 1
    end
end

local function accessible(g, p)
    if not g.seen[p] then return false end
    local one = false
    for _, q in ipairs(adjacent[p]) do
        if g.seen[q] or q == g.body[#g.body] then
            if one then return true end
            one = true
        end
    end
    return false
end

-- Pick from a finite list, including when only the last square is free.
local function freeCell(g, clutter, bonus)
    if g.replay then
        if clutter then return g.replay.blocks[g.blockCount + 1] end
        if bonus then return g.replay.bonuses[g.apples / 3] end
        return g.replay.apples[g.apples + 1]
    end
    local pickups = not clutter and g.mode == 2
    if pickups then markReachable(g) end
    local n, head, preferred = 0, g.body[1], false
    for p = 0, N - 1 do
        if not g.taken[p] and not g.blocks[p] and p ~= g.apple and p ~= g.rare
                and (not clutter or (abs(col(p) - col(head)) + abs(row(p) - row(head)) >= 5
                and not g.near[p] and canBlock(g, p)))
                and (not pickups or hasExit(g, p)) then
            local clear = pickups and accessible(g, p)
            if clear and not preferred then preferred, n = true, 0 end
            if clear or not preferred then
                n = n + 1
                g.free[n] = p
            end
        end
    end
    if n > 0 then return g.free[1 + ZombRand(n)] end
end

-- Keep a clear ring around each obstacle, even diagonally. Clutter can't
-- seal a corridor or trap an apple, or land just ahead of the player.
local function addBlock(g)
    if g.blockCount >= 22 or g.blockCount + #g.body >= N - 3 then return end
    local p = freeCell(g, true)
    if not p then return end
    g.blocks[p] = 4 + (g.replay and g.blockCount % (#ITEMS - 3) or ZombRand(#ITEMS - 3))
    g.blockAt[p] = g.frameAt
    g.blockCount = g.blockCount + 1
    for y = math.max(0, row(p) - 1), math.min(H - 1, row(p) + 1) do
        for x = math.max(0, col(p) - 1), math.min(W - 1, col(p) + 1) do
            g.near[cell(x, y)] = true
        end
    end
end

local function scoreText(g)
    if g.replay then return end
    g.points = tostring(g.score)
    g.record = tostring(math.max(g.score, g.best[g.mode]))
end

-- One pickup per step at most. Keep consecutive gains visible together even
-- at the shortest step, without allocating anything in the replay (author, 2026-12-13).
local function initGains(g)
    g.gains, g.gainCount = {}, 0
    g.hintSlots, g.hintFrame = {}, 0
    for i = 1, math.ceil(GAIN_MS / MIN_STEP_MS) do g.gains[i] = {} end
end

local function award(g, p, id)
    g.score = g.score + POINTS[id]
    scoreText(g)
    local gain = g.gains[1 + g.gainCount % #g.gains]
    g.gainCount = g.gainCount + 1
    gain.cell, gain.id, gain.at = p, id, g.elapsed
    gain.side = abs(g.direction) == W and 3 or 1
end

-- Each counter owns its roll. Never carry the previous round into a retry (author, 2026-12-13).
local function resetRolls(g)
    g.scoreRoll, g.bestRoll = {text = g.points}, {text = g.record}
    g.appleRoll, g.bonusRoll = {text = "0"}, {text = "0"}
end

local function start(g, mode, now)
    g.mode, g.phase = mode, "ready"
    g.frameAt = now or getTimestampMs()
    g.appleAt, g.rareAt, g.fadingRare = g.frameAt, nil, nil
    local y = g.replay and 3 or 6
    if not g.replay then
        g.body, g.blockAt, g.taken, g.blocks, g.near, g.free = {}, {}, {}, {}, {}, {}
        if mode == 2 then g.queue, g.seen = {}, {} end
    else
        for i = #g.body, 1, -1 do g.body[i] = nil end
        for p = 0, N - 1 do
            g.taken[p], g.blocks[p], g.blockAt[p], g.near[p] = nil, nil, nil, nil
        end
    end
    for i = 1, 4 do
        local p = cell(7 - i, y)
        g.body[i], g.taken[p] = p, true
    end
    g.blockCount, g.apples, g.score, g.bonuses = 0, 0, 0, 0
    g.apple, g.rare, g.slowUntil, g.previousTail = cell(10, 6), nil, 0, nil
    if g.replay then
        g.apple = g.replay.apples[1]
        g.phase, g.last = "play", g.frameAt
    end
    g.bite, g.gainCount = nil, 0
    g.direction, g.turn, g.nextTurn = 1, nil, nil
    g.elapsed, g.period, g.acc = 0, 205, 205 / 2
    g.driftStart = nil
    if mode == 2 then
        -- Leave the first straight run to the apple open.
        for x = 7, 9 do g.near[cell(x, 6)] = true end
        for i = 1, 5 do addBlock(g) end
    end
    scoreText(g)
    if not g.replay then resetRolls(g) end
end

-- Match the loss header to the button height and keep the panel centred (author, 2026-12-13).
local function layoutResult(g, won)
    local box, bh = g.resultBox, g.retry[4]
    g.resultHead = won and g.head or bh
    local h = 2 * F + g.resultHead + 6 * g.pad + bh
    box[2], box[4] = g.cy - floor(h / 2), h
    local buttonsY = box[2] + h - F - g.pad - bh
    g.retry[2], g.modes[2] = buttonsY, buttonsY
end

local function finish(g, won)
    g.phase = "over"
    if g.replay then g.restartAt = g.frameAt + 650 return end
    layoutResult(g, won)
    g.result = won and g.words.Win or g.words.Lost
    g.high = g.score > g.best[g.mode]
    local seconds = floor(g.elapsed / 1000)
    g.survival = string.format("%02d:%02d", floor(seconds / 60), seconds % 60)
    g.appleTotal, g.bonusTotal = tostring(g.apples), tostring(g.bonuses)
    g.left, g.right = g.retry, g.modes
    saveBest(g)
end

-- Leave an expiring or replaced bonus on screen only for the exit animation.
local function retireRare(g)
    if not g.rare then return end
    g.fadingRare, g.fadingKind, g.fadeAt = g.rare, g.kind, g.frameAt
    g.rare = nil
end

-- The logical head owns the cell it is visibly in. Decisions are committed
-- at the edge, not a whole cell before the head reaches the turn.
local function heading(g)
    if g.replay and g.bonuses < 2 then return g.replay.turns[g.body[1]] or g.direction end
    return g.turn or g.direction
end

local function step(g)
    local b = g.body
    local d = heading(g)
    g.direction, g.turn, g.nextTurn = d, g.nextTurn, nil
    -- Keep the visual correction continuous when the step clock wraps.
    if g.driftStart then g.driftStart = g.driftStart - 1 end
    local p, tail = b[1] + d, b[#b]
    local eat = p == g.apple
    if p < 0 or p >= N or abs(col(p) - col(b[1])) > 1 or g.blocks[p]
            or (g.taken[p] and p ~= tail) then
        finish(g, false)
        return
    end
    -- Keep the food in view until the moving mouth reaches it.
    g.bite = eat and 1 or (p == g.rare and g.kind or nil)
    g.biteAt = eat and g.appleAt or g.rareAt
    g.previousTail = nil
    if not eat then
        g.previousTail = tail
        g.taken[tail], b[#b] = nil, nil
    end
    table.insert(b, 1, p)
    g.taken[p] = true
    if g.bite then award(g, p, g.bite) end
    if eat then
        g.apples, g.apple = g.apples + 1, nil
        if g.mode == 2 and g.apples % 2 == 0 then addBlock(g) end
        g.apple, g.appleAt = freeCell(g, false), g.frameAt
        if not g.apple then
            -- A bonus gives up the last cell to the final apple.
            g.apple = g.rare
            retireRare(g)
            if not g.apple then finish(g, true) return end
        end
        if g.apples % 3 == 0 then
            retireRare(g)
            g.rare, g.rareAt = freeCell(g, false, true), g.frameAt
            g.kind = g.apples % 6 == 3 and 2 or 3
            g.expires = g.elapsed + RARE_MS
        end
    elseif p == g.rare then
        g.rare, g.bonuses = nil, g.bonuses + 1
        if g.kind == 3 then g.slowUntil = g.elapsed + MINT_MS end
    end
    g.period = math.max(MIN_STEP_MS, 205 - 5 * g.apples)
    if g.elapsed < g.slowUntil then g.period = g.period + 85 end
end

local function advance(g, now)
    if g.phase ~= "play" then return end
    local dt = now - g.last
    g.last = now
    if dt > 750 then
        if not g.replay then g.phase = "pause" end
        return
    end
    if dt < 0 then return end
    g.elapsed, g.acc = g.elapsed + dt, g.acc + dt
    if g.rare and g.elapsed >= g.expires then retireRare(g) end
    while g.acc >= g.period and g.phase == "play" do
        g.acc = g.acc - g.period
        step(g)
    end
end

local function togglePause(g)
    if g.phase == "play" then
        g.phase = "pause"
    elseif g.phase == "pause" or g.phase == "ready" then
        g.phase, g.last = "play", getTimestampMs()
    end
end

local function headOffset(p, d, offset)
    if offset <= 0.20 then return offset end
    local nextCell = p + d
    if nextCell < 0 or nextCell >= N or abs(col(nextCell) - col(p)) > 1 then return 0.20 end
    return offset
end

function S:press(key)
    if self.closing then return end
    local k = Keyboard
    local d
    if key == k.KEY_LEFT or key == k.KEY_A then d = -1
    elseif key == k.KEY_RIGHT or key == k.KEY_D then d = 1
    elseif key == k.KEY_UP or key == k.KEY_W then d = -W
    elseif key == k.KEY_DOWN or key == k.KEY_S then d = W end
    local confirm = key == k.KEY_RETURN or key == k.KEY_SPACE
    if self.phase == "menu" then
        if d then self.choice = d < 0 and 1 or 2
        elseif confirm then start(self, self.choice) end
    elseif self.phase == "over" then
        if confirm then start(self, self.mode) end
    elseif confirm then
        togglePause(self)
    elseif d and self.phase ~= "pause" then
        local last = self.nextTurn or self.turn or self.direction
        if d == -last then return end
        if self.phase == "ready" then togglePause(self) end
        if d == last or self.nextTurn then return end
        if self.turn then
            self.nextTurn = d
        else
            local phase = self.acc / self.period - 0.5
            if phase > 0 then
                -- At a wall the visible nose stops before the step clock does.
                -- Keep the two distances separate when changing axes (author, 2026-12-13).
                self.driftStart, self.driftDir = phase, self.direction
                self.driftSide = headOffset(self.body[1], self.direction, phase)
                self.driftForward = phase
                self.driftSpan = math.min(1 - phase, 0.25 + phase)
            end
            self.turn = d
        end
    end
end

-- The button belongs to the inventory's cached row. An S with a raised head,
-- a cut-out eye and a tongue that flicks out under the mouse.
local glyph = {
    {5, 0, 4}, {3, 1, 6}, {2, 2, 3}, {6, 2, 1}, {8, 2, 1}, {2, 3, 2}, {6, 3, 3},
    {2, 4, 3}, {3, 5, 5}, {6, 6, 3}, {7, 7, 2}, {1, 8, 2}, {6, 8, 3}, {2, 9, 6}, {3, 10, 3}
}
local function glyphOrigin(x, y, side)
    local size = math.max(11, floor(side * 0.64))
    local pad = floor((side - size) / 2)
    return x + pad, y + pad, size / 11
end

function S.icon(ui, x, y, side, hot)
    local k
    x, y, k = glyphOrigin(x, y, side)
    local c = hot and C.accent or C.text
    for i = 1, #glyph do
        local run = glyph[i]
        local left, top = floor(run[1] * k + 0.5), floor(run[2] * k + 0.5)
        T.rect(ui, x + left, y + top, floor((run[1] + run[3]) * k + 0.5) - left,
            floor((run[2] + 1) * k + 0.5) - top, c)
    end
end

function S.tongue(ui, x, y, side)
    -- Kahlua's % narrows the quotient to int, already too small for this
    -- clock at 830 ms per cycle (author, 30 Dec 2026).
    local now = getTimestampMs()
    if now - floor(now / 830) * 830 < 340 then
        local k
        x, y, k = glyphOrigin(x, y, side)
        T.rect(ui, x + floor(9 * k + 0.5), y + floor(2 * k + 0.5),
            floor(2 * k + 0.5), floor(k + 0.5), C.badText)
    end
end

local function xy(g, p)
    -- Centre the six-row replay in the nine rows above the mode selector.
    return g.gx + (col(p) + 0.5) * g.cs, g.gy + (row(p) + (g.phase == "menu" and 1.5 or 0.5)) * g.cs
end

-- Pixel head, square eyes and a forked tongue (author, 2026-12-13).
local function face(g, x, y, d, now)
    local s = g.cs
    local u, v = abs(d) == 1 and d or 0, abs(d) == W and d / W or 0
    local r = floor(s * 0.27 + 0.5)
    local px = math.max(1, floor(r / 6 + 0.5))
    if now - floor(now / 1650) * 1650 < 270 then
        local tx, ty = x + u * (r + px), y + v * (r + px)
        T.rect(g, tx - (1 + abs(u)) * px, ty - (1 + abs(v)) * px,
            (2 + 2 * abs(u)) * px, (2 + 2 * abs(v)) * px, C.badText)
        for j = -1, 1, 2 do
            T.rect(g, tx + (2 * u + 2 * j * v - 1) * px, ty + (2 * v + 2 * j * u - 1) * px,
                2 * px, 2 * px, C.badText)
        end
    end
    T.rect(g, x - r, y - r, 2 * r, 2 * r, C.accent)
    for j = -1, 1, 2 do
        local ex = x + floor(r * 0.36 + 0.5) * u + floor(r * 0.52 + 0.5) * v * j
        local ey = y + floor(r * 0.36 + 0.5) * v + floor(r * 0.52 + 0.5) * u * j
        T.rect(g, ex - 2 * px, ey - 2 * px, 4 * px, 4 * px, C.bright)
        T.rect(g, ex + (u - 1) * px, ey + (v - 1) * px, 2 * px, 2 * px, C.ink)
    end
end

-- Extend each straight run by half the width at both ends. Adjacent runs
-- share a square at the bend, even as the head and tail slide through it.
local function run(g, x, y, nx, ny, r)
    T.rect(g, math.min(x, nx) - r, math.min(y, ny) - r,
        abs(x - nx) + 2 * r, abs(y - ny) + 2 * r, C.accent)
end

local function axis(d)
    if abs(d) == 1 then return d, 0 end
    return 0, d / W
end

local function snake(g, game, now)
    local b, d = game.body, heading(game)
    local r = floor(g.cs * 0.16 + 0.5)
    local t = game.phase == "over" and 0 or game.acc / game.period - 0.5
    local x, y = xy(g, b[1])
    local tail, first, last = game.previousTail, 2, #b
    if t >= 0 then
        first, tail = 1, nil
        if b[1] + d ~= game.apple then tail, last = b[last], last - 1 end
    end
    local drift, lag = 0, 0
    if game.driftStart and game.phase ~= "over" then
        -- Ease in cell units so a late turn at low speed cannot snap back
        -- in a fixed 50 ms. Settle by the next centre, even across a pickup.
        local u = (t - game.driftStart) / game.driftSpan
        if u >= 1 then
            game.driftStart = nil
        else
            local remaining = 1 - u * u * (3 - 2 * u)
            drift, lag = game.driftSide * remaining, game.driftForward * remaining
        end
    end
    -- Buffer input immediately, but travel to the cell centre before turning.
    -- Both corners of a quick double turn follow the grid axes (author, 2026-12-13).
    local facing = t < 0 and game.direction or d
    local dx, dy = axis(facing)
    local offset = headOffset(b[1], facing, t - lag)
    x = floor(x + offset * dx * g.cs + 0.5)
    y = floor(y + offset * dy * g.cs + 0.5)
    local hx, hy = x, y
    if drift > 0 then
        local ox, oy = axis(game.driftDir)
        hx, hy = floor(x + ox * drift * g.cs + 0.5), floor(y + oy * drift * g.cs + 0.5)
        run(g, x, y, hx, hy, r)
    end
    for i = first, last do
        local nx, ny = xy(g, b[i])
        nx, ny = floor(nx + 0.5), floor(ny + 0.5)
        run(g, x, y, nx, ny, r)
        x, y = nx, ny
    end
    if tail then
        local tx, ty = xy(g, tail)
        local k = t < 0 and -t or 1 - headOffset(b[1], d, t)
        run(g, x, y, floor(x + (tx - x) * k + 0.5), floor(y + (ty - y) * k + 0.5), r)
    end
    face(g, hx, hy, facing, now)
    return hx, hy
end

-- Cache inventory colours for the board (author, 2026-12-13).
local function loadItemArt(g)
    g.icons, g.itemColors = {}, {}
    for i, ft in ipairs(ITEMS) do
        local ok, sample = pcall(instanceItem, ft)
        if ok and sample then
            g.icons[i] = sample:getTex()
            g.itemColors[i] = T.category[T.categoryOf(sample)]
        end
        if not g.itemColors[i] then
            g.itemColors[i] = i <= 3 and T.category.food or T.category.misc
        end
    end
end

-- Keep the timer track at the same height for all captions (author, 2026-12-13).
local function timerLayout(g)
    local font, a = T.fontCaps, g.words
    a.Choc = T.upper(getText("IGUI_KnoxSnake_Choc"))
    a.Mint = T.upper(getText("IGUI_KnoxSnake_Mint"))
    a.Slow = T.upper(getText("IGUI_KnoxSnake_Slow"))
    local _, top1, _, bottom1 = T.inkBox(font, a.Choc)
    local _, top2, _, bottom2 = T.inkBox(font, a.Mint)
    local _, top3, _, bottom3 = T.inkBox(font, a.Slow)
    local height = math.max(bottom1 - top1, bottom2 - top2, bottom3 - top3)
    local bottom = floor((g.foot + height + 1) / 2)
    g.timerBarY = math.min(bottom + g.half, g.foot - F - 1)
end

function S.knoxHotReload()
    local host = KnoxScreen and KnoxScreen.instance
    local g = host and host.snake
    if g then
        loadItemArt(g)
        timerLayout(g)
        if g.mode == 2 then
            if not g.queue then g.queue, g.seen = {}, {} end
            -- A running round may still have a pickup in a legacy dead end.
            if g.phase == "play" or g.phase == "pause" or g.phase == "ready" then
                if g.apple and not hasExit(g, g.apple) then g.apple = freeCell(g, false) or g.apple end
                if g.rare and not hasExit(g, g.rare) then g.rare = freeCell(g, false, true) or g.rare end
            end
        end
        initGains(g)
        initGains(g.demo)
        layoutResult(g, g.result == g.words.Win)
        if not g.scoreRoll then resetRolls(g) end
    end
end

-- Scale about the cell centre and fade all layers together. Keep the frame
-- three screen pixels wide throughout the animation (author, 2026-12-13).
local function item(g, p, id, rare, born, fade)
    local x, y = xy(g, p)
    local s, tex = g.cs, g.icons[id]
    local a = 1
    if born and g.frameAt - born < T.TILE_SETTLE_MS then
        local t = T.anim(math.max(0, g.frameAt - born) / T.TILE_SETTLE_MS, "anim.settle")
        a = 1 - (1 - t) * (1 - t)
    end
    if fade then a = a * (1 - fade * fade) end
    if a <= 0 then return end
    s = s - 2 * floor(s * 0.21 * (1 - a) + 0.5)
    local side = floor(s * 0.82)
    local inset = id == 1 and 1 or 2
    local left, top = x - s / 2 + inset, y - s / 2 + inset
    local size = id == 1 and s - 1 or s - 4
    local frame = id == 1 and C.fits or (rare and C.warn or C.tileFrame)
    T.tileFill(g, left, top, size, size, 1, g.itemColors[id], a)
    T.tileFrame(g, left, top, size, size, frame, a, 3)
    if tex then
        g:drawTextureScaledAspect(tex, floor(x - side / 2), floor(y - side / 2), side, side, a, 1, 1, 1)
    else
        local fallback = T.readyTex("media/ui/knoxdash/disc_44.png")
        if fallback then
            local color, r = id == 1 and C.badText or C.text, s * 0.28
            g:drawTextureScaled(fallback, floor(x - r + 0.5), floor(y - r + 0.5),
                floor(2 * r + 0.5), floor(2 * r + 0.5), a, color.r, color.g, color.b)
        end
    end
end

local function label(g, str, x, y, w, h, color, font, align)
    local r, opts = g.area, g.labelStyle
    r[1], r[2], r[3], r[4] = x, y, w, h
    opts.font, opts.align = font, align or "centre"
    T.label(g, T.fit(str, font, w), r, color, opts)
end

local function button(g, rect, text, primary, primaryColor)
    local opts = g.btnStyle
    opts.primaryColor = primaryColor
    opts.primary, opts.hover = primary, T.inRect(g.mx, g.my, rect)
    T.button(g, rect, text, opts)
end

-- A single 3 px rim runs from the title bar down the sides of the board.
-- Keep Knox's type sizes independent of the smaller play cells (author, 2026-12-13).
local function hints(g, k1, s1, k2, s2, k3, s3)
    local p, width = g.pad, 0
    local row = {{k1, s1}, {k2, s2}}
    if k3 then row[3] = {k3, s3} end
    for i, pair in ipairs(row) do
        pair[1], pair[2] = T.upper(pair[1]), T.upper(pair[2])
        pair.keyW = T.measure(T.fontTile, pair[1]) + p + 2 * F
        pair.labelW = T.measure(T.fontTile, pair[2])
        width = width + pair.keyW + g.half + pair.labelW
        if i > 1 then width = width + 2 * p end
    end
    -- Fallback fonts at small resolutions may have wider key names.
    local limit = W * g.cs - 2 * p
    if width > limit then
        local trim = math.ceil((width - limit) / #row)
        for _, pair in ipairs(row) do
            local cut = math.min(trim, math.max(0, pair.labelW - p))
            pair.labelW, width = pair.labelW - cut, width - cut
        end
    end
    row.x = g.cx - floor(width / 2)
    return row
end

-- Reserve the widest score up front so neither the mode nor the captions
-- shift when the running score gains another digit.
local function headerLayout(g)
    local p, a = g.pad, g.words
    local left = g.wx + F + p
    local right = g.headerRight
    g.titleX = left + g.logoSize + g.half
    g.digitsW = T.measure(T.fontTab, "888") + 2
    g.bestW = T.measure(T.fontTile, a.Best) + g.half + g.digitsW
    g.scoreW = T.measure(T.fontTile, a.Score) + g.half + g.digitsW
    g.bestX = right - g.bestW
    g.scoreX = g.bestX - p - g.scoreW
    local modeW = math.max(T.measure(T.fontTile, a.Classic), T.measure(T.fontTile, a.Clutter))
    local room = g.scoreX - g.titleX - 4 * p - modeW
    g.titleFont = T.measure(T.fontTab, a.Title) <= room and T.fontTab or T.fontCaps
    g.title = T.measure(g.titleFont, a.Title) <= room and a.Title or a.Short
    g.titleW = T.measure(g.titleFont, g.title)
    g.modeX = g.titleX + g.titleW + 2 * p
    g.modeW = g.scoreX - g.modeX - p
end

local function layout(g, width, height)
    local c = math.min(math.max(30, floor(T.cell * 0.875 + 0.5)),
        floor((height - 24) / 15), floor((width - 32) / W))
    local p = floor(c / 4 + 0.5)
    local half = floor(p / 2)
    local w, h = W * c, H * c
    local head = math.max(32, c + half)
    local foot = math.max(30, 4 * p)
    local ww, wh = w + 5, h + 5 + head + foot + 2 * F
    local wx, wy = floor((width - ww) / 2), floor((height - wh) / 2)
    local x, y = wx + 2, wy + F + head + 2
    local mid, cy = x + w / 2, y + h / 2
    g.gx, g.gy, g.cs, g.cx, g.cy = x, y, c, mid, cy
    g.wx, g.wy, g.ww, g.wh = wx, wy, ww, wh
    g.pad, g.half, g.head, g.foot = p, half, head, foot
    timerLayout(g)
    g.logoSize = math.max(22, 3 * p)
    g.logoInset = floor((head - g.logoSize) / 2)
    -- Grow the close button about its centre, keeping the logo and captions fixed (author, 2026-12-13).
    local close = g.logoSize + 2 * math.max(1, floor(p / 7 + 0.5))
    local inset = floor((head - close) / 2)
    g.exit = {wx + ww - F - inset - close, wy + F + inset, close, close}
    g.headerRight = wx + ww - F - 2 * p - g.logoSize
    g.area, g.labelStyle, g.btnStyle = {}, {}, {framePx = F}
    headerLayout(g)

    -- The two counters share their horizontal centres with the actions.
    local a = g.words
    local bh = math.max(24, 3 * p + half)
    local bw = math.min(6 * c, math.max(floor(4.5 * c),
        T.measure(T.fontCaps, T.upper(a.Modes)) + 2 * p,
        T.measure(T.fontCaps, T.upper(a.Retry)) + 2 * p))
    local pw = 2 * (bw + p + F + half)
    local left = mid - pw / 2
    g.resultBox = {left, 0, pw, 0}
    g.retry = {left + F + p, 0, bw, bh}
    g.modes = {mid + half, 0, bw, bh}
    layoutResult(g, false)
    local pauseW, pauseH = bw + 2 * (p + F), head + 2 * p + bh + 2 * F
    local pauseY = cy - floor(pauseH / 2)
    g.pauseBox = {mid - floor(pauseW / 2), pauseY, pauseW, pauseH}
    g.resume = {g.pauseBox[1] + p + F, pauseY + pauseH - F - p - bh, bw, bh}

    -- Nine rows for the live replay, three for the mode selector.
    local menuY = y + 9 * c
    local cardW = 8 * c - p - half - 1
    g.modeBox = {x + 1, menuY, w - 1, 3 * c}
    g.classic = {mid - half - cardW, menuY + F + p, cardW, c}
    g.clutter = {mid + half, menuY + F + p, cardW + 1, c}
    g.slideRects = {g.exit, g.resultBox, g.retry, g.modes, g.pauseBox, g.resume,
        g.modeBox, g.classic, g.clutter}
    g.rise = 12 * math.min(width / 1920, height / 1080)
    g.help = {
        menu = hints(g, a.MoveKeys, a.Modes, "Enter", a.Select, "Esc", a.Exit),
        ready = hints(g, a.MoveKeys, a.Start, "Esc", a.Exit),
        play = hints(g, a.MoveKeys, a.Move, a.Space, a.PauseKey, "Esc", a.Exit),
        pause = hints(g, a.Space, a.Continue, "Esc", a.Exit),
        over = hints(g, "Enter", a.Retry, "Esc", a.Exit)
    }
end

local function footer(g, info, color, bar)
    local p = g.pad
    local y = g.wy + g.wh - F - g.foot
    local h = math.max(20, 2 * p + g.half)
    if info then
        local width = 8 * g.cs
        local tx, ty = g.wx + floor((g.ww - width + 1) / 2), y + g.timerBarY
        -- Centre the visible ink between the grid rim and the top of the track.
        g.labelStyle.inkRef = info
        label(g, info, tx, y, width, ty - y, color, T.fontCaps)
        g.labelStyle.inkRef = nil
        T.rect(g, tx, ty, width, F, C.tileEdge)
        T.rect(g, tx, ty, math.max(1, floor(width * bar + 0.5)), F, color)
        return
    end
    local row = g.help[g.phase]
    local x = row.x
    y = y + floor((g.foot - h) / 2)
    for _, pair in ipairs(row) do
        T.rect(g, x, y, pair.keyW, h, C.header)
        T.tileFrame(g, x, y, pair.keyW, h, C.tileEdge, 1, F)
        label(g, pair[1], x, y, pair.keyW, h, C.bright, T.fontTile)
        x = x + pair.keyW + g.half
        label(g, pair[2], x, y, pair.labelW, h, C.text, T.fontTile)
        x = x + pair.labelW + 2 * p
    end
end

local function symbol(g, tex, x, y, size, color)
    if tex then g:drawTextureScaledAspect(tex, x, y, size, size, 1, color.r, color.g, color.b) end
end

local function scoreNumber(g, roll, value, x, y, w, h, color)
    -- Keep the rolling digits inside their row, centred like the static labels.
    local inset = g.half
    T.rollNumber(g, roll, value, x, y + inset, w, h - 2 * inset,
        color.r, color.g, color.b, 1, T.fontTab)
end

local function counter(g, x, y, width, name, value, color, roll)
    local tw = width - g.digitsW - g.half
    label(g, name, x, y, tw, g.head, C.dim, T.fontTile)
    scoreNumber(g, roll, value, x + tw + g.half, y, g.digitsW, g.head, color)
end

local function chrome(g)
    local x, y, w, p = g.wx + F, g.wy + F, g.ww - 2 * F, g.pad
    local a, exit = g.words, g.exit
    T.rect(g, 0, 0, g.width, g.height, C.screen, 0.78)
    T.rect(g, g.wx, g.wy, g.ww, g.wh, C.window)
    T.tileFrame(g, g.wx, g.wy, g.ww, g.wh, C.tileEdge, 1, F)
    T.rect(g, x, y, w, g.head, C.header)
    S.icon(g, x + p, y + g.logoInset, g.logoSize, true)
    T.closeButton(g, exit[1], exit[2], exit[3], T.inRect(g.mx, g.my, exit), F)
    if g.phase == "menu" then
        label(g, a.Title, g.titleX, y, g.headerRight - g.titleX, g.head, C.bright, T.fontTab, "left")
        return
    end
    label(g, g.title, g.titleX, y, g.titleW, g.head, C.bright, g.titleFont)
    T.rect(g, g.modeX - p - 1, y + p, F, g.head - 2 * p, C.tileEdge)
    label(g, g.mode == 1 and a.Classic or a.Clutter, g.modeX, y, g.modeW, g.head, C.dim, T.fontTile, "left")
    counter(g, g.scoreX, y, g.scoreW, a.Score, g.points, C.accent, g.scoreRoll)
    counter(g, g.bestX, y, g.bestW, a.Best, g.record, C.bright, g.bestRoll)
end

local function panel(g, box, edge)
    T.rect(g, box[1], box[2], box[3], box[4], C.window)
    T.tileFrame(g, box[1], box[2], box[3], box[4], edge, 1, F)
end

-- Keep a chosen slot until the moving head, body or another pickup needs it.
local hintX = {0, 0, 1, -1, 1, -1, 1, -1}
local hintY = {-1, 1, 0, 0, -1, -1, 1, 1}
local function hintSlot(ui, game, gain, hx, hy)
    local cx, cy = col(gain.cell), row(gain.cell)
    local ahead = game.body[1] + heading(game)
    for i = 0, 7 do
        local side = 1 + (gain.side - 1 + i) % 8
        local x, y = cx + hintX[side], cy + hintY[side]
        if x >= 0 and x < W and y >= 0 and y < (game.replay and 6 or H) then
            local p = cell(x, y)
            if not game.taken[p] and p ~= game.previousTail and p ~= ahead
                    and not game.blocks[p] and p ~= game.apple and p ~= game.rare
                    and game.hintSlots[p] ~= game.hintFrame then
                local px, py = xy(ui, p)
                -- The moving head can extend outside the logical cell.
                if abs(px - hx) >= ui.cs - 1 or abs(py - hy) >= ui.cs - 1 then
                    game.hintSlots[p], gain.side = game.hintFrame, side
                    return px, py
                end
            end
        end
    end
end

local function drawGains(ui, game, hx, hy)
    if game.gainCount == 0 or game.phase ~= "play" then return end
    local s, r, opts = ui.cs, ui.area, ui.labelStyle
    local last = game.gains[1 + (game.gainCount - 1) % #game.gains]
    if game.elapsed - last.at >= GAIN_MS then game.gainCount = 0 return end
    local animate = T.animOn("anim.settle")
    local shadow = math.max(1, floor(s / 24))
    game.hintFrame = game.hintFrame + 1
    for i = game.gainCount - 1, math.max(0, game.gainCount - #game.gains), -1 do
        local gain = game.gains[1 + i % #game.gains]
        local t = (game.elapsed - gain.at) / GAIN_MS
        if t >= 1 then break end
        local x, y = hintSlot(ui, game, gain, hx, hy)
        if x then
            local rise = animate and (1 - (1 - t) * (1 - t)) or 0.5
            local alpha = animate and math.min(1, (1 - t) * 3) or 1
            local text = GAIN_TEXT[gain.id]
            r[1], r[3], r[4] = floor(x - s / 2 + 0.5), s, 2 * ui.pad
            r[2] = floor(y + (0.18 - 0.36 * rise) * s - ui.pad + 0.5)
            opts.font, opts.align, opts.a = T.fontTab, "centre", alpha
            r[2] = r[2] + shadow
            T.label(ui, text, r, C.screen, opts)
            r[2] = r[2] - shadow
            T.label(ui, text, r, gain.id == 1 and C.fits or C.warn, opts)
        end
    end
    opts.a = nil
end

-- Draw either a real round or a replay with the same board, items and timing.
local function drawBoard(ui, game, now)
    local a = ui.words
    local info, color, bar
    if game.fadingRare then
        local fade = T.anim((now - game.fadeAt) / T.TILE_SETTLE_MS, "anim.settle")
        if fade < 1 then item(ui, game.fadingRare, game.fadingKind, true, nil, fade)
        else game.fadingRare = nil end
    end
    for p, id in pairs(game.blocks) do item(ui, p, id, false, game.blockAt[p]) end
    if game.apple then item(ui, game.apple, 1, false, game.appleAt) end
    if game.rare then
        item(ui, game.rare, game.kind, true, game.rareAt)
        info = game.kind == 2 and a.Choc or a.Mint
        color, bar = C.warn, (game.expires - game.elapsed) / RARE_MS
    elseif game.elapsed < game.slowUntil then
        info, color, bar = a.Slow, C.accent, (game.slowUntil - game.elapsed) / MINT_MS
    end
    if game.bite and game.phase ~= "over" and game.acc < game.period * 0.45 then
        local t = game.acc / game.period
        local fade = T.animOn("anim.settle") and t / 0.45 or (t < 0.12 and 0 or 1)
        item(ui, game.body[1], game.bite, true, game.biteAt, fade)
    end
    local hx, hy = snake(ui, game, now)
    drawGains(ui, game, hx, hy)
    return info, color, bar
end

local function itemIcon(g, id, x, y, side)
    local tex = g.icons[id]
    if not tex then return end
    g:drawTextureScaledAspect(tex, x, y, side, side, 1, 1, 1, 1)
end

-- Use the same item art as the board. A star marks each mode's own record.
local function modeButton(g, r, index, name)
    local active = g.choice == index
    local x, y, w, h = r[1], r[2], r[3], r[4]
    local p, small = g.pad, g.half
    local opts = g.btnStyle
    opts.active = active
    button(g, r, "", false)
    opts.active = nil
    if active then T.rect(g, x + F, y + F, w - 2 * F, h - 2 * F, C.accent, 0.12) end
    local color = active and C.accent or C.text
    local icon = h - 2 * small
    local star = floor(h * 0.38 + 0.5)
    local value = g.records[index]
    local valueW = T.measure(T.fontCaps, value)
    local valueX = x + w - p - valueW
    local starX = valueX - small - star
    itemIcon(g, index == 1 and 1 or 6, x + small, y + small, icon)
    local titleX = x + icon + 2 * small
    label(g, name, titleX, y, starX - small - titleX, h, color, T.fontCaps, "left")
    symbol(g, g.star, starX, y + floor((h - star) / 2), star, active and C.warn or C.dim)
    label(g, value, valueX, y, valueW, h, color, T.fontCaps)
end

local function menu(g, now)
    local a, box, p = g.words, g.modeBox, g.pad
    local demo = g.demo
    if demo.mode ~= g.choice or (demo.phase == "over" and now >= demo.restartAt) then
        demo.replay = replays[g.choice]
        start(demo, g.choice, now)
    end
    demo.frameAt = now
    advance(demo, now)
    drawBoard(g, demo, now)
    local x, y, w, h = box[1], box[2], box[3], box[4]
    T.rect(g, x, y, w, h, C.window)
    T.rect(g, x, y, w, F, C.tileEdge)
    modeButton(g, g.left, 1, a.Classic)
    modeButton(g, g.right, 2, a.Clutter)
    local top = g.left[2] + g.left[4] + g.half
    local line = floor((y + h - g.half - top) / 2)
    label(g, g.choice == 1 and a.Simple or a.Mess, x + p, top, w - 2 * p, line, C.text, T.fontText)
    label(g, a.Rares, x + p, top + line, w - 2 * p, line, C.dim, T.fontTile)
end

local function tally(g, rect, y, id, caption, value, roll)
    local h, gap = 5 * g.pad, g.half
    local side = floor(g.cs * 0.65 + 0.5)
    local vw = T.measure(T.fontTab, value)
    local tw = math.max(0, math.min(T.measure(T.fontTile, caption), rect[3] - side - vw - 2 * gap))
    local x = rect[1] + floor((rect[3] - side - tw - vw - 2 * gap) / 2)
    itemIcon(g, id, x, y + floor((h - side) / 2), side)
    x = x + side + gap
    label(g, caption, x, y, tw, h, C.text, T.fontTile)
    scoreNumber(g, roll, value, x + tw + gap, y, vw, h, C.accent)
end

local function overlay(g)
    local paused, a, p = g.phase == "pause", g.words, g.pad
    local box = paused and g.pauseBox or g.resultBox
    local head = paused and g.head or g.resultHead
    local x, y, w = box[1] + F, box[2] + F, box[3] - 2 * F
    -- Only a loss gets a full red rim and a matching retry button (author, 2026-12-13).
    local lossColor = not paused and g.result == a.Lost and C.badText or nil
    T.rect(g, g.gx, g.gy, W * g.cs, H * g.cs, C.screen, 0.66)
    panel(g, box, lossColor or C.tileEdge)
    T.rect(g, x, y, w, head, C.header)
    if not lossColor then T.rect(g, box[1], box[2], box[3], F, paused and C.accent or C.good) end
    if paused then
        label(g, a.Paused, x, y, w, g.head, C.bright, T.fontTab)
        button(g, g.resume, a.Continue, true)
        return
    end
    local clock = floor(g.cs * 0.45 + 0.5)
    local timeW = T.measure(T.fontCaps, g.survival)
    local tx = x + w - p - timeW
    local clockX = tx - g.half - clock
    local titleW = math.min(T.measure(T.fontTab, g.result), clockX - x - 2 * p)
    label(g, g.result, x + p, y, titleW, head, C.bright, T.fontTab)
    symbol(g, g.clockIcon, clockX, y + floor((head - clock) / 2), clock, C.dim)
    label(g, g.survival, tx, y, timeW, head, C.text, T.fontCaps)
    if g.high then
        local startX = x + 2 * p + titleW
        local room = clockX - p - startX
        if room >= T.measure(T.fontTab, a.New) then
            label(g, a.New, startX, y, room, head, C.warn, T.fontTab)
        elseif room >= clock then
            symbol(g, g.star, startX + floor((room - clock) / 2), y + floor((head - clock) / 2), clock, C.warn)
        end
    end
    y = y + head
    T.rect(g, g.cx - 1, y + p + g.half, F, 3 * p - 2 * g.half, C.tileEdge)
    tally(g, g.left, y, 1, a.Apples, g.appleTotal, g.appleRoll)
    tally(g, g.right, y, 3, a.Bonuses, g.bonusTotal, g.bonusRoll)
    button(g, g.left, a.Retry, true, lossColor)
    button(g, g.right, a.Modes, false)
end

local function drawWindow(self, now)
    local x, y, c = self.gx, self.gy, self.cs
    local w, h = W * c, H * c
    self.mx, self.my = self:getMouseX(), self:getMouseY()
    chrome(self)
    KnoxGridView.drawRectGrid(self, x, y, w, h, c, 1)
    local info, color, bar
    if self.phase == "menu" then
        menu(self, now)
    else
        info, color, bar = drawBoard(self, self, now)
        if self.phase == "pause" or self.phase == "over" then
            overlay(self)
            info, bar = nil, nil
        end
    end
    -- The grid's perimeter is always opaque, even underneath the dimmer.
    T.tileFrame(self, x - 2, y - 2, w + 5, h + 5, C.tileEdge, 1, F)
    footer(self, info, color, bar)
end

-- Match KnoxSettings' 350 ms ease-in-out and 12 px rise at 1080p.
-- All interactive rectangles move with the ink, including during a quick click.
local function slide(g, offset)
    local dy = offset - (g.offset or 0)
    if dy == 0 then return end
    g.offset = offset
    g.wy, g.gy, g.cy = g.wy + dy, g.gy + dy, g.cy + dy
    for _, r in ipairs(g.slideRects) do r[2] = r[2] + dy end
end

-- Esc and the cross return to inventory. A normal inventory toggle takes
-- the host with it. Forced host teardown still calls close() immediately.
local function finishExit(g)
    local host = g.host
    if host.snake ~= g then return end
    g:close()
    if g.closeHost then host:close() end
end

function S:leave(closeHost)
    if self.closing then return end
    self.closeHost, self.pressed = closeHost, nil
    if not T.animOn() then finishExit(self) return end
    local now = getTimestampMs()
    self.exitFrom = self.opened and math.min(1, math.max(0, (now - self.opened) / 350)) or 1
    self.closing = now
end

function S:render()
    local now = getTimestampMs()
    if not self.closing then
        self.frameAt = now
        advance(self, now)
    end
    if self.closing or self.opened then
        local progress
        if self.closing then
            progress = self.exitFrom - (now - self.closing) / 300
            if progress <= 0 or not T.animOn() then finishExit(self) return end
            now = self.frameAt or self.closing
        else
            progress = T.anim((now - self.opened) / 350)
        end
        local opacity = T.easeInOut(progress)
        slide(self, floor(self.rise * (1 - opacity) + 0.5))
        if opacity < 1 then
            T.uiPartAlpha(opacity)
            local ok, err = pcall(drawWindow, self, now)
            T.uiPartAlpha(1)
            if not ok then error(err, 0) end
            return
        end
        self.opened = nil
    end
    drawWindow(self, now)
end

local function target(g, x, y)
    if T.inRect(x, y, g.exit) then return "exit" end
    if g.phase == "pause" and T.inRect(x, y, g.resume) then return "resume" end
    if g.phase == "menu" or g.phase == "over" then
        if T.inRect(x, y, g.left) then return "left" end
        if T.inRect(x, y, g.right) then return "right" end
    end
end

function S:onMouseMove(dx, dy)
    if self.closing then return true end
    if self.phase == "menu" then
        local hit = target(self, self:getMouseX(), self:getMouseY())
        if hit == "left" or hit == "right" then self.choice = hit == "left" and 1 or 2 end
    end
    return true
end

function S:onMouseDown(x, y)
    if self.closing then return true end
    self.pressed = target(self, x, y)
    return true
end

function S:onMouseUp(x, y)
    local hit = self.pressed
    self.pressed = nil
    if not hit or hit ~= target(self, x, y) then return true end
    if hit == "exit" then
        self:leave()
    elseif hit == "resume" then
        togglePause(self)
    elseif self.phase == "menu" then
        self.choice = hit == "left" and 1 or 2
        start(self, self.choice)
    elseif hit == "left" then
        start(self, self.mode)
    else
        self:showModes()
    end
    return true
end

function S:onRightMouseDown() return true end
function S:onRightMouseUp() return true end
function S:onMouseWheel() return true end

function S:showModes()
    self.phase = "menu"
    self.left, self.right = self.classic, self.clutter
    self.demo.mode = nil
    for i = 1, 2 do self.records[i] = tostring(self.best[i]) end
end

function S:close()
    if self.host.snake ~= self then return end
    self.host.snake = nil
    if self.blocked then
        self.blocked:setBlockMovement(false)
        self.blocked = nil
    end
    self:setVisible(false)
    self:removeFromUIManager()
    saveBest(self)
end

local keys = {"Title", "Classic", "Clutter", "Simple", "Mess", "Rares", "MoveKeys",
    "Move", "Space", "PauseKey", "Exit", "Select", "Start", "Apples", "Bonuses",
    "Paused", "Continue", "Lost", "Win", "New", "Retry", "Modes", "Short", "Score", "Best"}

function S.open(host)
    if host.snake or KnoxDrag.isActive() then return end
    if host:searchFocused() then host.searchBox:unfocus() end
    KnoxTooltip.reset()
    local g = ISUIElement:new(0, 0, host:getWidth(), host:getHeight())
    setmetatable(g, S)
    S.__index = S
    g.host, g.choice, g.best, g.records = host, 1, {0, 0}, {}
    g.words = {}
    for _, key in ipairs(keys) do g.words[key] = getText("IGUI_KnoxSnake_" .. key) end
    local a = g.words
    a.Classic, a.Clutter = T.upper(a.Classic), T.upper(a.Clutter)
    a.Apples, a.Bonuses = T.upper(a.Apples), T.upper(a.Bonuses)
    g.star = getTexture("media/ui/knox_star.png")
    g.clockIcon = getTexture("media/ui/knoxicons/menu_clock.png")
    loadItemArt(g)
    pcall(readScores, g.best)
    layout(g, host:getWidth(), host:getHeight())
    g.demo = {body = {}, blockAt = {}, taken = {}, blocks = {}, near = {}}
    initGains(g)
    initGains(g.demo)
    g.opened = getTimestampMs()
    g:showModes()
    g:initialise()
    g:instantiate()
    g:addToUIManager()
    g:setAlwaysOnTop(true)
    host.snake = g
    -- Same ownership rule as the game's on-screen keyboard.
    local player = host:player()
    if player and not player:isBlockMovement() then
        player:setBlockMovement(true)
        g.blocked = player
    end
end
