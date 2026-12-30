# KnoxNet and nested transfers on B42's Lua and packets, outside the game.
# -Stress adds 10,000 two-player races. -LuaDebug also tests debug compilation.
param([switch]$Stress, [switch]$LuaDebug)
$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$game = "C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid"
$java = "C:\Users\pielo\Zomboid\tools\jdk-25\bin\java.exe"
$run = (Join-Path $PSScriptRoot '..\..\java\tools\luacheck\LuaRun.java')
$shared = Join-Path $root '42\media\lua\shared\Knox'
Push-Location $game
try {
    & $java -cp "$game\projectzomboid.jar" $run (Join-Path $PSScriptRoot "stubs.lua") `
        "$shared\KnoxFootprintData.lua" "$shared\KnoxBagShapes.lua" "$shared\KnoxFootprint.lua" `
        "$shared\KnoxPresets.lua" "$shared\KnoxNet.lua" "$shared\KnoxGrid.lua" (Join-Path $PSScriptRoot "test.lua")
    if ($LASTEXITCODE) { throw "KnoxNet failed" }
} finally { Pop-Location }

# The game reads stdlib.lua from the working directory. Isolate the fixture
# from installed assets, server settings, players' profiles and saves.
$tempRoot = (Get-Item -LiteralPath ([IO.Path]::GetTempPath())).FullName.TrimEnd('\')
$leaf = "KnoxWire-" + [guid]::NewGuid().ToString("N")
$scratch = (New-Item -ItemType Directory -Path (Join-Path $tempRoot $leaf)).FullName
Push-Location $scratch
try {
    Copy-Item -LiteralPath "$game\stdlib.lua" -Destination (Join-Path $scratch "stdlib.lua")
    # Constructing a real BaseVehicle loads definitions even without a game.
    $defines = New-Item -ItemType Directory -Path (Join-Path $scratch "media\lua\shared") -Force
    Set-Content -LiteralPath (Join-Path $defines.FullName "defines.lua") -Value 'ZomboidGlobals = {}' -Encoding ASCII
    $libs = "$game\projectzomboid.jar;$game\ZombieBuddy.jar"
    & (Join-Path (Split-Path -Parent $java) 'javac.exe') -encoding UTF-8 -cp $libs -d $scratch `
        (Join-Path $PSScriptRoot "NestedWire.java") (Join-Path $root "tools\audit\driver\DriverParity.java") `
        (Join-Path $root "tools\audit\radio\RadioPresets.java") `
        (Join-Path $root "java\src\knox\java\KnoxBodyBag.java") `
        (Join-Path $root "java\src\knox\java\KnoxWeaponSpread.java")
    if ($LASTEXITCODE) { throw "Nested transfer fixture failed to compile" }
    & $java --enable-native-access=ALL-UNNAMED "-Duser.home=$scratch" "-Djava.io.tmpdir=$scratch" `
        "-Dknox.nested.stress=$($Stress.IsPresent)" "-Dknox.nested.debug=$($LuaDebug.IsPresent)" `
        -cp "$scratch;$libs" NestedWire $game $root
    if ($LASTEXITCODE) { throw "Nested transfer tests failed" }
    & $java --enable-native-access=ALL-UNNAMED "-Duser.home=$scratch" "-Djava.io.tmpdir=$scratch" `
        "-Dknox.nested.debug=$($LuaDebug.IsPresent)" -cp "$scratch;$libs" DriverParity $game $root
    if ($LASTEXITCODE) { throw "Vehicle door tests failed" }
    & $java --enable-native-access=ALL-UNNAMED "-Duser.home=$scratch" "-Djava.io.tmpdir=$scratch" `
        "-Dknox.nested.debug=$($LuaDebug.IsPresent)" -cp "$scratch;$libs" RadioPresets $game $root
    if ($LASTEXITCODE) { throw "Radio preset tests failed" }
} finally {
    Pop-Location
    # LWJGL extracts native libraries and PZ makes an empty profile here.
    # Remove only this run's private scratch directory.
    $folder = Get-Item -LiteralPath $scratch -Force
    if ($folder.Name -eq $leaf -and $folder.Parent.FullName -eq $tempRoot -and
            -not ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        Remove-Item -LiteralPath $folder.FullName -Recurse -Force
    }
}
