# Writes Mono's 1024x1024 app icon (no alpha): white ring + dot on near-black.
param([string]$Out = "$PSScriptRoot/../Mono/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png")
Add-Type -AssemblyName System.Drawing

$size = 1024
$bmp = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.Clear([System.Drawing.Color]::FromArgb(10, 10, 10))

$c = $size / 2
$pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::White), 56
$r = 340 - 28  # outer radius 340, stroke centred on the path
$g.DrawEllipse($pen, $c - $r, $c - $r, 2 * $r, 2 * $r)
$g.FillEllipse([System.Drawing.Brushes]::White, $c - 120, $c - 120, 240, 240)

$g.Dispose()
$bmp.Save((Resolve-Path -LiteralPath (Split-Path $Out)).Path + "/" + (Split-Path $Out -Leaf), [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Output "Wrote $Out"
