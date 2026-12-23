$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$W = 600
$H = 3560

$headerH = 260
$sidePad = 18
$pw = $W - ($sidePad * 2) # 564
$ph = 752                  # exact 3:4 portrait aspect ratio
$gap = 22
$gap34 = 48

$slot1Y = $headerH                    # 260..1012
$slot2Y = $slot1Y + $ph + $gap        # 1034..1786
$slot3Y = $slot2Y + $ph + $gap        # 1808..2560
$slot4Y = $slot3Y + $ph + $gap34      # 2608..3360
# Footer: 3360..3560 (200px)

$slots = @(
    @{ X = $sidePad; Y = $slot1Y; W = $pw; H = $ph; R = 18.0 },
    @{ X = $sidePad; Y = $slot2Y; W = $pw; H = $ph; R = 18.0 },
    @{ X = $sidePad; Y = $slot3Y; W = $pw; H = $ph; R = 18.0 },
    @{ X = $sidePad; Y = $slot4Y; W = $pw; H = $ph; R = 18.0 }
)

$stickerDir = Join-Path $PSScriptRoot "assets\christmas_stickers"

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

function Draw-StickerRotated($g, [string]$fileName, [float]$cx, [float]$cy, [float]$targetW, [float]$angleDeg, [bool]$flipX = $false, [bool]$withShadow = $true) {
    $path = Join-Path $stickerDir $fileName
    if (-not (Test-Path $path)) { Write-Warning "Missing sticker: $path"; return }
    $img = [System.Drawing.Bitmap]::FromFile($path)
    $targetH = $targetW * ($img.Height / [float]$img.Width)

    $state = $g.Save()
    $g.TranslateTransform($cx, $cy)
    $g.RotateTransform($angleDeg)
    if ($flipX) { $g.ScaleTransform(-1.0, 1.0) }

    if ($withShadow) {
        # Subtle warm soft drop shadow behind die-cut sticker
        $cm = New-Object System.Drawing.Imaging.ColorMatrix
        $cm.Matrix00 = 0.0; $cm.Matrix11 = 0.0; $cm.Matrix22 = 0.0
        $cm.Matrix40 = 0.14; $cm.Matrix41 = 0.03; $cm.Matrix42 = 0.04
        $cm.Matrix33 = 0.24
        $ia = New-Object System.Drawing.Imaging.ImageAttributes
        $ia.SetColorMatrix($cm)
        $sxOff = [int](-$targetW / 2.0 + 2.0)
        $syOff = [int](-$targetH / 2.0 + 4.0)
        $sr = New-Object System.Drawing.Rectangle($sxOff, $syOff, [int]$targetW, [int]$targetH)
        $g.DrawImage($img, $sr, 0, 0, $img.Width, $img.Height, [System.Drawing.GraphicsUnit]::Pixel, $ia)
        $ia.Dispose()
    }

    $drX = [float](-$targetW / 2.0)
    $drY = [float](-$targetH / 2.0)
    $dr = New-Object System.Drawing.RectangleF($drX, $drY, [float]$targetW, [float]$targetH)
    $g.DrawImage($img, $dr)
    $g.Restore($state)
    $img.Dispose()
}

