# Dev deploy: stop the game, build the DLL, copy the mod into the game's UE4SS Mods folder.
#   powershell -File deploy.ps1 [-NoBuild] [-Launch] [-KeepGame]
param([switch]$NoBuild, [switch]$Launch, [switch]$KeepGame)
$root = Split-Path $PSScriptRoot -Parent
$game = "C:\Program Files (x86)\Steam\steamapps\common\SquirrelWithAGun\SquirrelGun\Binaries\Win64"
if (-not $KeepGame) {
    Get-Process SquirrelGun-Win64-Shipping, SquirrelGun -ErrorAction SilentlyContinue | Stop-Process -Force
    while (Get-Process SquirrelGun-Win64-Shipping -ErrorAction SilentlyContinue) { Start-Sleep -Milliseconds 300 }
    Start-Sleep 1
}
if (-not $NoBuild) {
    cmd /c "`"$root\native\build.cmd`"" 2>&1 | Where-Object { $_ -notmatch 'vswhere|operable program' }
    if ($LASTEXITCODE -ne 0) { throw "build failed" }
}
$dst = "$game\ue4ss\Mods\SBS3D"
New-Item -ItemType Directory -Force "$dst\Scripts", "$dst\native" | Out-Null
Copy-Item "$root\mod\SBS3D\Scripts\*" "$dst\Scripts" -Force
if (-not $KeepGame) { Copy-Item "$root\mod\SBS3D\native\swag3d.dll" "$dst\native" -Force }
if (-not (Test-Path "$dst\enabled.txt")) { Set-Content "$dst\enabled.txt" "" -Encoding ascii }
"deployed to $dst"
if ($Launch) { Start-Process "steam://rungameid/2067050"; "launched" }
