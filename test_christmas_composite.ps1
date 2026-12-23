$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$overlay = [System.Drawing.Bitmap]::FromFile((Resolve-Path 'assets/christmas_doodle_frame.png'))
$W = $overlay.Width
$H = $overlay.Height

$composite = New-Object System.Drawing.Bitmap($W, $H, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($composite)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit

# Rich cranberry fallback behind rounded corners
$g.Clear([System.Drawing.Color]::FromArgb(255, 138, 28, 34))

$sampleFiles = @(
    'assets/poses/bubbles_peace.jpg',
    'assets/poses/blossom_chin_rest.jpg',
    'assets/poses/buttercup_sassy.jpg',
    'assets/poses/ppg_group_hug.jpg'
)

$sidePad = 18
$photoW = 564
$photoH = 752
$slotYs = @(260, 1034, 1808, 2608)

function Get-RoundedRectPath([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2.0
    $path.AddArc($x, $y, $d, $d, 180.0, 90.0)
    $path.AddArc($x + $w - $d, $y, $d, $d, 270.0, 90.0)
    $path.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0.0, 90.0)
    $path.AddArc($x, $y + $h - $d, $d, $d, 90.0, 90.0)
    $path.CloseFigure()
    return $path
}

for ($i = 0; $i -lt 4; $i++) {
    $sy = $slotYs[$i]
    if (Test-Path $sampleFiles[$i]) {
        $img = [System.Drawing.Bitmap]::FromFile((Resolve-Path $sampleFiles[$i]))
        $state = $g.Save()
        $clipPath = Get-RoundedRectPath $sidePad $sy $photoW $photoH 18.0
        $g.SetClip($clipPath)
        $g.DrawImage($img, [float]$sidePad, [float]$sy, [float]$photoW, [float]$photoH)
        $clipPath.Dispose()
        $g.Restore($state)
        $img.Dispose()
    }
}

# Draw transparent Christmas frame overlay on top
$g.DrawImage($overlay, 0, 0, $W, $H)

# Simulate the live real-time editorial date drawn dynamically by js/frames.js
$now = Get-Date
$dateText = $now.ToString("MMM dd, yyyy").ToUpper()
$fontFamily = "Comic Sans MS" # local preview stand-in for Patrick Hand webfont
try {
    $testFont = New-Object System.Drawing.Font("Segoe Print", 26, [System.Drawing.FontStyle]::Bold)
    if ($testFont.Name -eq "Segoe Print") { $fontFamily = "Segoe Print" }
    $testFont.Dispose()
} catch {}
$dateFont = New-Object System.Drawing.Font($fontFamily, 26, [System.Drawing.FontStyle]::Bold)
$sf = New-Object System.Drawing.StringFormat
$sf.Alignment = [System.Drawing.StringAlignment]::Center
$sf.LineAlignment = [System.Drawing.StringAlignment]::Center

# Subtle warm shadow + cream lettering
$shadowBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(95, 45, 8, 12))
$dateBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 255, 246, 230))
$g.DrawString($dateText, $dateFont, $shadowBrush, 302.0, 3476.0, $sf)
$g.DrawString($dateText, $dateFont, $dateBrush, 300.0, 3474.0, $sf)

$shadowBrush.Dispose()
$dateBrush.Dispose()
$dateFont.Dispose()
$sf.Dispose()

$composite.Save('assets/test_christmas_composite.png', [System.Drawing.Imaging.ImageFormat]::Png)

# Save zoomed inspection crops so we can inspect edges closely!
function Save-Crop([int]$y, [int]$h, [string]$outName) {
    $cbmp = New-Object System.Drawing.Bitmap($W, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $cg = [System.Drawing.Graphics]::FromImage($cbmp)
    $cg.DrawImage($composite, (New-Object System.Drawing.Rectangle(0, 0, $W, $h)), (New-Object System.Drawing.Rectangle(0, $y, $W, $h)), [System.Drawing.GraphicsUnit]::Pixel)
    $cbmp.Save("assets/$outName", [System.Drawing.Imaging.ImageFormat]::Png)
    $cg.Dispose()
    $cbmp.Dispose()
}

Save-Crop 0 1120 "test_xmas_crop_top.png"
Save-Crop 1010 920 "test_xmas_crop_mid.png"
Save-Crop 2050 1510 "test_xmas_crop_bottom.png"

$g.Dispose()
$composite.Dispose()
$overlay.Dispose()
Write-Host "Created assets/test_christmas_composite.png + 3 inspection crops! Date: $dateText"
