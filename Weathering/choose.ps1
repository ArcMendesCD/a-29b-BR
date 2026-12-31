param([string]$Level)
$ErrorActionPreference = 'Stop'
$mod  = Split-Path -Parent $PSScriptRoot
$liv  = Join-Path $mod 'Liveries\Cockpit_A-29B'
$keep = Join-Path $PSScriptRoot 'Level 2 textures'
$src  = @{ '1' = (Join-Path $liv 'Level 1 - Factory'); '2' = $keep; '3' = (Join-Path $liv 'Level 3 - Veteran') }
if (-not $Level) {
    Write-Host 'A-29B cockpit weathering'
    Write-Host '  1  Factory      new aircraft, light handling marks'
    Write-Host '  2  Operational  line aircraft, worn edges and soiling (default)'
    Write-Host '  3  Veteran      heavy wear, bare metal, faded lettering'
    $Level = Read-Host 'Level (1, 2 or 3)'
}
if (-not $src.ContainsKey($Level)) { Write-Host 'Nothing changed: choose 1, 2 or 3.'; exit 1 }
$files = Get-Content (Join-Path $PSScriptRoot 'files.txt') | Where-Object { $_ } | ForEach-Object { $p = $_.Split('|'); [pscustomobject]@{ Name = $p[0]; Path = Join-Path $mod $p[1] } }
$done = Join-Path $keep 'complete.txt'
if (-not (Test-Path $done)) {
    if ($Level -eq '2') { Write-Host 'Level 2 is already in place.'; exit 0 }
    New-Item -ItemType Directory -Force $keep | Out-Null
    foreach ($f in $files) { Copy-Item $f.Path (Join-Path $keep $f.Name) -Force }
    Set-Content $done 'copy of the default textures'
}
$from = $src[$Level]
foreach ($f in $files) { if (-not (Test-Path (Join-Path $from $f.Name))) { Write-Host "Nothing changed: $($f.Name) is missing in $from"; exit 1 } }
foreach ($f in $files) { Copy-Item (Join-Path $from $f.Name) $f.Path -Force }
Write-Host "Level $Level installed. In DCS leave CUSTOMIZED COCKPIT on default."
