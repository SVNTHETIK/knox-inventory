# No game launch, no real profile. File tests use the game's B42.23 storage class.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot\..\..").Path
$game = 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid'
$jdk = 'C:\Users\pielo\Zomboid\tools\jdk-25\bin'
$out = "$root\java\build\storage"
$cp = "$out;$root\42\media\java\client\KnoxInventoryJava.jar;$game\projectzomboid.jar;$game\ZombieBuddy.jar"
$client = "$root\42\media\lua\client\Knox"
$shared = "$root\42\media\lua\shared\Knox"
& "$jdk\javac.exe" -encoding UTF-8 -cp $cp -d $out "$PSScriptRoot\StorageTest.java" "$root\java\tools\luacheck\LuaRun.java"
if ($LASTEXITCODE) { throw 'storage compilation failed' }
& "$jdk\java.exe" "-Duser.home=$out" -cp $cp knox.java.StorageTest
if ($LASTEXITCODE) { throw 'storage file tests failed' }
Push-Location $game
try {
    $files = @("$root\tools\settings\stubs.lua", "$PSScriptRoot\profile.lua", "$shared\KnoxStorage.lua",
        "$client\KnoxTheme.lua", "$client\KnoxMenuPlace.lua", "$shared\KnoxFootprint.lua",
        "$shared\KnoxPresets.lua", "$shared\KnoxNet.lua", "$PSScriptRoot\test.lua",
        "$client\KnoxTheme.lua", "$PSScriptRoot\restart.lua")
    foreach ($scenario in 'upgrade','both','clean','interrupt','blocked') {
        & "$jdk\java.exe" "-Duser.home=$out" -cp $cp LuaRun "scenario=$scenario" @files
        if ($LASTEXITCODE) { throw "storage scenario failed ($scenario)" }
    }
} finally { Pop-Location }
