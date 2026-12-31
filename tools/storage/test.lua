local T, S, P = KnoxTheme, KnoxStorage, KnoxPresets
assert(S.folder() == "Zomboid/mod_storage/knoxinventorybeta")
assert(P.store)
if scenario == "clean" then
    assert(#P.store.list == 1 and fresh[index])
    assert(T.settings.firstrun == nil)
    T.settings.firstrun = "1"
    -- Author, 2026-12-31. Start in 3D and keep a player's screen placement across worlds.
    assert(T.switch("vp.world") and not T.switch("vp.classic"))
    T.settings["vp.world"] = "0"
    T.saveSettings()
    assert(fresh[key])
    local original = fresh[index]
    for _, file in ipairs({"index.txt", "INDEX.TXT", "../file.txt", "a\\b.txt", "a:b.txt", "file\n.txt",
             "bad*.txt", "foo..txt", "CON.txt", "lpt1.txt", ".txt"}) do
        assert(not P.validFile(file), file)
        assert(not P.saveLocal({list = {{file = file, items = {}}}}))
        assert(not P.saveLocal({list = {}}, nil, {[file] = true}))
        assert(fresh[index] == original)
    end
    for _, name in ipairs({string.sub(testName, 1, -5), "index", "aux", "Con", "LPT5", "aux ", "1.2", "A:B"}) do
        assert(P.validFile(P.fileFor(name)), name)
    end
    local p = {file = "New.txt copy.TXT", name = "New", scope = "all", items = {}, on = true}
    assert(P.saveLocal({list = {p}, edit = p.file}, nil, {["new.txt copy.txt"] = true}))
    local read = P.loadLocal()
    assert(not read.blocked and read.edit == p.file and read.list[1].on and read.list[1].name == "New")
    -- One profile, more than one file. A rejected final write cannot
    -- change the existing item's dimensions after a reload.
    local prior, priorIndex = fresh[P.DIR .. p.file], fresh[index]
    local second = {file = "Second.txt", name = "Second", scope = "all", items = {}}
    p.items["Base.Pen"] = {w = 2, h = 3}
    failSave = index
    assert(not P.saveLocal({list = {p, second}, edit = second.file}))
    assert(fresh[P.DIR .. p.file] == prior and fresh[index] == priorIndex)
    assert(not fresh[P.DIR .. second.file] and not P.loadLocal().list[1].items["Base.Pen"])
    failSave = P.DIR .. second.file
    assert(not P.saveLocal({list = {p, second}}) and fresh[P.DIR .. p.file] == prior)
    failSave = nil
    assert(P.saveLocal({list = {p, second}, edit = second.file}))
    prior, priorIndex = fresh[P.DIR .. p.file], fresh[index]
    p.items["Base.Pen"].w = 3
    failSave = P.DIR .. second.file
    assert(not P.saveLocal({list = {p}, edit = p.file}, nil, {[second.file] = true}))
    assert(fresh[P.DIR .. p.file] == prior and fresh[index] == priorIndex and #P.loadLocal().list == 2)
    failSave = nil
    p.name = "Server copy"
    local external = P.DIR .. p.name .. ".txt"
    fresh[external] = "unrelated export"
    local file = P.export(p, P.loadLocal())
    assert(file == "Server copy 2.txt" and P.export(p, P.loadLocal()) == file)
    assert(fresh[external] == "unrelated export" and fresh[P.DIR .. p.file] == prior)
    assert(P.fileFor(p.name, P.loadLocal(), true) == "Server copy 3.txt")
    assert(P.parse(P.readLines(P.DIR .. file)).items["Base.Pen"].w == 3)
    fresh[P.DIR .. p.file] = prior .. "Base.Eraser = unknown\r\n"
    local damaged = P.loadLocal()
    assert(damaged.blocked and not P.saveLocal(damaged))
    fresh[P.DIR .. p.file] = prior
    for _, bad in ipairs({"preset = index.txt on", "preset = invalid", "preset = Missing.txt on",
            "preset = New.txt copy.TXT on\r\nedit = Missing.txt",
            "preset = New.txt copy.TXT on\r\nedit = New.txt copy.TXT\r\nedit = New.txt copy.TXT",
            "preset = New.txt copy.TXT on\r\npreset = New.txt copy.TXT", "preset = New.txt copy.TXT garbage"}) do
        fresh[index] = bad
        local invalid = P.loadLocal()
        assert(invalid.blocked and not P.saveLocal(invalid) and fresh[index] == bad)
    end
    fresh[index] = original
elseif scenario == "blocked" then
    T.saveSettings()
    assert(not fresh[key] and S.blocked[key])
    assert(P.store.blocked and not P.saveLocal(P.store) and not fresh[index])
elseif scenario == "interrupt" then
    assert(P.store.blocked and not fresh[index] and not fresh["knox_overrides.txt"])
    assert(fresh["knox_overrides_backup.txt"] == old["knox_overrides.txt"])
    assert(not fresh["knox_presets/My preset.txt"])
    failSave = nil
    P.init()
    assert(P.store.edit == "My preset 2.txt" and not fresh["knox_presets/My preset 3.txt"])
    assert(not P.store.blocked and fresh[index] and P.store.list[1].items["Base.Coin"].h == 2)
    assert(not fresh["knox_presets/My preset.txt"])
else
    assert(T.settings.firstrun == "1" and T.settings["extra.unknown"] == "value")
    assert(T.settings["menu.mods"] == (scenario == "both" and "hide" or "show"))
    assert(P.store.edit == testName and P.store.list[1].on)
    assert(P.store.list[1].items["Base.Pen"].h == (scenario == "both" and 5 or 3))
    T.settings["menu.mods"] = "changed"
    T.saveSettings()
    local before = fresh[key]
    assert(before and string.find(before, "extra.unknown=value", 1, true))
    failSave = key
    T.settings.firstrun = "0"
    T.saveSettings()
    assert(fresh[key] == before and not fresh[key .. ".pending"])
    failSave = nil
    KnoxMenuPlace.month = function() return 12 end
    assert(KnoxMenuPlace.current() == "camp")
    assert(KnoxMenuPlace.toggle() == "bar" and KnoxMenuPlace.current() == "bar")
    local item = {IsDrainable = function() return false end, getWeight = function() return 1 end,
        getFluidContainer = function() end, getWorldStaticModel = function() end, getStaticModel = function() end}
    for _, name in ipairs({"New.Model", "Next.Model"}) do
        KnoxFootprint.resolveRaw(item, name)
        clock = clock + 2500
        saveTick()
    end
    for _, name in ipairs({"Old.Model", "New.Model", "Next.Model"}) do
        assert(string.find(fresh["knox_sizes.txt"], name .. "=-", 1, true))
    end
    assert(P.saveLocal(P.store) and fresh[index] and fresh[preset])
    P.init()
    assert(#P.store.list == 1 and P.store.edit == testName)
    -- On a dedicated server an interrupted writer can leave one valid
    -- line on disk. Neither that line nor earlier files can go live.
    isServer = function() return true end
    knoxCommitProfile = nil
    local prior, priorIndex = fresh[preset], fresh[index]
    local newFile = P.DIR .. "Additional.txt"
    local p = P.store.list[1]
    local added = {file = "Additional.txt", name = "Additional", scope = "all", items = {}}
    local store = {list = {p, added}, edit = added.file}
    p.items["Base.Pen"].w = 8
    for _, name in ipairs({preset, newFile, index}) do
        for _, interrupt in ipairs({false, true}) do
            shortWrite, throwWrite, failedClosed = name, interrupt, nil
            assert(not P.saveLocal(store) and failedClosed)
            assert(fresh[preset] == prior and fresh[index] == priorIndex and not fresh[newFile])
            assert(#P.loadLocal().list == 1 and P.loadLocal().list[1].items["Base.Pen"].w ~= 8)
        end
    end
    local start = writeCount
    throwRead, lastClosed = index, nil
    assert(not P.saveLocal(store) and writeCount == start and lastClosed == index and S.blocked[index])
    S.blocked[index], throwRead, badClose = nil, nil, preset
    assert(not P.saveLocal(store) and writeCount == start and S.blocked[preset])
    S.blocked[preset], badClose = nil, nil
    assert(P.saveLocal(store) and writeCount == start + 3 and #P.loadLocal().list == 2)
    assert(P.saveLocal(store) and writeCount == start + 3)
    assert(P.saveLocal({list = {}}, nil, {[testName] = true}))
    assert(fresh[preset] == "" and #P.loadLocal().list == 0)
    assert(KnoxNet.serverConfig().scale == 170)
    assert(not fresh["knox_server.txt"])
    assert(P.writeLines("knox_presets/server.txt", {"one", "two"}))
    assert(P.readLines("knox_presets/server.txt")[2] == "two")
end
verifyOld()
