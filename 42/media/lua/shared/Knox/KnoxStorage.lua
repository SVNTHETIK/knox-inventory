-- Profile files only (author, 2026-12-14). B42.23 reader() already checks
-- this mod, its former IDs, then Zomboid/Lua. Never copy a whole directory
-- or fall back to writing the old folder when a modern operation fails.
if not KnoxModId and require then require "Knox/KnoxModId" end
KnoxStorage = KnoxStorage or {}
local S = KnoxStorage
S.blocked = S.blocked or {}

function S.available() return getModStorage ~= nil or getFileReader ~= nil end
function S.writable() return getModStorage ~= nil or getFileWriter ~= nil end
function S.folder()
    return getModStorage and ("Zomboid/mod_storage/" .. string.lower(KnoxModId or "KnoxInventory")) or "Zomboid/Lua"
end

local function failed(name, op)
    print("[Knox] storage: " .. op .. " failed for " .. name)
    return nil
end

local function read(name)
    if not getModStorage then
        if getFileReader then return getFileReader(name, false) end
        return nil
    end
    local store = getModStorage()
    local r = store:reader(name)
    -- An unreadable profile is not a new profile. Don't let a later automatic
    -- save replace the player's settings with the defaults of this session.
    if not r and store:exists(name) then S.blocked[name] = true end
    return r
end

function S.reader(name)
    local ok, r = pcall(read, name)
    if not ok then S.blocked[name] = true end
    if S.blocked[name] then
        if ok and r then r:close() end
        return failed(name, "read")
    end
    return r
end

-- ModStorage opens writers in truncate mode. For player data on the client
-- finish a temporary file first. Java checks its exact contents and replaces
-- the destination in one operation. Logs and append-only files stream normally.
local buffered = {}
buffered.__index = buffered
function buffered:write(text) self.parts[#self.parts + 1] = text end
function buffered:writeln(text) self:write(text .. "\r\n") end

local function commit(name, text)
    local store = getModStorage()
    local tmp = name .. ".pending"
    local w = store:writer(tmp)
    if not w then return false end
    w:write(text)
    w:close()
    local saved = knoxCommitProfile(KnoxModId or "KnoxInventory", name, text)
    if not saved then store:delete(tmp) end
    return saved
end

function buffered:close()
    local ok, saved = pcall(commit, self.name, table.concat(self.parts))
    if ok and saved then return true end
    failed(self.name, "save")
    return false
end

local function open(name, append)
    if not getModStorage then
        if getFileWriter then return getFileWriter(name, true, append == true) end
        return nil
    end
    if append then return getModStorage():appender(name) end
    if knoxCommitProfile and not (isServer and isServer()) and name ~= "knox_measure.txt" then
        return setmetatable({name = name, parts = {}}, buffered)
    end
    return getModStorage():writer(name)
end

function S.writer(name, append)
    if S.blocked[name] then return nil end
    local ok, w = pcall(open, name, append)
    if ok and w then return w end
    return failed(name, "write")
end

return S
