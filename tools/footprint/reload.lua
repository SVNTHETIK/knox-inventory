-- Load KnoxReloadFix twice: first like the installed game, then like B42.22.
if not ISReloadWeaponAction then
    function reloadSpeedStub() return "native" end
    ISReloadWeaponAction = {setReloadSpeed = reloadSpeedStub}
    function getCore() return {getVersionNumber = function() return "42.23.0" end} end
else
    currentReloadUnwrapped = ISReloadWeaponAction.setReloadSpeed == reloadSpeedStub
    function getCore() return {getVersionNumber = function() return "42.22.2" end} end
end
