# Screenshot of the primary screen (or the game window) to a PNG, scaled down for viewing.
#   powershell -File shot.ps1 <out.png> [maxWidth]
param([string]$Out, [int]$MaxWidth = 1600)
Add-Type -AssemblyName System.Drawing, System.Windows.Forms
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class DpiAware { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }
"@
[DpiAware]::SetProcessDPIAware() | Out-Null
$b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($b.X, $b.Y, 0, 0, $bmp.Size)
$g.Dispose()
if ($b.Width -gt $MaxWidth) {
    $h = [int]($b.Height * $MaxWidth / $b.Width)
    $s = New-Object System.Drawing.Bitmap $MaxWidth, $h
    $g2 = [System.Drawing.Graphics]::FromImage($s)
    $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g2.DrawImage($bmp, 0, 0, $MaxWidth, $h)
    $g2.Dispose(); $bmp.Dispose(); $bmp = $s
}
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
"saved $Out ($($b.Width)x$($b.Height))"