function Draw-PineGarlandBorder($g, [float]$sx, [float]$sy, [float]$sw, [float]$sh) {
    $rng = New-Object System.Random 20261223

    # Build evenly-spaced perimeter points hugging the rounded rectangle of Slot 4
    $pts = New-Object System.Collections.Generic.List[System.Drawing.PointF]
    $inset = 2.0
    $x0 = $sx - $inset
    $y0 = $sy - $inset
    $x1 = $sx + $sw + $inset
    $y1 = $sy + $sh + $inset
    $step = 13.0

    # Top edge (left to right)
    for ($x = $x0 + 8; $x -le $x1 - 8; $x += $step) {
        $wob = ($rng.NextDouble() - 0.5) * 4.5
        $pts.Add([System.Drawing.PointF]::new([float]$x, [float]($y0 + $wob)))
    }
    # Right edge (top to bottom)
    for ($y = $y0 + 8; $y -le $y1 - 8; $y += $step) {
        $wob = ($rng.NextDouble() - 0.5) * 4.5
        $pts.Add([System.Drawing.PointF]::new([float]($x1 + $wob), [float]$y))
    }
    # Bottom edge (right to left)
    for ($x = $x1 - 8; $x -ge $x0 + 8; $x -= $step) {
        $wob = ($rng.NextDouble() - 0.5) * 4.5
        $pts.Add([System.Drawing.PointF]::new([float]$x, [float]($y1 + $wob)))
    }
    # Left edge (bottom to top)
    for ($y = $y1 - 8; $y -ge $y0 + 8; $y -= $step) {
        $wob = ($rng.NextDouble() - 0.5) * 4.5
        $pts.Add([System.Drawing.PointF]::new([float]($x0 + $wob), [float]$y))
    }

    # Subtle outer warm drop shadow beneath garland
    $shadowBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(46, 20, 8, 10))
    foreach ($p in $pts) {
        $r = 16.0 + $rng.NextDouble() * 5.0
        $g.FillEllipse($shadowBrush, [float]($p.X - $r + 2), [float]($p.Y - $r + 3), [float]($r * 2), [float]($r * 2))
    }
    $shadowBrush.Dispose()

    # Layer 1: Dark pine base puffs (hand-painted gouache fullness)
    $deepGreen = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 29, 76, 44))
    $midGreen = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 45, 107, 62))
    $lightGreen = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 76, 142, 86))
    $needlePenDark = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(220, 22, 60, 34), 2.2)
    $needlePenLight = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(190, 104, 168, 108), 1.8)
    $needlePenDark.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $needlePenDark.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $needlePenLight.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $needlePenLight.EndCap = [System.Drawing.Drawing2D.LineCap]::Round

    foreach ($p in $pts) {
        $rx = 12.5 + $rng.NextDouble() * 5.5
        $ry = 11.5 + $rng.NextDouble() * 5.5
        $ox = ($rng.NextDouble() - 0.5) * 6.0
        $oy = ($rng.NextDouble() - 0.5) * 6.0
        $g.FillEllipse($deepGreen, [float]($p.X + $ox - $rx), [float]($p.Y + $oy - $ry), [float]($rx * 2), [float]($ry * 2))
    }

    # Layer 2: Mid pine gouache dabs & brush needles
    foreach ($p in $pts) {
        $rx = 9.5 + $rng.NextDouble() * 4.5
        $ry = 8.5 + $rng.NextDouble() * 4.5
        $ox = ($rng.NextDouble() - 0.5) * 8.0
        $oy = ($rng.NextDouble() - 0.5) * 8.0
        $g.FillEllipse($midGreen, [float]($p.X + $ox - $rx), [float]($p.Y + $oy - $ry), [float]($rx * 2), [float]($ry * 2))

        # Hand-painted radiating sprig strokes
        for ($k = 0; $k -lt 3; $k++) {
            $ang = $rng.NextDouble() * [Math]::PI * 2.0
            $len = 10.0 + $rng.NextDouble() * 7.0
            $x2 = $p.X + [Math]::Cos($ang) * $len
            $y2 = $p.Y + [Math]::Sin($ang) * $len
            $g.DrawLine($needlePenDark, $p.X, $p.Y, [float]$x2, [float]$y2)
        }
    }

    # Layer 3: Lighter sage/pine crayon highlights
    for ($i = 0; $i -lt $pts.Count; $i += 2) {
        $p = $pts[$i]
        $rx = 6.0 + $rng.NextDouble() * 3.5
        $ry = 5.0 + $rng.NextDouble() * 3.0
        $ox = ($rng.NextDouble() - 0.5) * 7.0
        $oy = ($rng.NextDouble() - 0.5) * 7.0
        $g.FillEllipse($lightGreen, [float]($p.X + $ox - $rx), [float]($p.Y + $oy - $ry), [float]($rx * 2), [float]($ry * 2))

        $ang = $rng.NextDouble() * [Math]::PI * 2.0
        $len = 8.0 + $rng.NextDouble() * 5.0
        $g.DrawLine($needlePenLight, $p.X, $p.Y, [float]($p.X + [Math]::Cos($ang) * $len), [float]($p.Y + [Math]::Sin($ang) * $len))
    }

    $deepGreen.Dispose()
    $midGreen.Dispose()
    $lightGreen.Dispose()
    $needlePenDark.Dispose()
    $needlePenLight.Dispose()

    # Layer 4: Warm red berry clusters & tiny butter-gold fairy lights tucked around garland
    $berryDark = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 165, 32, 38))
    $berryBright = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 214, 62, 62))
    $berryHi = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(235, 255, 244, 232))
    $goldGlow = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(95, 252, 216, 118))
    $goldCore = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 248, 206, 98))

    for ($i = 3; $i -lt $pts.Count; $i += 8) {
        $p = $pts[$i]
        # Skip right behind bottom-center bow
        if ([Math]::Abs($p.X - 300) -lt 52 -and $p.Y -gt ($y1 - 24)) { continue }

        if (([int][Math]::Floor($i / 8)) % 2 -eq 0) {
            # Cozy berry trio
            $offsets = @( @(-4, -3), @(4, -1), @(0, 5) )
            foreach ($o in $offsets) {
                $bx = $p.X + $o[0]
                $by = $p.Y + $o[1]
                $g.FillEllipse($berryDark, [float]($bx - 5.4), [float]($by - 5.4), 10.8, 10.8)
                $g.FillEllipse($berryBright, [float]($bx - 4.6), [float]($by - 4.6), 9.2, 9.2)
                $g.FillEllipse($berryHi, [float]($bx - 2.3), [float]($by - 2.5), 3.1, 3.1)
            }
        } else {
            # Tiny warm glowing fairy light bulb
            $g.FillEllipse($goldGlow, [float]($p.X - 9.0), [float]($p.Y - 9.0), 18.0, 18.0)
            $g.FillEllipse($goldCore, [float]($p.X - 4.5), [float]($p.Y - 4.5), 9.0, 9.0)
            $g.FillEllipse($berryHi, [float]($p.X - 2.0), [float]($p.Y - 2.2), 3.0, 3.0)
        }
    }

    $berryDark.Dispose()
    $berryBright.Dispose()
    $berryHi.Dispose()
    $goldGlow.Dispose()
    $goldCore.Dispose()
}

