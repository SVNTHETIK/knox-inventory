-- Isolated profiles. StorageTest.java checks the game's real lookup rules.
local function noop() end
function getText(key) return key end
function knoxJavaVersion() return "189" end
function instanceof() return false end
function knoxMeasureModel() return "-" end
Events.OnTick = {Add = function(fn) saveTick = fn end, Remove = noop}
KnoxModId = "KnoxInventoryBeta"
old, fresh = {}, {}
-- Kahlua loadstring truncates non-ASCII source literals to their low bytes.
-- Build the same Unicode file name as the game's reader returns.
testName = string.char(1058, 1077, 1089, 1090) .. ".txt"
key, index, preset = "knox_settings.txt", "knox_presets/index.txt", "knox_presets/" .. testName
if scenario ~= "clean" then
    old[key] = "firstrun=1\r\nextra.unknown=value\r\nmenu.mods=show\r\n"
    old[index] = "preset = " .. testName .. " on\r\nedit = " .. testName .. "\r\n"
    old[preset] = "# Knox Inventory preset\r\nBase.Pen = 2x3\r\n"
    old["knox_overrides.txt"] = "Base.Coin = 1x2\r\n"
    old["knox_sizes.txt"] = "Old.Model=-\r\n"
    old["knox_server.txt"] = "grid.scale = 170\r\n"
    old["knox_menu_place.txt"] = "KP1\ncamp\twinter\n"
    if scenario == "both" then
        fresh[key] = "firstrun=1\r\nextra.unknown=value\r\nmenu.mods=hide\r\n"
        fresh[preset] = "# Knox Inventory preset\r\nBase.Pen = 4x5\r\n"
    elseif scenario == "blocked" then
        badRead = key
        old[preset] = nil
    elseif scenario == "interrupt" then
        old[index] = nil
        failSave = index
        old["knox_presets/My preset.txt"] = "retain"
    end
end
orig = {}
for k,v in pairs(old) do orig[k] = v end
local api = {}
function api:reader(name)
    local data = fresh[name] or old[name]
    if name == badRead or not data then return nil end
    local pos = 1
    return {readLine = function()
        if name == throwRead and pos > 1 then error("read interrupted") end
        if pos > #data then return nil end
        local stop = string.find(data, "\n", pos, true) or (#data + 1)
        local line = string.sub(data, pos, stop - 1)
        pos = stop + 1
        return (string.gsub(line, "\r$", ""))
    end, close = function() lastClosed = name return name ~= badClose end}
end
function api:exists(name) return fresh[name] ~= nil or old[name] ~= nil end
function api:delete(name) fresh[name] = nil return true end
function api:writer(name)
    writeCount = (writeCount or 0) + 1
    fresh[name] = ""
    if name == shortWrite then
        shortWrite = nil
        local wrote = false
        return {write = function(_, s)
            if not wrote then fresh[name] = s wrote = true end
            if throwWrite then error("write interrupted") end
        end, close = function() failedClosed = true end}
    end
    return self:appender(name)
end
function api:appender(name)
    return {write = function(_, s) fresh[name] = (fresh[name] or "") .. s end, close = noop}
end
function getModStorage() return api end
function knoxCommitProfile(id, name, text)
    local tmp = name .. ".pending"
    if id ~= "KnoxInventoryBeta" or name == failSave or fresh[tmp] ~= text then return false end
    fresh[name], fresh[tmp] = text, nil
    return true
end
legacyCalls = 0
function getFileReader() legacyCalls = legacyCalls + 1 end
function getFileWriter() legacyCalls = legacyCalls + 1 end
function knoxPresetDelete() legacyCalls = legacyCalls + 1 end
function verifyOld()
    for k,v in pairs(orig) do assert(old[k] == v, k) end
    assert(legacyCalls == 0)
end
