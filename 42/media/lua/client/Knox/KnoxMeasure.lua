-- Developer tool (DEV panel > "Measure", or KnoxMeasure.run() in the Lua
-- console): writes down every item of the game with what its footprint in the
-- grid is to be worked out from - its kind, weight, how it is worn, and the real
-- size of its 3D models (the Java part's knoxMeasureModel: the mesh's box, no
-- texture loaded).
--
-- The result is knox_measure.txt, one item per line, fields split
-- by "|" (the first line names them). It is read outside the game to build the
-- mod's table of footprints; the mod itself never reads it.
--
-- A few steps per tick, so the game stays responsive (do not pause it: ticks
-- stop). Items are made with instanceItem and never put in the world.
-- No pcall probing: the game's debugger stops even on caught errors.

if not KnoxStorage then require "Knox/KnoxStorage" end
require "Knox/KnoxTheme"

KnoxMeasure = KnoxMeasure or {}
local M = KnoxMeasure
if M.cancel then M.cancel() end  -- a DEV reload during a measurement

local FILE = "knox_measure.txt"
local ITEMS_PER_TICK = 60
local MODELS_PER_TICK = 25      -- new meshes asked for per tick
local MODEL_TIMEOUT_MS = 20000
local EXPORT_PER_TICK = 120

local run = nil

function M.isRunning()
    return run ~= nil
end