$bmp = New-Object System.Drawing.Bitmap($W, $H, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

# 1. Deep Warm Cranberry Red Background (rich Korean 4-cut gouache paper feel)
$bgRect = New-Object System.Drawing.Rectangle(0, 0, $W, $H)
$bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    $bgRect,
    [System.Drawing.Color]::FromArgb(255, 146, 33, 39), # #922127 warm cranberry top
    [System.Drawing.Color]::FromArgb(255, 122, 23, 29), # #7A171D deep rich berry bottom
    90.0
)
$cb = New-Object System.Drawing.Drawing2D.ColorBlend
$cb.Colors = @(
    [System.Drawing.Color]::FromArgb(255, 148, 34, 40),
    [System.Drawing.Color]::FromArgb(255, 138, 28, 34),
    [System.Drawing.Color]::FromArgb(255, 126, 24, 30)
)
$cb.Positions = @(0.0, 0.52, 1.0)
$bgBrush.InterpolationColors = $cb
$g.FillRectangle($bgBrush, $bgRect)
$bgBrush.Dispose()

# Subtle gouache paper speckle & gentle tiny drifting cream snow dots on background
$rngBg = New-Object System.Random 771225
for ($i = 0; $i -lt 520; $i++) {
    $sx = [float]($rngBg.NextDouble() * $W)
    $sy = [float]($rngBg.NextDouble() * $H)
    $sr = [float](1.0 + $rngBg.NextDouble() * 2.0)
    $sa = $rngBg.Next(12, 34)
    $tone = if ($rngBg.Next(3) -eq 0) {
        [System.Drawing.Color]::FromArgb($sa, 255, 244, 224)
    } else {
        [System.Drawing.Color]::FromArgb($sa, 90, 12, 16)
    }
    $sb = New-Object System.Drawing.SolidBrush($tone)
    $g.FillEllipse($sb, $sx, $sy, $sr * 2, $sr * 2)
    $sb.Dispose()
}

