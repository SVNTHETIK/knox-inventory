verifyOld()
if scenario == "upgrade" or scenario == "both" then
    assert(KnoxTheme.settings["menu.mods"] == "changed" and KnoxTheme.settings.firstrun == "1")
    assert(KnoxTheme.settings["extra.unknown"] == "value")
elseif scenario == "clean" then
    assert(KnoxTheme.settings.firstrun == "1")
    assert(KnoxTheme.settings["vp.world"] == "0" and not KnoxTheme.switch("vp.world"))
    assert(KnoxTheme.switch("vp.panel") and not KnoxTheme.switch("vp.classic"))
    KnoxPresets.init()
    assert(#KnoxPresets.store.list == 1)
end
print("storage " .. scenario .. ": all passed")
