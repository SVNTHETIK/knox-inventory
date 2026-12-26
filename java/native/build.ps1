# Run in a VS 2022 x64 Native Tools terminal, using NVIDIA/DLSS at
# 9981c6350dc58c0ce21f024fd65e31e851c31689. Supply SDK headers, x64
# nvsdk_ngx_d.lib (/MD), and the signed release nvngx_dlss.dll. Either
# the SDK checkout or a flat build directory is fine. Never copy dev DLLs.
param(
    [Parameter(Mandatory=$true)][string]$Sdk,
    [Parameter(Mandatory=$true)][string]$Output,
    [string]$Jdk = $env:JAVA_HOME
)
$ErrorActionPreference = 'Stop'
if (!$Jdk -or !(Test-Path -LiteralPath "$Jdk/include/win32/jni_md.h")) { throw 'Set -Jdk to the JDK root' }
$src = Join-Path $PSScriptRoot 'KnoxNGX.cpp'
$files = Get-ChildItem -LiteralPath $Sdk -Recurse -File
$inc = ($files | Where-Object Name -eq 'nvsdk_ngx.h' | Select-Object -First 1).DirectoryName
$lib = ($files | Where-Object { $_.Name -eq 'nvsdk_ngx_d.lib' -and (Get-FileHash -LiteralPath $_.FullName).Hash -eq 'BC43DF9EC032004FDE681D3E3AFD01CDE239E03A0125B822E88674C84287F99C' } | Select-Object -First 1).FullName
$dll = ($files | Where-Object { $_.Name -eq 'nvngx_dlss.dll' -and (Get-FileHash -LiteralPath $_.FullName).Hash -eq 'D00B5B0AB29C3CA101B70C3A5ECB3A01B7EF33766A3383A28A18623083E6123E' } | Select-Object -First 1).FullName
if (!$inc -or !$lib -or !$dll) { throw 'Expected the pinned NGX headers, library and production runtime' }
$sig = Get-AuthenticodeSignature -LiteralPath $dll
if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'NVIDIA Corporation') { throw 'Invalid runtime signature' }
if (Test-Path -LiteralPath $Output) { throw 'Use a fresh output directory outside the Workshop tree' }
New-Item -ItemType Directory -Path $Output | Out-Null
Push-Location -LiteralPath $Output
try {
    & cl.exe /nologo /LD /MD /O2 /EHsc /std:c++17 "/I$inc" "/I$Jdk/include" "/I$Jdk/include/win32" $src $lib D3D11.lib opengl32.lib advapi32.lib shell32.lib user32.lib ole32.lib wintrust.lib crypt32.lib version.lib /link /OUT:KnoxNGX.dll
    if ($LASTEXITCODE) { throw 'Native build failed' }
    $dest = New-Item -ItemType Directory -Path 'KnoxInventory/ngx2' -Force
    Copy-Item -LiteralPath 'KnoxNGX.dll',$dll -Destination $dest.FullName
    Copy-Item -Path "$PSScriptRoot/../../42/media/knox/ngx/*.txt" -Destination $dest.FullName
    Write-Output "Review this BRIDGE digest in KnoxNGX.java and rebuild the jar before installing the pair."
    (Get-FileHash -LiteralPath 'KnoxNGX.dll').Hash
} finally {
    Pop-Location
}
