local T, S, P = KnoxTheme, KnoxStorage, KnoxPresets
assert(S.folder() == "Zomboid/mod_storage/knoxinventorybeta")
assert(P.store)
if scenario == "clean" then
    assert(#P.store.list == 1 and fresh[index])
    assert(T.settings.firstrun == nil)
    T.settings.firstrun = "1"
    T.saveSettings()
    assert(fresh[key])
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
    assert(P.store.edit == "Тест.txt" and P.store.list[1].on)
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
    assert(#P.store.list == 1 and P.store.edit == "Тест.txt")
    assert(P.saveLocal({list = {}}, nil, {["Тест.txt"] = true}))
    assert(fresh[preset] == "" and #P.loadLocal().list == 0)
    isServer = function() return true end
    knoxCommitProfile = nil
    assert(KnoxNet.serverConfig().scale == 170)
    assert(not fresh["knox_server.txt"])
    assert(P.writeLines("knox_presets/server.txt", {"one", "two"}))
    assert(P.readLines("knox_presets/server.txt")[2] == "two")
end
verifyOld()
