-- Knox's own window for a stove's and a microwave's settings, in place of the
-- game's (two dials and two buttons): temperature and timer as stepped
-- sliders with the same stops as the game's dials, a switch, what it is doing
-- now. Opened by the game's own action (ISOvenUITimedAction: the context menu's
-- "Settings", the header button of the Knox screen), so walking up to the stove
-- stays the game's.

require "ISUI/ISPanel"
require "ISUI/ISWorldObjectContextMenu"
require "Knox/KnoxTheme"
require "Knox/KnoxWindowDrag"
require "Knox/KnoxStove"

KnoxStoveWindow = KnoxStoveWindow or ISPanel:derive("KnoxStoveWindow")
local W = KnoxStoveWindow
local T = KnoxTheme
local S = KnoxStove
local inRect = T.inRect

local TEMPS, TIMES = T.OVEN_TEMPERATURES, T.OVEN_TIMERS

function W:new(character, oven, microwave)
    local c = T.cell
    local o = ISPanel:new(0, 0, c * 8, c * 5)
    setmetatable(o, self)
    self.__index = self
    o.character = character
    o.playerNum = character:getPlayerNum()
    o.oven = oven
    o.kind = microwave and "microwave" or "stove"
    o.background = false
    o.moveWithMouse = false
    return o
end

local function nearest(list, value)
    local best, bestD = 1, nil
    for i, v in ipairs(list) do
        local d = math.abs(v - value)
        if not bestD or d < bestD then best, bestD = i, d end
    end
    return best
end

function W:layout()
    local pad, c = T.pad, T.cell
    local ft, fc = T.fontH(T.fontText), T.fontH(T.fontCaps)
    local R = {}
    R.headerH = T.sectionH + 6
    local w = self:getWidth()
    local s = R.headerH - 10
    R.x = {w - s - 6, 5, s, s}
    local y = R.headerH + pad
    local trackH = math.max(14, math.floor(c * 0.36))
    R.tempLabelY = y
    y = y + fc + 6
    R.temp = {pad * 2, y, w - pad * 4, trackH}
    y = y + trackH + pad + 4
    R.timeLabelY = y
    y = y + fc + 6
    R.time = {pad * 2, y, w - pad * 4, trackH}
    y = y + trackH + pad + 6
    local bh = fc + 12
    local bw = math.max(T.buttonW(getText("ContextMenu_Turn_On")), T.buttonW(getText("ContextMenu_Turn_Off"))) + 16
    R.power = {pad * 2, y, bw, bh}
    R.statusX, R.statusY = pad * 2 + bw + pad, y + math.floor((bh - ft) / 2)
    y = y + bh + pad + 2
    self:setHeight(y)
    self.R = R
end

function W:createChildren()
    self:layout()
end

function W:powered()
    local c = self.oven:getContainer()
    return c ~= nil and c:isPowered()
end

-- Audit, 2026-12-30. An unconfirmed drag belongs to this window only.
-- Chain quick wheel notches against the previous request until the native
-- sync catches up, a different value arrives or the short wait expires.
local function pending(self, field, raw)
    local q = self.sent and self.sent[field]
    if not q then return nil end
    -- Five minutes selected with four left looks like an instant
    -- confirmation until B42 resets the elapsed time. The next notch
    -- must start at five even if the native sync is still in flight.
    local restarted = q.restart and self.oven:Activated() and self.oven:isRunningFor() >= q.restart
    if (raw == q.value and not restarted) or not q.seen[raw] or getTimestampMs() - q.at >= 1500 then
        self.sent[field] = nil
        return nil
    end
    return q
end

local function current(self, field)
    local oven, raw = self.oven
    if field == "temp" then raw = oven:getMaxTemperature()
    elseif field == "time" then raw = oven:getTimer()
    else raw = oven:Activated() end
    local q = pending(self, field, raw)
    if q then return q.value end
    return raw
end

