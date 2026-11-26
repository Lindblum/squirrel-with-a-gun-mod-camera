# Focus the game window and move the mouse relatively, in steps:  powershell -File mouse.ps1 <dx> <dy> [steps]
param([int]$Dx, [int]$Dy, [int]$Steps = 20)
Add-Type @"
using System; using System.Runtime.InteropServices; using System.Threading;
public static class M {
  [DllImport("user32.dll")] static extern uint SendInput(uint n, INPUT[] i, int size);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [StructLayout(LayoutKind.Sequential)] struct MOUSEINPUT { public int dx, dy; public uint data, flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Explicit, Size = 40)] struct INPUT { [FieldOffset(0)] public uint type; [FieldOffset(8)] public MOUSEINPUT mi; }
  public static void Move(int dx, int dy) {
    var i = new INPUT[1]; i[0].type = 0; i[0].mi.dx = dx; i[0].mi.dy = dy; i[0].mi.flags = 1;  // MOUSEEVENTF_MOVE
    SendInput(1, i, 40); Thread.Sleep(16);
  }
}
"@
$p = Get-Process SquirrelGun-Win64-Shipping -ErrorAction SilentlyContinue | Select-Object -First 1
if ($p -and $p.MainWindowHandle -ne 0) { [M]::SetForegroundWindow($p.MainWindowHandle) | Out-Null; Start-Sleep -Milliseconds 300 }
for ($s = 0; $s -lt $Steps; $s++) { [M]::Move([int]($Dx / $Steps), [int]($Dy / $Steps)) }
"moved $Dx $Dy"
