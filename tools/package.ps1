# Build the DLL and the release ZIPs in dist\, then install the release into the game.
#   powershell -File package.ps1 [-NoInstall]
# ZIP layout is relative to the game folder (the one with SquirrelGun.exe).
param([switch]$NoInstall)
$root = Split-Path $PSScriptRoot -Parent
$version = "1.2.0"
$game = "C:\Program Files (x86)\Steam\steamapps\common\SquirrelWithAGun"
$win64 = "SquirrelGun\Binaries\Win64"

cmd /c "`"$root\native\build.cmd`"" 2>&1 | Where-Object { $_ -notmatch 'vswhere|operable program' }
if ($LASTEXITCODE -ne 0) { throw "build failed" }
$ErrorActionPreference = "Stop"

$stage = Join-Path $env:TEMP "sbs3d-stage"
Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue

# Mod only
$mod = "$stage\mod\$win64\ue4ss\Mods\SBS3D"
New-Item -ItemType Directory -Force "$mod\Scripts", "$mod\native" | Out-Null
Copy-Item "$root\mod\SBS3D\Scripts\main.lua" "$mod\Scripts\"
Copy-Item "$root\mod\SBS3D\native\swag3d.dll" "$mod\native\"
[IO.File]::WriteAllText("$mod\enabled.txt", "")

# With UE4SS: the unmodified release, with its sample mods that change the game (console,
# cheat manager, ...) switched off.
$full = "$stage\full"
New-Item -ItemType Directory -Force "$full\$win64" | Out-Null
Copy-Item "$root\third_party\UE4SS\dwmapi.dll" "$full\$win64\"
Copy-Item "$root\third_party\UE4SS\ue4ss" "$full\$win64\" -Recurse
$mt = "$full\$win64\ue4ss\Mods\mods.txt"
$lines = Get-Content $mt | ForEach-Object { if ($_ -match '^\s*(\w+)\s*:\s*\d' -and $Matches[1] -ne 'Keybinds') { "$($Matches[1]) : 0" } else { $_ } }
[IO.File]::WriteAllLines($mt, $lines)
Copy-Item "$stage\mod\*" $full -Recurse -Force

$dist = "$root\dist"
New-Item -ItemType Directory -Force $dist | Out-Null
$z1 = "$dist\SBS3D-$version.zip"; $z2 = "$dist\SBS3D-$version-with-UE4SS.zip"
Remove-Item $z1, $z2 -ErrorAction SilentlyContinue
Compress-Archive "$stage\mod\SquirrelGun" $z1
Compress-Archive "$full\SquirrelGun" $z2
"built $z1"
"built $z2"

if (-not $NoInstall) {
    Get-Process SquirrelGun-Win64-Shipping, SquirrelGun -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep 1
    $dst = "$game\$win64\ue4ss\Mods\SBS3D"
    Remove-Item "$dst\Scripts", "$dst\native", "$dst\dev.lua", "$dst\dev_out.txt", "$dst\menu_dump.txt" -Recurse -Force -ErrorAction SilentlyContinue
    Expand-Archive $z2 $game -Force
    "installed into $game"
}