--- Minutes left on the timer (as set, while it isn't running).
function W:minutes()
    if self.preview and self.preview.field == "time" then return self.preview.value / 60 end
    local t = self.oven:getTimer() or 0
    local q = pending(self, "time", t)
    if q then return q.value / 60 end
    if t <= 0 then return 0 end
    return math.max(0, math.ceil((t - (self.oven:isRunningFor() or 0)) / 60))
end

function W:tempIndex()
    local t = self.preview and self.preview.field == "temp" and self.preview.value or current(self, "temp")
    return nearest(TEMPS[self.kind], t or 0)
end
function W:timeIndex() return nearest(TIMES[self.kind], self:minutes()) end

function W:tempText(v)
    return T.ovenTemperatureText(v, getCore():isCelsius())
end

-- Audit, 2026-12-30. An item can vanish between the frame and mouse-up.
local function inReach(self)
    local oven, chr = self.oven, self.character
    local square = oven and oven:getSquare()
    return square and oven:getObjectIndex() >= 0 and T.windowPlayer(chr, self.playerNum)
        and math.floor(chr:getZ()) == square:getZ() and chr:DistTo(oven:getX(), oven:getY()) <= 3
end

-- Watching the stove from three tiles away is fine. Operating it needs
-- the same unobstructed adjacent tile as the game's walk-up action.
local function canOperate(self)
    local oven = self.oven
    return not self.foldMs and inReach(self)
        and oven:getContainer() and not oven:isBroken() and S.canUse(self.character, oven:getSquare())
end

local function request(self, field, value, done, wheel)
    local oven = self.oven
    local q = self.preview
    if done then self.preview = nil end
    if (done or not q) and not canOperate(self) then return end
    if not q then
        if not field then return end
        local sq = oven:getSquare()
        q = {field = field, before = current(self, field), on = current(self, "power"), value = value,
            x = sq:getX(), y = sq:getY(), z = sq:getZ(), index = oven:getObjectIndex(),
            sprite = oven:getSpriteName() or "", micro = self.kind == "microwave"}
    elseif field then
        if q.field ~= field then return end
        q.value = value
    end
    if not done then self.preview = q return end
    local sq = oven:getSquare()
    if q.index ~= oven:getObjectIndex() or (oven:getSpriteName() or "") ~= q.sprite
            or sq:getX() ~= q.x or sq:getY() ~= q.y or sq:getZ() ~= q.z
            or q.on ~= current(self, "power") then return end
    local sent = self.sent
    -- Our own previous click may have been confirmed during this drag.
    -- Only the server knows whether it supplied this exact new default.
    if q.before ~= current(self, q.field) and not (sent and getTimestampMs() - sent.at < 1500
            and (sent.field == "power" or (sent.field == "temp" and q.field == "time"))) then return end
    -- Choosing the original five minutes with four left is a new countdown.
    if q.before == q.value and not (q.field == "time" and q.on and q.value > 0
            and oven:isRunningFor() > 0) then return end
    sent = sent or {}
    local wait = sent[q.field] or {seen = {}}
    wait.seen[q.before] = true
    local elapsed = q.field == "time" and q.on and q.value == oven:getTimer() and oven:isRunningFor()
    wait.restart = elapsed and elapsed > 0 and elapsed or nil
    wait.value, wait.at = q.value, getTimestampMs()
    -- Zero switches an active microwave off. It is not a skippable stop.
    local dial = wheel and not (q.micro and q.on and q.field == "time" and q.value == 0) and q.field
    KnoxCommandOrder.stamp(sent, q, 1500, wait.at, dial)
    sent.field = q.field
    sent[q.field] = wait
    self.sent = sent
    sendClientCommand(self.character, "Knox", "stove", q)
end

--- Write the sliders' stops into the stove; `done`: tell the game it is settled.
function W:apply(tempI, timeI, done, wheel)
    if isClient() then
        if tempI then request(self, "temp", TEMPS[self.kind][tempI], done, wheel)
        elseif timeI then request(self, "time", TIMES[self.kind][timeI] * 60, done, wheel)
        else request(self, nil, nil, done) end
        return
    end
    if not canOperate(self) then return end
    local oven = self.oven
    if tempI then oven:setMaxTemperature(TEMPS[self.kind][tempI]) end
    if timeI then oven:setTimer(TIMES[self.kind][timeI] * 60) end
    if done then oven:sync() end
    if oven.syncSpriteGridObjects then oven:syncSpriteGridObjects(false, done == true) end
end

function W:toggle()
    if self.preview or not canOperate(self) or not self:powered() then return end
    local oven = self.oven
    if self.kind == "stove" then self.character:playSound("ToggleStove") end   -- (the game's microwave switch is silent)
    if isClient() then request(self, "power", not current(self, "power"), true) return end
    sendClientCommand(self.character, "stove", "setOvenParamsAndToggle",
        {x = oven:getX(), y = oven:getY(), z = oven:getZ(), timer = oven:getTimer(), maxTemperature = oven:getMaxTemperature()})
end

-- Drawing ----------------------------------------------------------------------------

--- A stepped slider: a track with a tick at every stop, sand up to the knob.
local function drawSlider(ui, r, n, index, hot)
    local x, y, w, h = r[1], r[2], r[3], r[4]
    local mid = y + math.floor(h / 2)
    T.rect(ui, x, mid - 2, w, 4, T.color.line)
    local kx = x + math.floor((w - 1) * (index - 1) / math.max(1, n - 1))
    T.rect(ui, x, mid - 2, kx - x, 4, T.color.accent)
    for i = 1, n do
        local tx = x + math.floor((w - 1) * (i - 1) / math.max(1, n - 1))
        T.rect(ui, tx, mid - 5, 1, 10, i <= index and T.color.accent or T.color.tileEdge)
    end
    local kw = math.max(8, math.floor(h * 0.5))
    T.rect(ui, kx - math.floor(kw / 2), y, kw, h, hot and T.color.bright or T.color.accent)
end

local powerStyle = {}
function W:prerender()
    if T.unfold(self) then return end   -- opening or closing: only its plate
    local oven = self.oven
    -- walked away, the stove is gone, or the character is dead (as the TV's and the radio's windows)
    if not inReach(self) then
        self:close()
        return
    end
    local R = self.R
    local w, h = self:getWidth(), self:getHeight()
    local pad = T.pad
    local mx, my = self:getMouseX(), self:getMouseY()
    local over = self:isMouseOver()

    self:drawRect(4, 6, w, h, 0.45, 0, 0, 0)
    T.rect(self, 0, 0, w, h, T.color.window)
    T.rect(self, 0, 0, w, R.headerH, T.color.header)
    T.tileFrame(self, 0, 0, w, h, T.color.accent)
    T.text(self, T.upper(getText(self.kind == "microwave" and "IGUI_Knox_Microwave" or "IGUI_Knox_Stove")),
        pad, math.floor((R.headerH - T.fontH(T.fontCaps)) / 2), T.color.text, T.fontCaps)
    T.closeButton(self, R.x[1], R.x[2], R.x[3], over and inRect(mx, my, R.x))

    local temps, times = TEMPS[self.kind], TIMES[self.kind]
    local minutes = self:minutes()
    local ti, mi = self:tempIndex(), nearest(times, minutes)
    T.text(self, T.upper(getText("IGUI_Temperature")), pad * 2, R.tempLabelY, T.color.dim, T.fontCaps)
    T.textRight(self, self:tempText(temps[ti]), w - pad * 2, R.tempLabelY, T.color.accent, T.fontCaps)
    drawSlider(self, R.temp, #temps, ti, self.sliding == "temp" or (over and inRect(mx, my, R.temp)))

    T.text(self, T.upper(getText("IGUI_Timer")), pad * 2, R.timeLabelY, T.color.dim, T.fontCaps)
    local timeText = (minutes <= 0) and getText("IGUI_Knox_Stove_NoTimer")
        or (tostring(minutes) .. " " .. getText("IGUI_Knox_Minutes"))
    T.textRight(self, timeText, w - pad * 2, R.timeLabelY, T.color.accent, T.fontCaps)
    drawSlider(self, R.time, #times, mi, self.sliding == "time" or (over and inRect(mx, my, R.time)))

    local on, powered = oven:Activated(), self:powered()
    powerStyle.primary, powerStyle.hover, powerStyle.disabled = on, over and inRect(mx, my, R.power), not powered
    T.button(self, R.power, getText(on and "ContextMenu_Turn_Off" or "ContextMenu_Turn_On"), powerStyle)
    local status, color
    if not powered then
        status, color = getText("IGUI_Knox_Stove_NoPower"), T.color.bad
    elseif on then
        status, color = getText("IGUI_Knox_Stove_On"), T.color.good
    else
        status, color = getText("IGUI_Knox_Stove_Off"), T.color.dim
    end
    T.text(self, T.fit(status, T.fontText, w - R.statusX - pad), R.statusX, R.statusY, color, T.fontText)
end

-- Input --------------------------------------------------------------------------------

local function stopAt(r, n, x)
    local f = (x - r[1]) / math.max(1, r[3] - 1)
    return math.max(1, math.min(n, math.floor(f * (n - 1) + 0.5) + 1))
end

function W:slide()
    local x = self:getMouseX()
    if self.sliding == "temp" then
        self:apply(stopAt(self.R.temp, #TEMPS[self.kind], x), nil, false)
    elseif self.sliding == "time" then
        self:apply(nil, stopAt(self.R.time, #TIMES[self.kind], x), false)
    end
end

function W:onMouseDown(x, y)
    if self.foldMs then return true end   -- folding away: no longer there to click
    self:bringToTop()
    local R = self.R
    if inRect(x, y, R.x) then self:close() return true end
    if inRect(x, y, R.power) then self:toggle() return true end
    -- (a little above and below the track counts too)
    for _, id in ipairs({"temp", "time"}) do
        local r = R[id]
        if inRect(x, y, {r[1] - 6, r[2] - 6, r[3] + 12, r[4] + 12}) then
            self.sliding = id
            self:slide()
            return true
        end
    end
    KnoxWindowDrag.begin(self, x, y, R.headerH)
    return true
end

KnoxWindowDrag.install(W)

local dragMove, dragStop = W.onMouseMove, W.onMouseUp

local function moved(self)
    if self.sliding then
        if isMouseButtonDown(0) then self:slide() else self:release() end
        return true
    end
    return dragMove(self, 0, 0)
end

function W:release()
    if self.sliding then
        self.sliding = nil
        self:apply(nil, nil, true)
        self.character:playSound("ToggleTemp")
    end
end

function W:onMouseMove(dx, dy) return moved(self) end
function W:onMouseMoveOutside(dx, dy) return moved(self) end

function W:onMouseUp(x, y)
    self:release()
    return dragStop(self, x, y)
end

function W:onMouseUpOutside(x, y)
    self:release()
    return dragStop(self, x, y)
end

function W:onMouseWheel(del)
    local R = self.R
    local x, y = self:getMouseX(), self:getMouseY()
    local dir = del > 0 and -1 or 1
    local drag = isClient() and self.sliding
    if y >= R.timeLabelY and y < R.power[2] then
        if not drag or drag == "time" then
            self:apply(nil, math.max(1, math.min(#TIMES[self.kind], self:timeIndex() + dir)), not drag, not drag)
        end
    elseif y >= R.tempLabelY and y < R.timeLabelY then
        if not drag or drag == "temp" then
            self:apply(math.max(1, math.min(#TEMPS[self.kind], self:tempIndex() + dir)), nil, not drag, not drag)
        end
    end
    return true
end

function W:onRightMouseUp(x, y) return true end

function W:isKeyConsumed(key) return key == Keyboard.KEY_ESCAPE end

function W:onKeyRelease(key)
    if key == Keyboard.KEY_ESCAPE then self:close() end
end

function W:close()
    -- Esc or a second window can close the panel before the normal mouse
    -- release. Finish a pending adjustment once, while still in reach.
    if self.sliding or self.preview then
        self.sliding = nil
        self:apply(nil, nil, true)
    end
    W.lastX, W.lastY = self:getX(), self:getY()
    T.fold(self, function(w)
        w:setVisible(false)
        w:removeFromUIManager()
    end)
    if W.instance == self then W.instance = nil end
end

--- Open in place of the game's window.
function W.open(character, oven, microwave)
    if W.instance then
        if W.instance.oven == oven and W.instance.character == character then
            W.instance:bringToTop()
            return W.instance
        end
        W.instance:close()
    end
    T.ensure()
    local w = W:new(character, oven, microwave)
    w:initialise()
    w:instantiate()
    w:setWantKeyEvents(true)
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    local x = W.lastX or math.floor((sw - w:getWidth()) / 2)
    local y = W.lastY or math.floor((sh - w:getHeight()) / 2)
    w:setX(math.max(0, math.min(sw - w:getWidth(), x)))
    w:setY(math.max(0, math.min(sh - w:getHeight(), y)))
    w:addToUIManager()
    w:setAlwaysOnTop(true)   -- over the Knox screen, which comes to the top on a click
    W.instance = w
    return w
end

-- Author, 2026-12-26: vanilla walkAdj clears transfers even at arm's reach.
-- Keep the queue, and open immediately if walkAdj didn't need to add a walk.
local function settingsDuringTransfer(oven, playerNum, microwave)
    if not (Knox and Knox.forPlayer(playerNum, "stove") and oven and oven:getSquare()) then return false end
    local player = getSpecificPlayer(playerNum)
    local queue = ISTimedActionQueue.queues[player]
    if not queue then return false end
    local n = #queue.queue
    for i = 1, n do
        local kind = queue.queue[i].Type
        if kind == "ISInventoryTransferAction" or kind == "KnoxNestedTransfer" then
            if luautils.walkAdj(player, oven:getSquare(), true) then
                if #queue.queue == n then
                    W.open(player, oven, microwave)
                elseif microwave then
                    ISTimedActionQueue.add(ISOvenUITimedAction:new(player, nil, oven))
                else
                    ISTimedActionQueue.add(ISOvenUITimedAction:new(player, oven, nil))
                end
            end
            return true
        end
    end
    return false
end

local stoveSetting = ISWorldObjectContextMenu.onStoveSetting
function ISWorldObjectContextMenu.onStoveSetting(objects, oven, playerNum)
    if settingsDuringTransfer(oven, playerNum, false) then return end
    return stoveSetting(objects, oven, playerNum)
end

local microwaveSetting = ISWorldObjectContextMenu.onMicrowaveSetting
function ISWorldObjectContextMenu.onMicrowaveSetting(objects, oven, playerNum)
    if settingsDuringTransfer(oven, playerNum, true) then return end
    return microwaveSetting(objects, oven, playerNum)
end

-- The game's action opens its own window when the character has walked up:
-- ours instead, while the stove module is on (for the mouse player, as the
-- other Knox windows: Knox.forPlayer).
local function hook()
    if not ISOvenUITimedAction or W.hooked then return end
    W.hooked = true
    local perform = ISOvenUITimedAction.perform
    function ISOvenUITimedAction:perform()
        local p = self.character
        if not (Knox and Knox.forPlayer and p and Knox.forPlayer(p:getPlayerNum(), "stove")) then return perform(self) end
        ISBaseTimedAction.perform(self)
        W.open(self.character, self.mcwave or self.stove, self.mcwave ~= nil)
    end
end

Events.OnGameStart.Add(hook)

return KnoxStoveWindow
