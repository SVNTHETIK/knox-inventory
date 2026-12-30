# Runs tools\dash\test.lua: KnoxDashboard.lua on the game's own Lua, outside the game
# (both bodies, every state, every control, four screens).
#   tools\dash\test.ps1 [-snap <folder>]   also a frame of each state as a PNG (snap.ps1)
#                       [-lang EN]          the texts of that language (RU by default)
param([string]$snap, [string]$lang = "RU")
$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$game = "C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid"
$java = "C:\Users\pielo\Zomboid\tools\jdk-25\bin\java.exe"
$run = (Join-Path $PSScriptRoot '..\..\java\tools\luacheck\LuaRun.java')
$pics = (Get-ChildItem (Join-Path $root "42\media\ui\knoxdash") -Filter *.png | ForEach-Object { $_.BaseName }) -join ","
$extra = @("lang=$lang")
if ($snap) {
    New-Item -ItemType Directory -Force $snap | Out-Null
    $snap = (Resolve-Path $snap).Path
    $extra += "snap=$($snap -replace '\\', '/')"
}
Push-Location $game
try {
    & $java -cp "$game\projectzomboid.jar" $run "pics=$pics" "root=$($root -replace '\\', '/')" @extra (Join-Path $PSScriptRoot "stubs.lua") `
        (Join-Path $root "42\media\lua\shared\Knox\KnoxNet.lua") (Join-Path $root "42\media\lua\shared\Knox\KnoxNestedTransfer.lua") `
        (Join-Path $root "42\media\lua\shared\Knox\KnoxIgnition.lua") (Join-Path $PSScriptRoot "ignition.lua") `
        (Join-Path $root "42\media\lua\client\Knox\KnoxDashDemo.lua") (Join-Path $root "42\media\lua\client\Knox\KnoxDashboard.lua") (Join-Path $PSScriptRoot "test.lua")
    if ($LASTEXITCODE -ne 0) { throw 'Dashboard test failed' }
} finally { Pop-Location }

# The B42 vehicle and inventory tests share a real character. Keep the fixture, its
# minimal definitions and its profile in a new private directory.
$tempRoot = (Get-Item -LiteralPath ([IO.Path]::GetTempPath())).FullName.TrimEnd('\')
$leaf = 'KnoxDash-' + [guid]::NewGuid().ToString('N')
$out = (New-Item -ItemType Directory -Path (Join-Path $tempRoot $leaf)).FullName
Push-Location $out
try {
    Copy-Item -LiteralPath "$game\stdlib.lua" -Destination $out
    New-Item -ItemType Directory -Path "$out\media\lua\shared" -Force | Out-Null
    [IO.File]::WriteAllText("$out\media\lua\shared\defines.lua", 'ZomboidGlobals = {}')
    $cp = "$root\42\media\java\client\KnoxInventoryJava.jar;$game\projectzomboid.jar;$game\ZombieBuddy.jar"
    $javac = Join-Path (Split-Path $java) 'javac.exe'
    & $javac -encoding UTF-8 -cp $cp -d $out (Join-Path $PSScriptRoot 'SpeedArcTest.java') `
        (Join-Path $PSScriptRoot 'CarKeyTest.java') (Join-Path $root 'tools\net\NestedWire.java') `
        (Join-Path $root 'tools\audit\GridSnapshotTest.java') (Join-Path $root 'tools\audit\GridCollectTest.java') `
        (Join-Path $PSScriptRoot 'BatterySyncTest.java')
    if ($LASTEXITCODE -ne 0) { throw 'Dashboard Java test compilation failed' }
    & $java "-Duser.home=$out" "-Djava.io.tmpdir=$out" -cp "$out;$cp" SpeedArcTest $root
    if ($LASTEXITCODE -ne 0) { throw 'Speedometer differs from Lua' }
    & $java --enable-native-access=ALL-UNNAMED "-Duser.home=$out" "-Djava.io.tmpdir=$out" -cp "$out;$cp" CarKeyTest
    if ($LASTEXITCODE -ne 0) { throw 'SP key tests failed' }
    & $java --enable-native-access=ALL-UNNAMED "-Duser.home=$out" "-Djava.io.tmpdir=$out" -cp "$out;$cp" GridSnapshotTest
    if ($LASTEXITCODE -ne 0) { throw 'Grid snapshot tests failed' }
    & $java --enable-native-access=ALL-UNNAMED "-Duser.home=$out" "-Djava.io.tmpdir=$out" -cp "$out;$cp" GridCollectTest $root
    if ($LASTEXITCODE -ne 0) { throw 'Grid collection tests failed' }
    & $java --enable-native-access=ALL-UNNAMED "-Duser.home=$out" "-Djava.io.tmpdir=$out" -cp "$out;$cp" BatterySyncTest
    if ($LASTEXITCODE -ne 0) { throw 'Battery sync tests failed' }
} finally {
    Pop-Location
    $folder = Get-Item -LiteralPath $out -Force
    if ($folder.Name -eq $leaf -and $folder.Parent.FullName -eq $tempRoot -and
            -not ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        Remove-Item -LiteralPath $folder.FullName -Recurse -Force
    }
}
if ($snap) { & (Join-Path $PSScriptRoot "snap.ps1") $snap }