# Soft snowy cream polka dots across header & footer & side margins
$snowBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(170, 255, 247, 232))
$goldDotBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(195, 244, 201, 93))

$headerSnowDots = @(
    @(38, 42, 3.2), @(92, 28, 2.2), @(176, 46, 2.8), @(268, 26, 2.4),
    @(346, 44, 2.1), @(432, 28, 3.0), @(512, 46, 2.4), @(564, 82, 2.8),
    @(26, 138, 2.5), @(118, 214, 3.0), @(212, 228, 2.2), @(318, 218, 2.6),
    @(428, 222, 3.0), @(502, 214, 2.2), @(570, 198, 2.5), @(72, 194, 2.0)
)
foreach ($d in $headerSnowDots) {
    $b = if ($d[2] -gt 2.7) { $goldDotBrush } else { $snowBrush }
    $g.FillEllipse($b, [float]($d[0] - $d[2]), [float]($d[1] - $d[2]), [float]($d[2] * 2), [float]($d[2] * 2))
}

$footerSnowDots = @(
    @(48, 3440, 3.0), @(86, 3498, 2.4), @(62, 3530, 2.2), @(136, 3428, 2.4),
    @(468, 3432, 2.6), @(518, 3496, 2.4), @(556, 3448, 3.0), @(538, 3528, 2.2),
    @(210, 3534, 2.0), @(392, 3534, 2.0)
)
foreach ($d in $footerSnowDots) {
    $b = if ($d[2] -gt 2.7) { $goldDotBrush } else { $snowBrush }
    $g.FillEllipse($b, [float]($d[0] - $d[2]), [float]($d[1] - $d[2]), [float]($d[2] * 2), [float]($d[2] * 2))
}

# Subtle cream snow speckles in gaps between slots
$gapSnowYs = @(1023, 1797, 2576)
foreach ($gy in $gapSnowYs) {
    for ($gx = 42; $gx -lt $W - 42; $gx += 56) {
        $ox = ($rngBg.NextDouble() - 0.5) * 20
        $oy = ($rngBg.NextDouble() - 0.5) * 5
        $gr = 2.0 + $rngBg.NextDouble() * 1.4
        $g.FillEllipse($snowBrush, [float]($gx + $ox - $gr), [float]($gy + $oy - $gr), [float]($gr * 2), [float]($gr * 2))
    }
}
$snowBrush.Dispose()
$goldDotBrush.Dispose()

# 2. Punch Transparent Cutouts for all 4 Photo Slots
$g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
$clearBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(0, 0, 0, 0))
foreach ($s in $slots) {
    $sp = Get-RoundedRectPath $s.X $s.Y $s.W $s.H $s.R
    $g.FillPath($clearBrush, $sp)
    $sp.Dispose()
}
$clearBrush.Dispose()
$g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceOver

