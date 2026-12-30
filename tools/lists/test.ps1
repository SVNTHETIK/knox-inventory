# Runs tools\lists\test.lua: the ready lists' Lua side (KnoxTheme T.listDraw) on the game's Lua, outside the game.
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$mod = Split-Path -Parent (Split-Path -Parent $here)
$game = 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid'
$java = 'C:\Users\pielo\Zomboid\tools\jdk-25\bin\java.exe'
$run = (Join-Path $PSScriptRoot '..\..\java\tools\luacheck\LuaRun.java')
$knox = Join-Path $mod '42\media\lua\client\Knox'
Push-Location $game
try {
    & $java -cp "$game\projectzomboid.jar" $run (Join-Path $mod 'tools\settings\stubs.lua') (Join-Path $knox 'KnoxTheme.lua') (Join-Path $here 'test.lua')
    if ($LASTEXITCODE -ne 0) { throw 'lists test failed' }
    # an equipment slot with its list (stage 2, 2026-10-29)
    & $java -cp "$game\projectzomboid.jar" $run (Join-Path $mod 'tools\settings\stubs.lua') (Join-Path $knox 'KnoxTheme.lua') `
        (Join-Path $here 'slot_pre.lua') (Join-Path $knox 'KnoxThread.lua') (Join-Path $knox 'KnoxEquipment.lua') (Join-Path $here 'slot.lua')
    if ($LASTEXITCODE -ne 0) { throw 'lists slot failed' }
    # the game's hotbar with its list (the overhaul's stage 3, 2026-11-04)
    & $java -cp "$game\projectzomboid.jar" $run (Join-Path $mod 'tools\settings\stubs.lua') (Join-Path $knox 'KnoxTheme.lua') `
        (Join-Path $here 'hotbar_pre.lua') (Join-Path $knox 'KnoxHotbarOrder.lua') (Join-Path $knox 'KnoxHotbar.lua') `
        (Join-Path $knox 'KnoxHotbarSwap.lua') (Join-Path $here 'hotbar.lua')
    if ($LASTEXITCODE -ne 0) { throw 'lists hotbar failed' }
    # a grid with its lists: the cells, the quiet tiles (stage 3, 2026-10-29)
    & $java -cp "$game\projectzomboid.jar" $run (Join-Path $mod 'tools\settings\stubs.lua') (Join-Path $knox 'KnoxTheme.lua') `
        (Join-Path $here 'grid_pre.lua') (Join-Path $knox 'KnoxThread.lua') (Join-Path $knox 'KnoxSelect.lua') (Join-Path $knox 'KnoxGridView.lua') (Join-Path $here 'grid.lua')
    if ($LASTEXITCODE -ne 0) { throw 'lists grid failed' }
    # rounds dropped onto a magazine (2026-11-05)
    & $java -cp "$game\projectzomboid.jar" $run (Join-Path $mod 'tools\settings\stubs.lua') (Join-Path $knox 'KnoxTheme.lua') `
        (Join-Path $here 'slot_pre.lua') (Join-Path $here 'dragmag_pre.lua') (Join-Path $knox 'KnoxThread.lua') `
        (Join-Path $knox 'KnoxDrag.lua') (Join-Path $knox 'KnoxEquipment.lua') (Join-Path $knox 'KnoxInventoryPanel.lua') `
        (Join-Path $knox 'KnoxScreen.lua') (Join-Path $here 'dragmag_battery_pre.lua') `
        "$game\media\lua\shared\ISBaseObject.lua" "$game\media\lua\shared\TimedActions\ISBaseTimedAction.lua" `
        "$game\media\lua\client\TimedActions\ISTimedActionQueue.lua" "$game\media\lua\client\TimedActions\ISQueueActionsAction.lua" `
        "$game\media\lua\shared\TimedActions\ISDeviceBatteryAction.lua" "$game\media\lua\shared\Entity\TimedActions\ISHandcraftAction.lua" `
        "$game\media\lua\client\Entity\ISEntityUI.lua" (Join-Path $knox 'KnoxBattery.lua') (Join-Path $knox 'KnoxGridView.lua') `
        (Join-Path $knox 'KnoxWindowDrag.lua') (Join-Path $knox 'KnoxTVWindow.lua') (Join-Path $knox 'KnoxRadioWindow.lua') `
        (Join-Path $here 'dragmag.lua') (Join-Path $here 'dragmag_battery.lua')
    if ($LASTEXITCODE -ne 0) { throw 'lists dragmag failed' }
    # Gunworks' families of rounds: Escape From Zomboid Firearms (2026-11-06)
    & $java -cp "$game\projectzomboid.jar" $run (Join-Path $mod 'tools\settings\stubs.lua') (Join-Path $knox 'KnoxTheme.lua') (Join-Path $here 'load_pre.lua') (Join-Path $here 'dragmag_pre.lua') (Join-Path $here 'gunworks_pre.lua') `
        (Join-Path $knox 'KnoxSlotPicker.lua') (Join-Path $knox 'KnoxLoad.lua') (Join-Path $knox 'KnoxCompat.lua') (Join-Path $knox 'KnoxDrag.lua') (Join-Path $here 'gunworks.lua')
    if ($LASTEXITCODE -ne 0) { throw 'lists gunworks failed' }
    # the battery panel: the one in it and the character's to choose from (2026-10-29)
    & $java -cp "$game\projectzomboid.jar" $run (Join-Path $mod 'tools\settings\stubs.lua') (Join-Path $knox 'KnoxTheme.lua') `
        (Join-Path $here 'picker_pre.lua') (Join-Path $knox 'KnoxSlotPicker.lua') (Join-Path $here 'picker.lua')
    if ($LASTEXITCODE -ne 0) { throw 'lists picker failed' }
    # a thing's state as its category's colour (condition_v3, 2026-10-31)
    & $java -cp "$game\projectzomboid.jar" $run (Join-Path $mod 'tools\settings\stubs.lua') (Join-Path $knox 'KnoxTheme.lua') (Join-Path $here 'condition.lua')
    if ($LASTEXITCODE -ne 0) { throw 'lists condition failed' }
    # magazines, rounds and guns: what fits, what is lit up, the panel and its actions (2026-10-30)
    & $java -cp "$game\projectzomboid.jar" $run (Join-Path $mod 'tools\settings\stubs.lua') (Join-Path $knox 'KnoxTheme.lua') `
        (Join-Path $here 'load_pre.lua') (Join-Path $knox 'KnoxSlotPicker.lua') (Join-Path $knox 'KnoxLoad.lua') (Join-Path $here 'load.lua')
    if ($LASTEXITCODE -ne 0) { throw 'lists load failed' }
    # the menu on R (ammo_live, 2026-10-31)
    & $java -cp "$game\projectzomboid.jar" $run (Join-Path $mod 'tools\settings\stubs.lua') (Join-Path $knox 'KnoxTheme.lua') `
        (Join-Path $here 'load_pre.lua') (Join-Path $here 'rmenu_pre.lua') (Join-Path $knox 'KnoxSlotPicker.lua') (Join-Path $knox 'KnoxLoad.lua') `
        (Join-Path $mod '42\media\lua\shared\Knox\KnoxMagKnown.lua') (Join-Path $knox 'KnoxRMenu.lua') (Join-Path $here 'rmenu.lua')
    if ($LASTEXITCODE -ne 0) { throw 'lists rmenu failed' }
} finally { Pop-Location }
