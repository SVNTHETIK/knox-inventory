# JDK 25 class-file API, no game launch. Test the actual locally built jar.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$game = 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid'
$jdk = 'C:\Users\pielo\Zomboid\tools\jdk-25\bin'
$jar = Join-Path $root '42\media\java\client\KnoxInventoryJava.jar'
$models = [IO.File]::ReadAllText((Join-Path $root 'java\src\knox\java\KnoxModels.java'))
$theme = [IO.File]::ReadAllText((Join-Path $root '42\media\lua\client\Knox\KnoxTheme.lua'))
$version = [regex]::Match($models, 'String\s+knoxJavaVersion\(\)\s*\{\s*return\s+"(\d+)"').Groups[1].Value
$required = [regex]::Match($theme, '(?m)^T\.JAVA_NEEDED\s*=\s*(\d+)').Groups[1].Value
if (-not $version -or -not $required -or [int]$required -gt [int]$version) { throw "Knox Java v$version, Lua requires v$required" }
$cp = "$jar;$game\projectzomboid.jar;$game\ZombieBuddy.jar"
$out = Join-Path $root 'java\build\audit'
New-Item -ItemType Directory -Force $out | Out-Null
$run = Join-Path $root 'java\tools\luacheck\LuaRun.java'
$tv = Join-Path $root 'java\tools\tvsnow\TVSnowTest.java'
$trees = Join-Path $root 'java\tools\trees\TreesTest.java'
$road = Join-Path $root 'java\tools\newsroad\NewsRoadTest.java'
& "$jdk\javac.exe" -encoding UTF-8 -cp $cp -d $out (Join-Path $PSScriptRoot 'CheckJar.java') $run $tv $trees $road
if ($LASTEXITCODE -ne 0) { throw 'Audit compilation failed' }
$extra = @()
foreach ($mod in '3809306528\mods\Viewpoint\42\media\java\client\Viewpoint.jar', '3815999052\mods\OldPoint\42\media\java\client\OldPoint.jar') {
    $file = Join-Path $game "..\..\workshop\content\108600\$mod"
    if (Test-Path -LiteralPath $file) { $extra += $file }
}
& "$jdk\java.exe" "-Dknox.audit.version=$version" -cp "$out;$cp" knox.java.CheckJar $jar "$game\projectzomboid.jar" @extra
if ($LASTEXITCODE -ne 0) { throw 'Jar check failed' }