--- 0..100 while it runs, nil otherwise.
function M.progress()
    if not run then return nil end
    if run.phase == "items" then
        return math.floor(40 * (run.index - 1) / math.max(1, run.itemCount))
    end
    if run.phase == "models" then return 40 + math.floor(50 * run.modelsDone / math.max(1, #run.modelList)) end
    return 90 + math.floor(10 * (run.index - 1) / math.max(1, #run.records))
end

local function kind(item)
    if instanceof(item, "HandWeapon") then return "weapon" end
    if instanceof(item, "InventoryContainer") then return "container" end
    if instanceof(item, "Clothing") then return "clothing" end
    if instanceof(item, "Food") then return "food" end
    if instanceof(item, "Literature") then return "literature" end
    if instanceof(item, "Radio") then return "radio" end          -- (a Radio is a Moveable too)
    if instanceof(item, "Moveable") then return "moveable" end
    if item:IsDrainable() then return "drainable" end
    return "normal"
end

local function text(v)
    if v == nil then return "" end
    local s = tostring(v)
    s = string.gsub(s, "[|\r\n]", " ")
    return s
end

local function num(v)
    if type(v) ~= "number" then return "" end
    return string.format("%.3f", v)
end

--- The model script behind a model's name as items give it (with or without the module).
local function scriptName(name)
    if not name or name == "" then return nil end
    local sm = getScriptManager()
    local ms = sm:getModelScript(name)
    if not ms and not string.find(name, "%.") then ms = sm:getModelScript("Base." .. name) end
    return ms and ms:getFullType() or nil
end

local function wantModel(name)
    local full = scriptName(name)
    if not full then return "" end
    if run.models[full] == nil then
        run.models[full] = false          -- false: not asked for yet
        table.insert(run.modelList, full)
    end
    return full
end

local function readItem(script)
    local fullType = script:getFullName()
    local item = instanceItem(fullType)
    if not item then
        run.failed = run.failed + 1
        return
    end
    local k = kind(item)
    local rec = {
        fullType = fullType,
        kind = k,
        category = text(item:getDisplayCategory()),
        weight = num(item:getWeight()),
        actual = num(item:getActualWeight()),
        hidden = script:isHidden() and "1" or "",
        drain = item:IsDrainable() and "1" or "",
        fluid = "",
        capacity = "", reduction = "", worn = "",
        twoHand = "", ranged = "", attach = text(item:getAttachmentType()),
        world = wantModel(item:getWorldStaticModel()),
        static = wantModel(item:getStaticModel()),
        sprite = "",
    }
    local fc = item:getFluidContainer()
    if fc then rec.fluid = num(fc:getCapacity()) end
    if k == "weapon" then
        rec.twoHand = item:isTwoHandWeapon() and "1" or ""
        rec.ranged = item:isRanged() and "1" or ""
        rec.sprite = wantModel(item:getWeaponSprite())
    elseif k == "container" then
        local inv = item:getInventory()
        if inv then rec.capacity = num(inv:getCapacity()) end
        rec.reduction = num(item:getWeightReduction())
        rec.worn = text(item:canBeEquipped())
    elseif k == "clothing" then
        rec.worn = text(item:getBodyLocation())
    end
    if rec.worn == "" and item.canBeEquipped then rec.worn = text(item:canBeEquipped()) end
    table.insert(run.records, rec)
end

local FIELDS = {"fullType", "kind", "category", "weight", "actual", "hidden", "drain", "fluid", "capacity",
                "reduction", "worn", "twoHand", "ranged", "attach", "world", "worldSize", "static", "staticSize",
                "sprite", "spriteSize"}

local function sizeOf(name)
    if name == "" then return "" end
    local v = run.models[name]
    if type(v) == "string" then return v end
    return ""
end

local function writeReport(w)
    w:write("# Knox Inventory item measure, game " .. tostring(getCore():getVersion()) .. "\r\n")
    w:write(table.concat(FIELDS, "|") .. "\r\n")
    for _, chunk in ipairs(run.chunks) do w:write(chunk) end
    w:write("# DONE items=" .. #run.records .. " measured=" .. run.measured .. " models=" .. #run.modelList
        .. " modelsFailed=" .. run.modelsFailed .. " itemsFailed=" .. run.failed .. "\r\n")
end

local function finish()
    -- Open only once all rows are ready. Never keep a writer over a tick.
    local w = KnoxStorage.writer(FILE)
    if not w then error("cannot write " .. FILE, 0) end
    local ok, err = pcall(writeReport, w)
    local closed = w:close()
    if not ok then error(err, 0) end
    if closed == false then error("cannot save " .. FILE, 0) end
    local msg = "items " .. #run.records .. ", with a measured model " .. run.measured .. ", models " .. #run.modelList
        .. " (failed " .. run.modelsFailed .. ")"
    print("[Knox] MEASURE done: " .. msg .. " -> " .. KnoxStorage.folder() .. "/" .. FILE)
    M.last = msg
    run = nil
end

-- 30 Dec, author's audit. Formatting 5,092 records in the final tick
-- cost 26 ms on Kahlua even without disk I/O. Bound that work as well.
local function stepExport()
    local last = math.min(#run.records, run.index + EXPORT_PER_TICK - 1)
    local lines, parts = {}, run.parts
    for index = run.index, last do
        local r = run.records[index]
        r.worldSize, r.staticSize, r.spriteSize = sizeOf(r.world), sizeOf(r.static), sizeOf(r.sprite)
        if r.worldSize ~= "" or r.staticSize ~= "" or r.spriteSize ~= "" then run.measured = run.measured + 1 end
        for i, f in ipairs(FIELDS) do parts[i] = r[f] or "" end
        lines[#lines + 1] = table.concat(parts, "|")
        run.records[index] = false  -- release the record without changing the count
    end
    if #lines > 0 then run.chunks[#run.chunks + 1] = table.concat(lines, "\r\n") .. "\r\n" end
    run.index = last + 1
    if run.index > #run.records then finish() end
end

local function stepModels()
    local now = getTimestampMs()
    -- ask for more meshes
    local started = 0
    while run.nextModel <= #run.modelList and started < MODELS_PER_TICK and #run.pending < MODELS_PER_TICK * 4 do
        local name = run.modelList[run.nextModel]
        run.nextModel = run.nextModel + 1
        table.insert(run.pending, {name = name, since = now})
        started = started + 1
    end
    -- look at the ones asked for
    local still = 0
    for _, p in ipairs(run.pending) do
        local s = knoxMeasureModel(p.name)
        if s == "loading" and now >= p.since and now - p.since < MODEL_TIMEOUT_MS then
            still = still + 1
            run.pending[still] = p
        else
            if s == nil or s == "loading" then
                run.models[p.name] = true     -- true: no size (not static, failed, or too slow)
                run.modelsFailed = run.modelsFailed + 1
            else
                run.models[p.name] = s
            end
            run.modelsDone = run.modelsDone + 1
        end
    end
    for i = #run.pending, still + 1, -1 do run.pending[i] = nil end
    if run.nextModel > #run.modelList and still == 0 then
        run.phase, run.index, run.measured = "export", 1, 0
        run.chunks, run.parts = {}, {}
    end
end

local function step()
    if run.phase == "items" then
        if run.scripts:size() ~= run.itemCount then error("item scripts changed, restart the measurement", 0) end
        local last = math.min(run.itemCount, run.index + ITEMS_PER_TICK - 1)
        for i = run.index, last do
            local s = run.scripts:get(i - 1)
            if not s:getObsolete() then readItem(s) end
        end
        run.index = last + 1
        if run.index > run.itemCount then
            run.phase, run.scripts = "models", nil
            print("[Knox] MEASURE items read: " .. #run.records .. ", models to measure: " .. #run.modelList)
        end
    elseif run.phase == "models" then
        stepModels()
    else
        stepExport()
    end
end

local function failed(reason)
    run, M.last, M.failed = nil, nil, true
    print("[Knox] MEASURE failed: " .. tostring(reason))
end

local function onTick()
    if run then
        local ok, err = pcall(step)
        if not ok then failed(err) end
    end
    if not run then Events.OnTick.Remove(onTick) end
end

function M.cancel()
    if run then
        Events.OnTick.Remove(onTick)
        run = nil
    end
end

local function prepare()
    -- Skip obsolete entries in the bounded item pass, not in a second
    -- synchronous scan over all scripts while the button is pressed.
    local scripts = getScriptManager():getAllItems()
    run = {phase = "items", scripts = scripts, itemCount = scripts:size(), index = 1, records = {}, failed = 0,
           models = {}, modelList = {}, nextModel = 1, pending = {}, modelsDone = 0, modelsFailed = 0}
    print("[Knox] MEASURE started: " .. run.itemCount .. " item scripts")
end

function M.run()
    if run then return end
    M.last, M.failed = nil, nil
    if not knoxMeasureModel then return failed("needs the Java part's knoxMeasureModel (restart the game after updating)") end
    local ok, err = pcall(prepare)
    if not ok then return failed(err) end
    -- (on the event only while it runs: 2026-11-06)
    Events.OnTick.Remove(onTick)
    Events.OnTick.Add(onTick)
end

return KnoxMeasure
