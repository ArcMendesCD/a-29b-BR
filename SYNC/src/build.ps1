# Builds bin/A29B_sync.dll with the zig compiler
$root = Split-Path (Split-Path $PSScriptRoot)
$outDll = Join-Path $root "bin\A29B_sync.dll"
zig c++ -target x86_64-windows-gnu -shared -O2 -s -std=c++17 -Wall (Join-Path $PSScriptRoot "A29B_sync.cpp") -o $outDll -lkernel32
if ($LASTEXITCODE -ne 0) { throw "Compilation failed with exit code $LASTEXITCODE" }
Get-ChildItem (Join-Path $root "bin") -Filter "A29B_sync.*" | Where-Object Extension -ne ".dll" | Remove-Item
Get-Item $outDll | Select-Object FullName, Length, LastWriteTime
