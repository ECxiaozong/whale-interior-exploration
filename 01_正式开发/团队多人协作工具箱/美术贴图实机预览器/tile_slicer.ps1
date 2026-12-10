#Requires -Version 5.1
# 鲸魂曲美术贴图切割与预览热重载引擎（纯 Windows .NET System.Drawing 实现，零外部依赖）

Add-Type -AssemblyName System.Drawing

function Load-BitmapNoLock {
    param([Parameter(Mandatory=$true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "找不到图片文件：$Path"
    }
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    $ms = New-Object System.IO.MemoryStream(, $bytes)
    $raw = $null
    try {
        $raw = [System.Drawing.Bitmap]::FromStream($ms, $false, $true)
        $clone = New-Object System.Drawing.Bitmap($raw.Width, $raw.Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $g = [System.Drawing.Graphics]::FromImage($clone)
        try {
            $g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
            $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
            $g.DrawImage($raw, (New-Object System.Drawing.Rectangle(0, 0, $raw.Width, $raw.Height)))
        } finally {
            $g.Dispose()
        }
        return $clone
    } finally {
        if ($null -ne $raw) { $raw.Dispose() }
        $ms.Dispose()
    }
}

function Get-ActPresets {
    return @(
        [PSCustomObject]@{ Act = 1; ShaderId = 1; Bgm = "act1_mouth";   Label = "第一幕 · 深海口腔（原色无换色，推荐看本色）" },
        [PSCustomObject]@{ Act = 2; ShaderId = 2; Bgm = "act2_stomach"; Label = "第二幕 · 胃袋酸蚀（酸绿石色着色）" },
        [PSCustomObject]@{ Act = 3; ShaderId = 3; Bgm = "act3_lung";    Label = "第三幕 · 肺腔风流（冰蓝寒骨着色）" },
        [PSCustomObject]@{ Act = 4; ShaderId = 4; Bgm = "act4_heart";   Label = "第四幕 · 心脏脉动（绛红肌腔着色）" },
        [PSCustomObject]@{ Act = 5; ShaderId = 5; Bgm = "act5_brain";   Label = "第五幕 · 大脑镜面（紫靛幻梦着色）" },
        [PSCustomObject]@{ Act = 6; ShaderId = 8; Bgm = "act6_requiem"; Label = "第六幕 · 鲸魂海岸（暖金日出着色）" }
    )
}

function Get-CanonicalMask {
    param([int]$Mask)
    foreach ($k in @(1, 3, 5, 7)) {
        $b1 = 1 -shl ($k - 1)
        $b2 = 1 -shl (($k + 1) % 8)
        if (((($Mask -band $b1) -eq 0)) -or ((($Mask -band $b2) -eq 0))) {
            $Mask = $Mask -band (-bnot (1 -shl $k))
        }
    }
    return $Mask
}

function Get-TileLayout {
    $offsets = @(
        @(0, -1), @(1, -1), @(1, 0), @(1, 1),
        @(0, 1), @(-1, 1), @(-1, 0), @(-1, -1)
    )
    $nine = New-Object System.Collections.Generic.List[int]
    for ($y = 0; $y -lt 3; $y++) {
        for ($x = 0; $x -lt 3; $x++) {
            $m = 0
            for ($k = 0; $k -lt 8; $k++) {
                $nx = $x + $offsets[$k][0]
                $ny = $y + $offsets[$k][1]
                if ($nx -ge 0 -and $nx -lt 3 -and $ny -ge 0 -and $ny -lt 3) {
                    $m = $m -bor (1 -shl $k)
                }
            }
            $nine.Add((Get-CanonicalMask -Mask $m))
        }
    }
    $seen = New-Object 'System.Collections.Generic.HashSet[int]'
    foreach ($v in $nine) { [void]$seen.Add($v) }
    [void]$seen.Add(0)
    $rest = New-Object System.Collections.Generic.List[int]
    for ($raw = 0; $raw -lt 256; $raw++) {
        $cm = Get-CanonicalMask -Mask $raw
        if (-not $seen.Contains($cm)) {
            [void]$seen.Add($cm)
            $rest.Add($cm)
        }
    }
    $rest.Sort()
    $shapes = New-Object System.Collections.Generic.List[int]
    $shapes.AddRange($nine)
    $shapes.Add(0)
    $shapes.AddRange($rest)

    $places = New-Object System.Collections.Generic.List[object]
    $inNine = New-Object 'System.Collections.Generic.HashSet[string]'
    for ($y = 0; $y -lt 3; $y++) {
        for ($x = 0; $x -lt 3; $x++) {
            $places.Add(@($x, $y))
            [void]$inNine.Add("$x,$y")
        }
    }
    for ($y = 0; $y -lt 5; $y++) {
        for ($x = 0; $x -lt 10; $x++) {
            if (-not $inNine.Contains("$x,$y")) {
                $places.Add(@($x, $y))
            }
        }
    }
    return [PSCustomObject]@{ Shapes = $shapes; Places = $places }
}

function Copy-PixelRegion {
    param(
        [System.Drawing.Bitmap]$Dst,
        [System.Drawing.Bitmap]$Src,
        [int]$DstX, [int]$DstY,
        [int]$SrcX, [int]$SrcY,
        [int]$W, [int]$H
    )
    for ($dy = 0; $dy -lt $H; $dy++) {
        for ($dx = 0; $dx -lt $W; $dx++) {
            $Dst.SetPixel($DstX + $dx, $DstY + $dy, $Src.GetPixel($SrcX + $dx, $SrcY + $dy))
        }
    }
}

function Expand-Tile16To48 {
    param([System.Drawing.Bitmap]$Tile16)
    $bm = New-Object System.Drawing.Bitmap(48, 48, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    for ($gy = 0; $gy -lt 3; $gy++) {
        for ($gx = 0; $gx -lt 3; $gx++) {
            Copy-PixelRegion -Dst $bm -Src $Tile16 -DstX ($gx * 16) -DstY ($gy * 16) -SrcX 0 -SrcY 0 -W 16 -H 16
        }
    }
    return $bm
}

function Get-OuterEdgeColors {
    param([System.Drawing.Bitmap]$Bmp48)
    $c0 = $Bmp48.GetPixel(24, 0)
    $c1 = $Bmp48.GetPixel(24, 1)
    if ($c0.A -eq 0) {
        $alt = $Bmp48.GetPixel(1, 0)
        if ($alt.A -gt 0) { $c0 = $alt } else { $c0 = $c1 }
    }
    if ($c1.A -eq 0) { $c1 = $c0 }
    return @($c0, $c1)
}

function Write-47TileFrom48 {
    param(
        [System.Drawing.Bitmap]$Sheet,
        [int]$DstX, [int]$DstY,
        [System.Drawing.Bitmap]$Src48,
        [int]$Mask,
        [object[]]$EdgeCols
    )
    $quads = @(
        @(0, 0, 6, 0, 7),
        @(8, 0, 2, 0, 1),
        @(0, 8, 6, 4, 5),
        @(8, 8, 2, 4, 3)
    )
    $c0 = $EdgeCols[0]
    $c1 = $EdgeCols[1]
    foreach ($q in $quads) {
        $qx = $q[0]; $qy = $q[1]; $hBit = $q[2]; $vBit = $q[3]; $dBit = $q[4]
        $hasH = (($Mask -band (1 -shl $hBit)) -ne 0)
        $hasV = (($Mask -band (1 -shl $vBit)) -ne 0)
        $hasD = (($Mask -band (1 -shl $dBit)) -ne 0)
        $sx = if ($hasH) { 1 } elseif ($qx -eq 0) { 0 } else { 2 }
        $sy = if ($hasV) { 1 } elseif ($qy -eq 0) { 0 } else { 2 }
        Copy-PixelRegion -Dst $Sheet -Src $Src48 -DstX ($DstX + $qx) -DstY ($DstY + $qy) -SrcX ($sx * 16 + $qx) -SrcY ($sy * 16 + $qy) -W 8 -H 8
        if ($hasH -and $hasV -and (-not $hasD)) {
            $cx = if ($qx -eq 0) { 0 } else { 7 }
            $cy = if ($qy -eq 0) { 0 } else { 7 }
            $nx = if ($qx -eq 0) { 1 } else { 6 }
            $ny = if ($qy -eq 0) { 1 } else { 6 }
            $Sheet.SetPixel($DstX + $qx + $cx, $DstY + $qy + $cy, $c0)
            $Sheet.SetPixel($DstX + $qx + $nx, $DstY + $qy + $cy, $c1)
            $Sheet.SetPixel($DstX + $qx + $cx, $DstY + $qy + $ny, $c1)
        }
    }
}

function New-PreviewWallSheet {
    param(
        [Parameter(Mandatory=$true)][hashtable]$SlotPaths,
        [Parameter(Mandatory=$true)][string]$OfficialSheetPath,
        [Parameter(Mandatory=$true)][string]$OutSheetPath
    )
    $layout = Get-TileLayout
    $official = Load-BitmapNoLock -Path $OfficialSheetPath
    $sheet = New-Object System.Drawing.Bitmap(320, 160, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($sheet)
    try { $g.Clear([System.Drawing.Color]::Transparent) } finally { $g.Dispose() }

    $slots = @(
        @{ Key = "bone";   Panel = 0; Name = "骨质壁" },
        @{ Key = "flesh";  Panel = 1; Name = "软肉壁" },
        @{ Key = "smooth"; Panel = 2; Name = "光滑骨质壁" },
        @{ Key = "mucus";  Panel = 3; Name = "带粘液软肉壁" }
    )
    $warnings = New-Object System.Collections.Generic.List[string]
    try {
        foreach ($slot in $slots) {
            $pIdx = $slot.Panel
            $px0 = 10 * ($pIdx % 2)
            $py0 = 5 * ([int][Math]::Floor($pIdx / 2))
            $srcPath = $SlotPaths[$slot.Key]
            if ([string]::IsNullOrWhiteSpace($srcPath)) {
                Copy-PixelRegion -Dst $sheet -Src $official -DstX ($px0 * 16) -DstY ($py0 * 16) -SrcX ($px0 * 16) -SrcY ($py0 * 16) -W 160 -H 80
                continue
            }
            $bmp = Load-BitmapNoLock -Path $srcPath
            try {
                if ($bmp.Width -eq 160 -and $bmp.Height -eq 80) {
                    Copy-PixelRegion -Dst $sheet -Src $bmp -DstX ($px0 * 16) -DstY ($py0 * 16) -SrcX 0 -SrcY 0 -W 160 -H 80
                } elseif (($bmp.Width -eq 48 -and $bmp.Height -eq 48) -or ($bmp.Width -eq 16 -and $bmp.Height -eq 16)) {
                    $src48 = if ($bmp.Width -eq 16) { Expand-Tile16To48 -Tile16 $bmp } else { $bmp }
                    try {
                        $edgeCols = Get-OuterEdgeColors -Bmp48 $src48
                        for ($i = 0; $i -lt $layout.Shapes.Count; $i++) {
                            $place = $layout.Places[$i]
                            $dstX = ($px0 + $place[0]) * 16
                            $dstY = ($py0 + $place[1]) * 16
                            if ($i -lt 9) {
                                $sx = ($i % 3) * 16
                                $sy = ([int][Math]::Floor($i / 3)) * 16
                                Copy-PixelRegion -Dst $sheet -Src $src48 -DstX $dstX -DstY $dstY -SrcX $sx -SrcY $sy -W 16 -H 16
                            } else {
                                Write-47TileFrom48 -Sheet $sheet -DstX $dstX -DstY $dstY -Src48 $src48 -Mask $layout.Shapes[$i] -EdgeCols $edgeCols
                            }
                        }
                    } finally {
                        if (-not [object]::ReferenceEquals($src48, $bmp)) { $src48.Dispose() }
                    }
                } else {
                    throw "$($slot.Name)（$([System.IO.Path]::GetFileName($srcPath))）尺寸是 $($bmp.Width)x$($bmp.Height)。支持尺寸为：48x48（九宫格，推荐）、16x16（单格平铺）或 160x80（整套）。"
                }
            } finally {
                $bmp.Dispose()
            }
            # 保留每个面板右下角兼容槽（单向骨台/尖刺槽）
            Copy-PixelRegion -Dst $sheet -Src $official -DstX (($px0 + 7) * 16) -DstY (($py0 + 4) * 16) -SrcX (($px0 + 7) * 16) -SrcY (($py0 + 4) * 16) -W 48 -H 16
        }

        $outDir = [System.IO.Path]::GetDirectoryName($OutSheetPath)
        if (-not (Test-Path -LiteralPath $outDir)) {
            [void](New-Item -ItemType Directory -Path $outDir -Force)
        }
        $tmp = "$OutSheetPath.tmp.png"
        $sheet.Save($tmp, [System.Drawing.Imaging.ImageFormat]::Png)
        if (Test-Path -LiteralPath $OutSheetPath) {
            [System.IO.File]::Copy($tmp, $OutSheetPath, $true)
            Remove-Item -LiteralPath $tmp -Force
        } else {
            Move-Item -LiteralPath $tmp -Destination $OutSheetPath -Force
        }
        return [PSCustomObject]@{ Ok = $true; Warnings = $warnings }
    } finally {
        $official.Dispose()
        $sheet.Dispose()
    }
}

function Update-PreviewRoomTmj {
    param(
        [Parameter(Mandatory=$true)][string]$TmjPath,
        [int]$Act = 1,
        [int]$ShaderId = 1,
        [string]$BgmTrack = "act1_mouth"
    )
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $raw = [System.IO.File]::ReadAllText($TmjPath, $utf8NoBom)
    $doc = $raw | ConvertFrom-Json
    $rev = [DateTime]::UtcNow.ToString("yyyyMMddHHmmssfff")
    $map = @{ "act" = $Act; "shader_id" = $ShaderId; "bgm_track" = $BgmTrack; "preview_rev" = $rev }
    $props = New-Object System.Collections.Generic.List[object]
    $seen = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($p in $doc.properties) {
        if ($map.ContainsKey($p.name)) {
            $p.value = $map[$p.name]
            [void]$seen.Add($p.name)
        }
        $props.Add($p)
    }
    foreach ($k in $map.Keys) {
        if (-not $seen.Contains($k)) {
            $ptype = if ($map[$k] -is [int]) { "int" } else { "string" }
            $props.Add([PSCustomObject]@{ name = $k; type = $ptype; value = $map[$k] })
        }
    }
    $doc.properties = $props.ToArray()
    $json = $doc | ConvertTo-Json -Depth 32
    $tmp = "$TmjPath.tmp"
    [System.IO.File]::WriteAllText($tmp, $json + "`n", $utf8NoBom)
    [System.IO.File]::Copy($tmp, $TmjPath, $true)
    Remove-Item -LiteralPath $tmp -Force
}

