# From the title screen, load the latest save with Continue -> "Continue last save?" Yes.
# Uses the dev REPL (DEV = true) to wait for each menu instead of pressing keys blindly.
$here = $PSScriptRoot
$probe = Join-Path $env:TEMP "sbs3d-title-probe.lua"
[IO.File]::WriteAllText($probe, @'
local t = FindFirstOf("WBP_TitleMainBetter_C")
if t ~= nil and t:IsValid() and t:IsInViewport() then print("TITLE " .. tostring(t.MenuSelection)) else print("NOTITLE") end
'@)
for ($i = 0; $i -lt 12; $i++) {
    $r = & powershell -File "$here\dev.ps1" $probe
    if ($r -match "TITLE 0") { break }
    & powershell -File "$here\key.ps1" wait500 Enter | Out-Null
    Start-Sleep 3
}
if (-not ($r -match "TITLE 0")) { "title menu not reached"; exit 1 }
& powershell -File "$here\key.ps1" wait500 Enter wait1500 Up wait400 Enter | Out-Null
"loading the latest save"
