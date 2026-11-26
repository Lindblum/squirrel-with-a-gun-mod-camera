# Run Lua inside the game (SBS3D dev REPL) and print its output:  powershell -File dev.ps1 <file.lua>
param([Parameter(Mandatory = $true)][string]$File, [int]$TimeoutSec = 20)
$mod = "C:\Program Files (x86)\Steam\steamapps\common\SquirrelWithAGun\SquirrelGun\Binaries\Win64\ue4ss\Mods\SBS3D"
Remove-Item "$mod\dev_out.txt" -ErrorAction SilentlyContinue
Copy-Item $File "$mod\dev.lua.tmp" -Force
Move-Item "$mod\dev.lua.tmp" "$mod\dev.lua" -Force
$t0 = Get-Date
while (-not (Test-Path "$mod\dev_out.txt")) {
    if (((Get-Date) - $t0).TotalSeconds -gt $TimeoutSec) { "timeout (is the game running and the mod ticking?)"; exit 1 }
    Start-Sleep -Milliseconds 200
}
Start-Sleep -Milliseconds 100
Get-Content "$mod\dev_out.txt"
