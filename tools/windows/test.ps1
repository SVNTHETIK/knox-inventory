# Bag windows over the game's own Kahlua, without launching a client.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$game = 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid'
$java = 'C:\Users\pielo\Zomboid\tools\jdk-25\bin\java.exe'
$shared = Join-Path $root '42\media\lua\shared\Knox'
$client = Join-Path $root '42\media\lua\client\Knox'
$files = @(
    "$root\tools\settings\stubs.lua", "$client\KnoxTheme.lua", "$PSScriptRoot\stubs.lua",
    "$shared\KnoxNestedTransfer.lua", "$client\KnoxNestedClient.lua", "$client\KnoxActions.lua",
    "$client\KnoxGridView.lua", "$client\KnoxDrag.lua", "$client\KnoxWindowDrag.lua",
    "$client\KnoxThread.lua", "$client\KnoxSearch.lua", "$client\KnoxInventoryPanel.lua",
    "$client\KnoxContainerWindow.lua", "$PSScriptRoot\test.lua"
)
Push-Location $game
try {
    & $java -cp "$game\projectzomboid.jar" "$root\java\tools\luacheck\LuaRun.java" @files
    if ($LASTEXITCODE -ne 0) { throw 'Bag window tests failed' }
    $cp = "$root\42\media\java\client\KnoxInventoryJava.jar;$game\projectzomboid.jar;$game\ZombieBuddy.jar"
    & $java -cp $cp "$PSScriptRoot\WindowGeometry.java"
    if ($LASTEXITCODE -ne 0) { throw 'Window geometry failed' }
} finally { Pop-Location }