# 3. Crisp Warm Cream Inner Trim Borders on Slots 1-3 (cozy matte photo-edge look)
$creamPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 255, 246, 230), 3.6)
$creamSoftPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(65, 30, 6, 8), 2.0)
for ($i = 0; $i -lt 3; $i++) {
    $s = $slots[$i]
    $shPath = Get-RoundedRectPath ($s.X - 1.5) ($s.Y - 1.5) ($s.W + 3.0) ($s.H + 3.0) ($s.R + 1.5)
    $g.DrawPath($creamSoftPen, $shPath)
    $shPath.Dispose()

    $bp = Get-RoundedRectPath $s.X $s.Y $s.W $s.H $s.R
    $g.DrawPath($creamPen, $bp)
    $bp.Dispose()
}
$creamPen.Dispose()
$creamSoftPen.Dispose()

# 4. Lush Hand-Painted Gouache Pine Garland Wrapping Slot 4!
Draw-PineGarlandBorder $g $slots[3].X $slots[3].Y $slots[3].W $slots[3].H

# 5. Header Title: "Merry Christmas" (cream-outlined green & red gouache lettering!)
Draw-StickerRotated $g "merry_christmas_title.png" 300 128 524 0.0 $false $true
Draw-StickerRotated $g "sparkle_1.png" 44 64 36 -10.0 $false $false
Draw-StickerRotated $g "sparkle_2.png" 552 60 34 8.0 $false $false
Draw-StickerRotated $g "sparkle_3.png" 494 202 30 -6.0 $false $false
Draw-StickerRotated $g "sparkle_3.png" 106 206 28 12.0 $false $false

# 6. Playful Light Peeking Mascots & Props on Corners/Side Edges (never blocking photo centers or clipping frame edges!)
# Slot 1: Candy cane tilted softly on top-right corner; cute waving Santa angel bear peeking at bottom-left edge
Draw-StickerRotated $g "candy_cane.png" 546 298 64 14.0 $false $true
Draw-StickerRotated $g "bear_santa.png" 82 954 142 -5.0 $false $true
Draw-StickerRotated $g "sparkle_2.png" 48 318 28 -12.0 $false $false

# Slot 2: Cute scarf reindeer peeking sweetly from right edge; happy gingerbread man peeking at bottom-left / gap 2-3
Draw-StickerRotated $g "reindeer.png" 520 1462 130 5.0 $false $true
Draw-StickerRotated $g "gingerbread.png" 74 1796 106 -11.0 $false $true
Draw-StickerRotated $g "sparkle_1.png" 52 1102 30 9.0 $false $false
Draw-StickerRotated $g "sparkle_3.png" 544 1126 26 -8.0 $false $false

# Slot 3: Cheerful snowman waving from right edge; mini Christmas tree + wrapped gifts nestled on top of Slot 4 garland ridge!
Draw-StickerRotated $g "snowman.png" 524 2138 120 7.0 $false $true
Draw-StickerRotated $g "sparkle_2.png" 52 1906 28 -10.0 $false $false
Draw-StickerRotated $g "tree.png" 84 2494 134 -3.0 $false $true
Draw-StickerRotated $g "gifts.png" 186 2556 106 4.0 $false $true

# Slot 4: Extra cozy sparkle near top-right corner of garland + puffy red velvet ribbon bow anchored at bottom-center!
Draw-StickerRotated $g "sparkle_1.png" 540 2666 32 10.0 $false $false
Draw-StickerRotated $g "bow.png" 300 3370 106 0.0 $false $true

# Footer framing sparkles flanking the clean open center where live real-time date ("DEC 23, 2026") is rendered!
Draw-StickerRotated $g "sparkle_2.png" 132 3474 28 -8.0 $false $false
Draw-StickerRotated $g "sparkle_3.png" 468 3474 28 8.0 $false $false

# Save transparent frame overlay PNG
$outPath = Join-Path $PSScriptRoot "assets\christmas_doodle_frame.png"
$bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png)

$g.Dispose()
$bmp.Dispose()

Write-Host "Successfully generated $outPath (${W}x${H})"
