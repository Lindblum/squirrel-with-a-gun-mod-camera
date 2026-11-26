# Deploy (optional build), launch, and wait until the mod reports "3D ready" in a log written by this launch.
param([switch]$Build, [int]$TimeoutSec = 120)
$root = Split-Path $PSScriptRoot -Parent
$log = "C:\Program Files (x86)\Steam\steamapps\common\SquirrelWithAGun\SquirrelGun\Binaries\Win64\ue4ss\UE4SS.log"
if ($Build) { & "$PSScriptRoot\deploy.ps1" } else { & "$PSScriptRoot\deploy.ps1" -NoBuild }
Remove-Item "$(Split-Path $log)\Mods\SBS3D\dev.lua" -ErrorAction SilentlyContinue
$start = Get-Date
Start-Process "steam://rungameid/2067050"
while ($true) {
    if (((Get-Date) - $start).TotalSeconds -gt $TimeoutSec) { "timeout waiting for 3D ready"; exit 1 }
    Start-Sleep 1
    if (-not (Test-Path $log)) { continue }
    if ((Get-Item $log).CreationTime -lt $start -and (Get-Item $log).LastWriteTime -lt $start) { continue }
    $hit = Select-String -Path $log -Pattern "\[SBS3D\] (3D ready|ERROR)" | Select-Object -Last 1
    if ($hit -and (Get-Process SquirrelGun-Win64-Shipping -ErrorAction SilentlyContinue)) {
        $p = Get-Process SquirrelGun-Win64-Shipping
        if ($p.StartTime -gt $start.AddSeconds(-5)) { $hit.Line; break }
    }
}
Start-Sleep 4
