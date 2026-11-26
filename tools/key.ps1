# Focus the game window and press keys:  powershell -File key.ps1 F8 [Enter Down ...]  (virtual-key names)
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Keys)
Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System; using System.Runtime.InteropServices; using System.Threading;
public static class K {
  [DllImport("user32.dll")] static extern uint SendInput(uint n, INPUT[] i, int size);
  [DllImport("user32.dll")] static extern uint MapVirtualKey(uint code, uint type);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [StructLayout(LayoutKind.Sequential)] struct KEYBDINPUT { public ushort vk, scan; public uint flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Explicit, Size = 40)] struct INPUT { [FieldOffset(0)] public uint type; [FieldOffset(8)] public KEYBDINPUT ki; }
  static void Send(ushort vk, uint flags) {
    var i = new INPUT[1]; i[0].type = 1; i[0].ki.vk = vk; i[0].ki.scan = (ushort)MapVirtualKey(vk, 0); i[0].ki.flags = 0x0008u | flags;
    SendInput(1, i, 40); Thread.Sleep(60);
  }
  public static void Down(ushort vk) { Send(vk, 0); }
  public static void Up(ushort vk) { Send(vk, 2); }
  public static void Press(ushort vk, bool ext) {
    var i = new INPUT[1]; i[0].type = 1; i[0].ki.vk = vk; i[0].ki.scan = (ushort)MapVirtualKey(vk, 0);
    i[0].ki.flags = 0x0008u | (ext ? 1u : 0u);  // KEYEVENTF_SCANCODE
    SendInput(1, i, 40); Thread.Sleep(80);
    i[0].ki.flags |= 0x0002;  // KEYUP
    SendInput(1, i, 40); Thread.Sleep(120);
  }
}
"@
$p = Get-Process SquirrelGun-Win64-Shipping -ErrorAction SilentlyContinue | Select-Object -First 1
if ($p -and $p.MainWindowHandle -ne 0) { [K]::Down(0x12); [K]::Up(0x12); [K]::SetForegroundWindow($p.MainWindowHandle) | Out-Null; Start-Sleep -Milliseconds 300 }
$ext = @('Up','Down','Left','Right','Insert','Delete','Home','End','PageUp','PageDown')
foreach ($k in $Keys) {
  if ($k -match '^wait(\d+)$') { Start-Sleep -Milliseconds ([int]$Matches[1]); continue }
  if ($k -match '^hold(\d+):(.+)$') {
    $ms = [int]$Matches[1]; $hk = [uint16][System.Windows.Forms.Keys]::($Matches[2])
    [K]::Down($hk); Start-Sleep -Milliseconds $ms; [K]::Up($hk); continue
  }
  $mod = $null
  if ($k -match '^(Ctrl|Shift|Alt)\+(.+)$') { $mod = @{Ctrl=0x11;Shift=0x10;Alt=0x12}[$Matches[1]]; $k = $Matches[2] }
  $vk = [uint16][System.Windows.Forms.Keys]::$k
  if ($mod) { [K]::Down([uint16]$mod) }
  [K]::Press($vk, $ext -contains $k)
  if ($mod) { [K]::Up([uint16]$mod) }
}
"sent $($Keys -join ' ')"
