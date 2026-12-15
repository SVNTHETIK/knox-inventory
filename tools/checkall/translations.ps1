# B42 calls String.formatted even for text without arguments. In particular
# "0%" broke the sound card on every load (author's logs, 2026-12-13).
param([string]$Root = (Join-Path $PSScriptRoot '..\..\42\media\lua\shared\Translate'))
$ErrorActionPreference = 'Stop'
$en = @{}
$problems = @()
foreach ($lang in 'EN', 'RU', 'CN') {
    $file = Join-Path $Root "$lang\IG_UI.json"
    $props = ([IO.File]::ReadAllText($file) | ConvertFrom-Json).PSObject.Properties
    $seen = @{}
    foreach ($p in $props) {
        $key = $p.Name
        $seen[$key] = $true
        if ($p.Value -isnot [string] -or ($p.Value -replace '%%|%[1-9]', '') -match '%') {
            $problems += "$lang $key invalid text or unescaped %"
            continue
        }
        $argsUsed = ([regex]::Matches(($p.Value -replace '%%',''), '%[1-9]').Value | Sort-Object -Unique) -join ','
        if ($lang -eq 'EN') { $en[$key] = $argsUsed }
        elseif (-not $en.ContainsKey($key) -or $en[$key] -cne $argsUsed) {
            $problems += "$lang $key missing EN key or different arguments [$argsUsed] vs [$($en[$key])]"
        }
    }
    # CN may fall back to EN, in particular on the developer's bench.
    if ($lang -eq 'RU') {
        foreach ($k in $en.Keys) { if (-not $seen.ContainsKey($k)) { $problems += "RU missing $k" } }
    }
    "JSON $lang ok, $($seen.Count) keys"
}
if ($problems.Count) { throw ($problems -join [Environment]::NewLine) }
