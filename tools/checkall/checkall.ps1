# Every offline check of Knox Inventory in one go (the big check-up, 2026-10-21):
# LuaCheck (syntax), GlobalScan (globals new or gone against globals_baseline.txt -
# a new READ-ONLY name that isn't game API is a typo), the three translations read
# as JSON, every test suite, uilint. One line per check.
#   tools\checkall\checkall.ps1 [-baseline]   (-baseline: take today's globals as the baseline)
param([switch]$baseline)
$ErrorActionPreference = 'Continue'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$mod = Split-Path -Parent (Split-Path -Parent $here)
$game = 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid'
$java = 'C:\Users\pielo\Zomboid\tools\jdk-25\bin\java.exe'
$t = Join-Path $mod 'java\tools\luacheck'
$files = (Get-ChildItem -Recurse -Filter *.lua (Join-Path $mod '42\media\lua')).FullName
$problems = @()
$lua = ((& $java -cp "$game\projectzomboid.jar" "$t\LuaCheck.java" $files) -join ' ')
"LuaCheck: $lua"
if ($LASTEXITCODE -ne 0 -or $lua -notmatch 'all ok') { $problems += 'LuaCheck' }
$now = & $java -cp "$game\projectzomboid.jar" "$t\GlobalScan.java" $files
if ($LASTEXITCODE -ne 0 -or -not $now) { throw 'GlobalScan failed' }
$base = Join-Path $here 'globals_baseline.txt'
if ($baseline) { [IO.File]::WriteAllLines($base, [string[]]$now, (New-Object Text.UTF8Encoding($false))) }
$nameOf = { param($l) if ($l -match '^(READ-ONLY|SET) (\S+)') { $Matches[1] + ' ' + $Matches[2] } }
$b = @{}; foreach ($l in (Get-Content $base)) { $k = & $nameOf $l; if ($k) { $b[$k] = $true } }
$n = @{}; $newG = @(); foreach ($l in $now) { $k = & $nameOf $l; if ($k) { $n[$k] = $true; if (-not $b.ContainsKey($k)) { $newG += $l } } }
$gone = @(); foreach ($k in $b.Keys) { if (-not $n.ContainsKey($k)) { $gone += $k } }
"GlobalScan: new [" + ($newG -join '; ') + "] gone [" + ($gone -join ', ') + "]"
if ($newG.Count -or $gone.Count) { $problems += 'GlobalScan' }
try { & (Join-Path $here 'translations.ps1') }
catch { "JSON: BROKEN $_"; $problems += 'JSON' }
# One .ps1 can invoke several JVMs. A later successful process must not
# hide an earlier crash or a missing summary (audit, 2026-12-13).
$multiple = @{net=4; search=2; settings=2; carradio=3; dash=6; menu=2; perf=3; lists=11; scene=2; storage=6; windows=2; audit=17}
foreach ($s in 'footprint', 'order', 'home', 'search', 'found', 'saveguard', 'net', 'carradio', 'dash', 'menu', 'gen', 'perf', 'crosshair', 'vpscreen', 'settings', 'editor', 'pinned', 'newslive', 'lists', 'place', 'freegrid', 'bar', 'barwalk', 'winter', 'scene', 'health', 'snake', 'storage', 'diagnostics', 'windows', 'screen', 'audit') {
    try {
        $out = & (Join-Path $mod "tools\$s\test.ps1") 2>&1 | Out-String
        $code = $LASTEXITCODE
    } catch { $out = "$_"; $code = 1 }
    $lines = ($out -split "`r?`n") | Where-Object { $_ -match 'pass|FAIL|rror|^Exception|Optional target' -and $_ -notmatch 'NativeCommandError' }
    "${s}: " + ($lines -join ' | ')
    $expected = if ($multiple.ContainsKey($s)) { $multiple[$s] } else { 1 }
    $summaries = @($lines | Where-Object { $_ -match '(?i)(\d+ pass(ed)?,? 0 fail|pass[= ]\d+[, ]+fail[= ]0\b|all passed)' })
    if ($code -ne 0 -or $summaries.Count -lt $expected -or $out -match '(?m)^\s*(FAIL\b|ERROR in |Exception in thread)' -or
        $out -match '(?i)\b(?:[1-9]\d* fail(?:ed|ures?)?\b(?!\s*[=\d])|fail[= ]+[1-9]\d*\b)') {
        $problems += $s
        if (-not $lines) { $out }
    }
}
$runtime = (& (Join-Path $mod 'java\tools\runtime\test.ps1') 2>&1 | Out-String).Trim()
$runtime
if ($LASTEXITCODE -ne 0 -or $runtime -notmatch 'runtime: \d+ pass, 0 fail') { $problems += 'runtime' }
$hot = (& (Join-Path $mod 'tools\hot\test.ps1') -brief 2>&1 | ForEach-Object { "$_" }) -join ' | '
"hot: $hot"
if ($LASTEXITCODE -ne 0 -or $hot -match '\bFAIL\b|Exception' -or $hot -notmatch 'hot: all pass' -or $hot -notmatch 'hot-dev: all pass' -or $hot -notmatch 'javatest: all pass' -or $hot -notmatch 'scenario: all pass') { $problems += 'hot' }
$ui = (& (Join-Path $mod 'tools\uilint\uilint.ps1') 2>&1 | Select-Object -Last 1) -join ' '
"uilint: $ui"
if ($ui -notmatch 'files over baseline: 0$') { $problems += 'uilint' }
if ($problems.Count) { throw ("Failed: " + ($problems -join ', ')) }
