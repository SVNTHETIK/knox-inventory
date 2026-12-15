verifyOld()
if scenario == "upgrade" or scenario == "both" then
    assert(KnoxTheme.settings["menu.mods"] == "changed" and KnoxTheme.settings.firstrun == "1")
    assert(KnoxTheme.settings["extra.unknown"] == "value")
elseif scenario == "clean" then
    assert(KnoxTheme.settings.firstrun == "1")
    KnoxPresets.init()
    assert(#KnoxPresets.store.list == 1)
end
print("storage " .. scenario .. ": all passed")