$shared = Join-Path $root '42\media\lua\shared\Knox'
$client = Join-Path $root '42\media\lua\client\Knox'
# NetTimedAction sends action fields by the named parameters of :new, in order.
# A renamed parameter or one hidden in ... works in solo but breaks MP.
function Get-ActionParameters($path, $action) {
    $pattern = "(?m)^\s*function\s+$([regex]::Escape($action)):new\s*\(([^)]*)\)"
    $signature = [regex]::Match([IO.File]::ReadAllText($path), $pattern)
    if (-not $signature.Success) { throw "Missing $action constructor in $path" }
    return ($signature.Groups[1].Value -replace '\s', '' -replace ',\.\.\.$', '')
}
$wrappers = @{
    ISWearClothing = 'KnoxActions'
    ISClothingExtraAction = 'KnoxActions'
    ISGrabCorpseAction = 'KnoxHotbarSwap'
    ISGrabCorpseItem = 'KnoxHotbarSwap'
    ISInsertMagazine = 'KnoxLoad'
    ISLoadBulletsInMagazine = 'KnoxLoad'
}
foreach ($action in $wrappers.Keys) {
    $expected = Get-ActionParameters "$game\media\lua\shared\TimedActions\$action.lua" $action
    $actual = Get-ActionParameters "$client\$($wrappers[$action]).lua" $action
    if ($actual -cne $expected) { throw "$action MP parameters ($actual) differ from game ($expected)" }
}
$lua = "$out;$game\projectzomboid.jar"
$files = @(
    "$root\tools\settings\stubs.lua", "$client\KnoxTheme.lua", "$root\tools\lists\dragmag_pre.lua",
    "$shared\KnoxFootprintData.lua", "$shared\KnoxBagShapes.lua", "$shared\KnoxFootprint.lua",
    "$shared\KnoxGrid.lua", "$client\KnoxOrder.lua", "$client\KnoxDrag.lua", "$client\KnoxSelect.lua",
    "$client\KnoxActions.lua", "$client\KnoxGridView.lua", "$PSScriptRoot\transfers.lua"
)
Push-Location $game
try {
    & "$jdk\java.exe" -cp $lua LuaRun @files "$client\KnoxSearch.lua" "$PSScriptRoot\search_click.lua"
    if ($LASTEXITCODE -ne 0) { throw 'Transfer tests failed' }
    & "$jdk\java.exe" -cp $lua LuaRun "$root\tools\settings\stubs.lua" "$client\KnoxTheme.lua" `
        "$client\KnoxCrossed.lua" "$PSScriptRoot\crossed.lua"
    if ($LASTEXITCODE -ne 0) { throw 'Crossed tests failed' }
    $bench = $files[0..($files.Length-2)] + @(
        "$client\KnoxWindowDrag.lua", "$client\KnoxTestBench.lua", "$PSScriptRoot\bench.lua"
    )
    & "$jdk\java.exe" -cp $lua LuaRun "root=$root" @bench
    if ($LASTEXITCODE -ne 0) { throw 'Bench tests failed' }
    $devices = @(
        "$root\tools\settings\stubs.lua", "$client\KnoxTheme.lua", "$client\KnoxWindowDrag.lua",
        "$client\KnoxThread.lua", "$client\KnoxBattery.lua", "$client\KnoxTVWindow.lua", "$client\KnoxRadioWindow.lua",
        "$shared\KnoxCommandOrder.lua", "$shared\KnoxStove.lua", "$client\KnoxStoveWindow.lua", "$PSScriptRoot\device_pre.lua",
        "$shared\KnoxNestedTransfer.lua", "$shared\KnoxAlarm.lua", "$client\KnoxAlarmWindow.lua",
        "$game\media\lua\shared\Fluids\ISFluidTransferAction.lua",
        "$client\KnoxFluidWindow.lua", "$client\KnoxFluidInfo.lua", "$PSScriptRoot\devices.lua"
    )
    & "$jdk\java.exe" -cp $lua LuaRun @devices
    if ($LASTEXITCODE -ne 0) { throw 'Device tests failed' }
    & "$jdk\java.exe" -cp $lua LuaRun "$root\tools\settings\stubs.lua" "$PSScriptRoot\device_pre.lua" `
        "$shared\KnoxNestedTransfer.lua" "$shared\KnoxWeaponParts.lua" "$PSScriptRoot\parts.lua"
    if ($LASTEXITCODE -ne 0) { throw 'Weapon part tests failed' }
    & "$jdk\java.exe" -cp $lua LuaRun "$root\tools\settings\stubs.lua" "$client\KnoxTheme.lua" `
        "$client\KnoxInventoryPanel.lua" "$client\KnoxLootPanel.lua" "$PSScriptRoot\panels.lua"
    if ($LASTEXITCODE -ne 0) { throw 'Panel tests failed' }
    & (Join-Path $PSScriptRoot 'ui_input.ps1') -Classes $out
    & "$jdk\java.exe" -cp "$out;$cp" TVSnowTest $root
    if ($LASTEXITCODE -ne 0) { throw 'TV noise differs from the Lua fallback' }
    & "$jdk\java.exe" -cp "$out;$cp" TreesTest $root
    if ($LASTEXITCODE -ne 0) { throw 'Camp trees differ from the Lua fallback' }
    & "$jdk\java.exe" -cp "$out;$cp" NewsRoadTest $root
    if ($LASTEXITCODE -ne 0) { throw 'News road differs from the Lua fallback' }
    $routing = @(
        "$root\tools\settings\stubs.lua", "$PSScriptRoot\routing_pre.lua", "$client\KnoxTheme.lua",
        "$client\KnoxCompat.lua", "$client\KnoxMain.lua", "$PSScriptRoot\routing.lua"
    )
    foreach ($variant in 'all', 'off', 'partial', 'old', 'absent') {
        & "$jdk\java.exe" -cp $lua LuaRun "root=$root" "variant=$variant" @routing
        if ($LASTEXITCODE -ne 0) { throw "Routing tests failed ($variant)" }
    }
} finally { Pop-Location }
