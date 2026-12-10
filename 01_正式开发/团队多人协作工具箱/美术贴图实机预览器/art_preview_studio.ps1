#Requires -Version 5.1
<#
.SYNOPSIS
    鲸魂曲 · 美术墙面贴图实机预览器（Windows 零依赖版）
#>
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

. "$PSScriptRoot\tile_slicer.ps1"

$RepoRoot      = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\..\.."))
$GodotProject  = Join-Path $RepoRoot "01_正式开发\Godot4_LDtk实时热重载无字主工程"
$OfficialSheet = Join-Path $GodotProject "assets\environment\tilesets\wall_2x2_autotile_sheet.png"
$ShowcaseDir   = Join-Path $RepoRoot "01_正式开发\Tiled_鲸魂曲大世界关卡工程\示例\02_机制与知识锁展厅"
$ShowcaseWorld = Join-Path $ShowcaseDir "机制与知识锁展厅.world"
$RoomTmj       = Join-Path $ShowcaseDir "04_特殊机关与会议新创意\ART01_新48x48四种墙面贴图实机预览.tmj"
$PreviewDir    = Join-Path $ShowcaseDir "04_特殊机关与会议新创意\preview_assets"
$SourcesDir    = Join-Path $PreviewDir "sources"
$OutSheetPath  = Join-Path $PreviewDir "art_preview_48x48_wall_sheet.png"
$ShotOutDir    = Join-Path $PSScriptRoot "导出截图"
$GodotCfgFile  = Join-Path $PSScriptRoot ".local_godot_path.txt"

$SlotDefs = @(
    @{ Key = "bone";   Title = "1. 骨质壁（硬骨/脆岩）";  DefaultFile = "z2.png";   Hint = "48x48 或 16x16 PNG（如 z2.png）" },
    @{ Key = "smooth"; Title = "2. 光滑骨质壁（不碎）";    DefaultFile = "z3.png";   Hint = "48x48 或 16x16 PNG（如 z3.png）" },
    @{ Key = "flesh";  Title = "3. 软肉壁（可抓不弹）";    DefaultFile = "2223.png"; Hint = "48x48 或 16x16 PNG（如 2223.png）" },
    @{ Key = "mucus";  Title = "4. 带粘液软肉壁（打滑）";  DefaultFile = "2224.png"; Hint = "48x48 或 16x16 PNG（如 2224.png）" }
)

$script:SlotPaths  = @{ bone = ""; smooth = ""; flesh = ""; mucus = "" }
$script:SlotFinger = @{ bone = ""; smooth = ""; flesh = ""; mucus = "" }
$script:SlotUi     = @{}
$script:GodotProc  = $null

function Test-GodotExe {
    param([string]$ExePath)
    if ([string]::IsNullOrWhiteSpace($ExePath)) { return $false }
    if (-not (Test-Path -LiteralPath $ExePath -PathType Leaf)) { return $false }
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $ExePath
        $psi.Arguments = "--version"
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.CreateNoWindow = $true
        $p = [System.Diagnostics.Process]::Start($psi)
        $out = $p.StandardOutput.ReadToEnd()
        $p.WaitForExit(3000) | Out-Null
        return ($out -match "^4\.4\.1\.")
    } catch {
        return $false
    }
}

function Resolve-GodotPath {
    param([switch]$AllowPrompt)
    $candidates = New-Object System.Collections.Generic.List[string]
    if (Test-Path -LiteralPath $GodotCfgFile) {
        $saved = ([System.IO.File]::ReadAllText($GodotCfgFile)).Trim()
        if ($saved) { $candidates.Add($saved) }
    }
    if ($env:GODOT_BIN) { $candidates.Add($env:GODOT_BIN) }
    foreach ($name in @("Godot_v4.4.1-stable_win64.exe", "Godot_v4.4.1-stable_win64_console.exe", "godot.exe", "godot4.exe")) {
        $candidates.Add((Join-Path $GodotProject $name))
        $candidates.Add((Join-Path $RepoRoot $name))
        $cmd = Get-Command $name -ErrorAction SilentlyContinue
        if ($cmd) { $candidates.Add($cmd.Source) }
    }
    $searchDirs = @(
        [Environment]::GetFolderPath("Desktop"),
        (Join-Path $env:USERPROFILE "Downloads"),
        "C:\Program Files\Godot",
        "D:\Godot"
    )
    foreach ($dir in $searchDirs) {
        if ($dir -and (Test-Path -LiteralPath $dir)) {
            Get-ChildItem -LiteralPath $dir -Filter "*Godot*4.4.1*.exe" -Depth 2 -ErrorAction SilentlyContinue | ForEach-Object {
                $candidates.Add($_.FullName)
            }
        }
    }
    foreach ($c in $candidates) {
        if (Test-GodotExe -ExePath $c) {
            [System.IO.File]::WriteAllText($GodotCfgFile, $c, (New-Object System.Text.UTF8Encoding($false)))
            return $c
        }
    }
    if (-not $AllowPrompt) { return $null }
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = "首次使用请选择 Godot 4.4.1 可执行文件（只需选一次）"
    $dlg.Filter = "Godot 4.4.1 程序 (*.exe)|*.exe"
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        if (Test-GodotExe -ExePath $dlg.FileName) {
            [System.IO.File]::WriteAllText($GodotCfgFile, $dlg.FileName, (New-Object System.Text.UTF8Encoding($false)))
            return $dlg.FileName
        }
        [System.Windows.Forms.MessageBox]::Show("你选择的不是 Godot 4.4.1 标准版，请重新选择。", "版本不匹配", "OK", "Warning") | Out-Null
    }
    return $null
}

function Make-ScaledPreview {
    param([string]$PngPath)
    $src = Load-BitmapNoLock -Path $PngPath
    try {
        $dst = New-Object System.Drawing.Bitmap(96, 96, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $g = [System.Drawing.Graphics]::FromImage($dst)
        try {
            $g.Clear([System.Drawing.Color]::FromArgb(14, 22, 34))
            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
            $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
            $g.DrawImage($src, (New-Object System.Drawing.Rectangle(0, 0, 96, 96)))
        } finally {
            $g.Dispose()
        }
        return $dst
    } finally {
        $src.Dispose()
    }
}

function Get-FileStamp {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path)) { return "" }
    $fi = Get-Item -LiteralPath $Path
    return "$($fi.LastWriteTimeUtc.Ticks)|$($fi.Length)"
}

function Set-SlotImage {
    param([string]$Key, [string]$Path)
    $ui = $script:SlotUi[$Key]
    $old = $ui.Pic.Image
    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path)) {
        $script:SlotPaths[$Key] = ""
        $script:SlotFinger[$Key] = ""
        $ui.Pic.Image = $null
        $ui.Info.Text = "当前：项目默认贴图`r`n把 PNG 拖进左侧方框，或点选图"
        $ui.Info.ForeColor = [System.Drawing.Color]::FromArgb(156, 178, 198)
    } else {
        $bmp = Load-BitmapNoLock -Path $Path
        $w = $bmp.Width; $h = $bmp.Height
        $bmp.Dispose()
        $script:SlotPaths[$Key] = $Path
        $script:SlotFinger[$Key] = Get-FileStamp -Path $Path
        $ui.Pic.Image = Make-ScaledPreview -PngPath $Path
        $fname = [System.IO.Path]::GetFileName($Path)
        $ui.Info.Text = "已选：$fname ($w x $h)`r`n支持边画边保存自动刷新"
        $ui.Info.ForeColor = [System.Drawing.Color]::FromArgb(142, 234, 198)
    }
    if ($null -ne $old) { $old.Dispose() }
}

$script:Presets = Get-ActPresets
$script:StatusLabel = $null
$script:ActCombo = $null
$script:WatchCheck = $null

function Set-Status {
    param([string]$Text, [bool]$IsError = $false)
    if ($null -eq $script:StatusLabel) { return }
    $script:StatusLabel.Text = $Text
    $script:StatusLabel.ForeColor = if ($IsError) {
        [System.Drawing.Color]::FromArgb(255, 134, 134)
    } else {
        [System.Drawing.Color]::FromArgb(142, 224, 245)
    }
}

function Invoke-SyncPreview {
    param([string]$Reason = "手动刷新")
    try {
        $idx = [Math]::Max(0, $script:ActCombo.SelectedIndex)
        $preset = $script:Presets[$idx]
        $res = New-PreviewWallSheet -SlotPaths $script:SlotPaths -OfficialSheetPath $OfficialSheet -OutSheetPath $OutSheetPath
        Update-PreviewRoomTmj -TmjPath $RoomTmj -Act $preset.Act -ShaderId $preset.ShaderId -BgmTrack $preset.Bgm
        foreach ($k in @("bone", "smooth", "flesh", "mucus")) {
            $script:SlotFinger[$k] = Get-FileStamp -Path $script:SlotPaths[$k]
        }
        $now = (Get-Date).ToString("HH:mm:ss")
        Set-Status -Text "[$now] $Reason 成功！已在 [$($preset.Label)] 下同步到预览房 ART01（游戏窗口会自动热刷新）。" -IsError $false
        return $true
    } catch {
        Set-Status -Text "同步失败：$($_.Exception.Message)" -IsError $true
        return $false
    }
}

function Import-FolderAutoMatch {
    param([string]$Folder)
    $files = Get-ChildItem -LiteralPath $Folder -Filter "*.png" -File -ErrorAction SilentlyContinue
    if (-not $files) {
        Set-Status -Text "所选文件夹里没有找到 PNG 图片：$Folder" -IsError $true
        return
    }
    $rules = @(
        @{ Key = "bone";   Regex = "z2|骨质|硬骨|bone" },
        @{ Key = "smooth"; Regex = "z3|光滑|釉|smooth" },
        @{ Key = "mucus";  Regex = "2224|粘液|黏液|mucus" },
        @{ Key = "flesh";  Regex = "2223|软肉|柔肉|flesh" }
    )
    $matched = 0
    foreach ($r in $rules) {
        $hit = $files | Where-Object { $_.BaseName -match $r.Regex } | Select-Object -First 1
        if ($hit) {
            try {
                Set-SlotImage -Key $r.Key -Path $hit.FullName
                $matched++
            } catch {
                Set-Status -Text $_.Exception.Message -IsError $true
            }
        }
    }
    if ($matched -gt 0) {
        [void](Invoke-SyncPreview -Reason "一键导入 $matched 张图")
    } else {
        Set-Status -Text "未识别到 z2/z3/2223/2224 或 骨质/光滑/软肉/粘液 命名，请直接把图片拖到对应框里。" -IsError $true
    }
}

function Start-GodotPreview {
    if (-not (Invoke-SyncPreview -Reason "启动前同步")) { return }
    $godot = Resolve-GodotPath -AllowPrompt
    if (-not $godot) {
        Set-Status -Text "未找到 Godot 4.4.1 可执行文件，无法启动游戏预览。" -IsError $true
        return
    }
    if ($null -ne $script:GodotProc -and -not $script:GodotProc.HasExited) {
        Set-Status -Text "游戏预览窗口已在运行中！直接修改图片或切换氛围即可在游戏里秒看变化。" -IsError $false
        return
    }
    $importedDir = Join-Path $GodotProject ".godot\imported"
    if (-not (Test-Path -LiteralPath $importedDir)) {
        Set-Status -Text "首次运行正在导入引擎资源（仅这一次，约几秒）..." -IsError $false
        $script:Form.Refresh()
        $imp = Start-Process -FilePath $godot -ArgumentList @("--headless", "--path", "`"$GodotProject`"", "--import") -Wait -PassThru -WindowStyle Hidden
        if ($imp.ExitCode -ne 0) {
            Set-Status -Text "引擎首次资源导入失败，请确认 Godot 4.4.1 完整解压。" -IsError $true
            return
        }
    }
    $sessionDir = Join-Path $env:TEMP ("whale-art-preview-" + [Guid]::NewGuid().ToString("N").Substring(0, 8))
    [void](New-Item -ItemType Directory -Path $sessionDir -Force)
    $worldArg = $ShowcaseWorld -replace "\\", "/"
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $godot
    $psi.Arguments = "--path `"$GodotProject`" -- `"--world-path=$worldArg`" --start-room=ART01"
    $psi.UseShellExecute = $false
    $psi.EnvironmentVariables["APPDATA"] = $sessionDir
    $script:GodotProc = [System.Diagnostics.Process]::Start($psi)
    Set-Status -Text "已启动游戏并直达 ART01 预览房！现在你可以边改图保存，游戏画面会实时刷新。" -IsError $false
}

function Export-GalleryShots {
    if (-not (Invoke-SyncPreview -Reason "截图前同步")) { return }
    $godot = Resolve-GodotPath -AllowPrompt
    if (-not $godot) { return }
    [void](New-Item -ItemType Directory -Path $ShotOutDir -Force)
    $worldArg = $ShowcaseWorld -replace "\\", "/"
    $crt0 = (Join-Path $ShotOutDir "无CRT原图") -replace "\\", "/"
    $crt1 = (Join-Path $ShotOutDir "柔和CRT实机") -replace "\\", "/"
    Set-Status -Text "正在后台渲染两张高清实机截图（无 CRT + 柔和 CRT），请稍候 3~5 秒..." -IsError $false
    $script:Form.Refresh()
    $p0 = Start-Process -FilePath $godot -ArgumentList @("--path", "`"$GodotProject`"", "--script", "res://scripts/capture_formal_gallery.gd", "--", "--world", "`"$worldArg`"", "--rooms", "ART01", "--crt", "0", "--out", "`"$crt0`"") -Wait -PassThru -WindowStyle Hidden
    $p1 = Start-Process -FilePath $godot -ArgumentList @("--path", "`"$GodotProject`"", "--script", "res://scripts/capture_formal_gallery.gd", "--", "--world", "`"$worldArg`"", "--rooms", "ART01", "--crt", "1", "--out", "`"$crt1`"") -Wait -PassThru -WindowStyle Hidden
    if ($p0.ExitCode -eq 0 -and $p1.ExitCode -eq 0) {
        Set-Status -Text "截图导出成功！已自动打开截图目录：$ShotOutDir" -IsError $false
        Start-Process explorer.exe "`"$ShotOutDir`""
    } else {
        Set-Status -Text "导出截图失败（退出码 $($p0.ExitCode) / $($p1.ExitCode)）。" -IsError $true
    }
}

# ---------------- 构建原生桌面窗体 ----------------
$bgMain = [System.Drawing.Color]::FromArgb(18, 26, 38)
$bgCard = [System.Drawing.Color]::FromArgb(26, 37, 54)
$fgText = [System.Drawing.Color]::FromArgb(236, 244, 252)
$btnBg  = [System.Drawing.Color]::FromArgb(44, 65, 92)
$btnPrimary = [System.Drawing.Color]::FromArgb(35, 126, 152)

$form = New-Object System.Windows.Forms.Form
$form.Text = "鲸魂曲 · 美术墙面贴图实机预览器（安全独立预览房，绝不修改正式资产）"
$form.ClientSize = New-Object System.Drawing.Size(830, 620)
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedSingle
$form.MaximizeBox = $false
$form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
$form.BackColor = $bgMain
$form.ForeColor = $fgText
$form.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 9.5)
$script:Form = $form

$titleLbl = New-Object System.Windows.Forms.Label
$titleLbl.Text = "把画好的 PNG（推荐 48x48 九宫格，也支持 16x16 或 160x80）直接拖进下面四个方框，点「启动游戏看效果」即可实机体验"
$titleLbl.Location = New-Object System.Drawing.Point(20, 14)
$titleLbl.Size = New-Object System.Drawing.Size(790, 24)
$titleLbl.ForeColor = [System.Drawing.Color]::FromArgb(185, 212, 232)
$form.Controls.Add($titleLbl)

# 顶部快捷工具栏
$btnImportDir = New-Object System.Windows.Forms.Button
$btnImportDir.Text = "一键导入文件夹"
$btnImportDir.Location = New-Object System.Drawing.Point(20, 46)
$btnImportDir.Size = New-Object System.Drawing.Size(140, 32)
$btnImportDir.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnImportDir.BackColor = $btnBg
$btnImportDir.Add_Click({
    $fbd = New-Object System.Windows.Forms.FolderBrowserDialog
    $fbd.Description = "选择放有 z2/z3/2223/2224（或骨质/光滑/软肉/粘液）PNG 的文件夹"
    if ($fbd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        Import-FolderAutoMatch -Folder $fbd.SelectedPath
    }
})
$form.Controls.Add($btnImportDir)

$actLbl = New-Object System.Windows.Forms.Label
$actLbl.Text = "预览氛围："
$actLbl.Location = New-Object System.Drawing.Point(175, 53)
$actLbl.Size = New-Object System.Drawing.Size(74, 22)
$form.Controls.Add($actLbl)

$actCombo = New-Object System.Windows.Forms.ComboBox
$actCombo.Location = New-Object System.Drawing.Point(250, 49)
$actCombo.Size = New-Object System.Drawing.Size(315, 28)
$actCombo.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
$actCombo.BackColor = $bgCard
$actCombo.ForeColor = $fgText
foreach ($p in $script:Presets) { [void]$actCombo.Items.Add($p.Label) }
$actCombo.SelectedIndex = 0
$actCombo.Add_SelectedIndexChanged({ [void](Invoke-SyncPreview -Reason "切换幕氛围") })
$script:ActCombo = $actCombo
$form.Controls.Add($actCombo)

$watchChk = New-Object System.Windows.Forms.CheckBox
$watchChk.Text = "监听原图保存自动刷新"
$watchChk.Location = New-Object System.Drawing.Point(582, 51)
$watchChk.Size = New-Object System.Drawing.Size(225, 24)
$watchChk.Checked = $true
$script:WatchCheck = $watchChk
$form.Controls.Add($watchChk)

# 4 个 2x2 材质卡片
for ($i = 0; $i -lt $SlotDefs.Count; $i++) {
    $def = $SlotDefs[$i]
    $col = $i % 2
    $row = [int][Math]::Floor($i / 2)
    $cx = 20 + $col * 400
    $cy = 92 + $row * 195

    $panel = New-Object System.Windows.Forms.Panel
    $panel.Location = New-Object System.Drawing.Point($cx, $cy)
    $panel.Size = New-Object System.Drawing.Size(386, 180)
    $panel.BackColor = $bgCard
    $panel.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $form.Controls.Add($panel)

    $cardTitle = New-Object System.Windows.Forms.Label
    $cardTitle.Text = $def.Title
    $cardTitle.Location = New-Object System.Drawing.Point(12, 10)
    $cardTitle.Size = New-Object System.Drawing.Size(360, 22)
    $cardTitle.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 10.5, [System.Drawing.FontStyle]::Bold)
    $panel.Controls.Add($cardTitle)

    $pic = New-Object System.Windows.Forms.PictureBox
    $pic.Location = New-Object System.Drawing.Point(14, 42)
    $pic.Size = New-Object System.Drawing.Size(96, 96)
    $pic.BackColor = [System.Drawing.Color]::FromArgb(14, 22, 34)
    $pic.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $pic.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
    $pic.AllowDrop = $true
    $pic.Tag = $def.Key
    $pic.Add_DragEnter({
        param($s, $e)
        if ($e.Data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) {
            $e.Effect = [System.Windows.Forms.DragDropEffects]::Copy
        }
    })
    $pic.Add_DragDrop({
        param($s, $e)
        $files = $e.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop)
        if ($files -and $files.Length -gt 0) {
            $f = $files[0]
            if ([System.IO.Path]::GetExtension($f).ToLowerInvariant() -ne ".png") {
                Set-Status -Text "只支持拖入 PNG 格式图片：$f" -IsError $true
                return
            }
            try {
                Set-SlotImage -Key $s.Tag -Path $f
                [void](Invoke-SyncPreview -Reason "拖入换图")
            } catch {
                Set-Status -Text "读图失败：$($_.Exception.Message)" -IsError $true
            }
        }
    })
    $panel.Controls.Add($pic)

    $info = New-Object System.Windows.Forms.Label
    $info.Text = "当前：项目默认贴图`r`n把 PNG 拖进左侧方框，或点选图"
    $info.Location = New-Object System.Drawing.Point(122, 42)
    $info.Size = New-Object System.Drawing.Size(250, 56)
    $info.ForeColor = [System.Drawing.Color]::FromArgb(156, 178, 198)
    $panel.Controls.Add($info)

    $hintLbl = New-Object System.Windows.Forms.Label
    $hintLbl.Text = $def.Hint
    $hintLbl.Location = New-Object System.Drawing.Point(122, 100)
    $hintLbl.Size = New-Object System.Drawing.Size(250, 20)
    $hintLbl.ForeColor = [System.Drawing.Color]::FromArgb(128, 148, 168)
    $panel.Controls.Add($hintLbl)

    $btnPick = New-Object System.Windows.Forms.Button
    $btnPick.Text = "选择 PNG..."
    $btnPick.Location = New-Object System.Drawing.Point(122, 130)
    $btnPick.Size = New-Object System.Drawing.Size(118, 32)
    $btnPick.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $btnPick.BackColor = $btnBg
    $btnPick.Tag = $def.Key
    $btnPick.Add_Click({
        param($s, $e)
        $ofd = New-Object System.Windows.Forms.OpenFileDialog
        $ofd.Title = "选择墙面贴图 PNG"
        $ofd.Filter = "PNG 图片 (*.png)|*.png"
        if ($ofd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            try {
                Set-SlotImage -Key $s.Tag -Path $ofd.FileName
                [void](Invoke-SyncPreview -Reason "选图更新")
            } catch {
                Set-Status -Text "读图失败：$($_.Exception.Message)" -IsError $true
            }
        }
    })
    $panel.Controls.Add($btnPick)

    $btnClear = New-Object System.Windows.Forms.Button
    $btnClear.Text = "恢复默认"
    $btnClear.Location = New-Object System.Drawing.Point(250, 130)
    $btnClear.Size = New-Object System.Drawing.Size(118, 32)
    $btnClear.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $btnClear.BackColor = [System.Drawing.Color]::FromArgb(52, 58, 72)
    $btnClear.Tag = $def.Key
    $btnClear.Add_Click({
        param($s, $e)
        Set-SlotImage -Key $s.Tag -Path ""
        [void](Invoke-SyncPreview -Reason "恢复单槽默认")
    })
    $panel.Controls.Add($btnClear)

    $script:SlotUi[$def.Key] = @{ Pic = $pic; Info = $info }
}

# 底部操作区与状态栏
$btnPlay = New-Object System.Windows.Forms.Button
$btnPlay.Text = "启动游戏看效果 (直达 ART01)"
$btnPlay.Location = New-Object System.Drawing.Point(20, 494)
$btnPlay.Size = New-Object System.Drawing.Size(250, 44)
$btnPlay.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnPlay.BackColor = $btnPrimary
$btnPlay.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 10.5, [System.Drawing.FontStyle]::Bold)
$btnPlay.Add_Click({ Start-GodotPreview })
$form.Controls.Add($btnPlay)

$btnSync = New-Object System.Windows.Forms.Button
$btnSync.Text = "立即刷新画面"
$btnSync.Location = New-Object System.Drawing.Point(284, 494)
$btnSync.Size = New-Object System.Drawing.Size(150, 44)
$btnSync.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnSync.BackColor = $btnBg
$btnSync.Add_Click({ [void](Invoke-SyncPreview -Reason "手动刷新") })
$form.Controls.Add($btnSync)

$btnShot = New-Object System.Windows.Forms.Button
$btnShot.Text = "导出实机截图"
$btnShot.Location = New-Object System.Drawing.Point(448, 494)
$btnShot.Size = New-Object System.Drawing.Size(165, 44)
$btnShot.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnShot.BackColor = $btnBg
$btnShot.Add_Click({ Export-GalleryShots })
$form.Controls.Add($btnShot)

$btnResetAll = New-Object System.Windows.Forms.Button
$btnResetAll.Text = "全部恢复默认"
$btnResetAll.Location = New-Object System.Drawing.Point(627, 494)
$btnResetAll.Size = New-Object System.Drawing.Size(179, 44)
$btnResetAll.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnResetAll.BackColor = [System.Drawing.Color]::FromArgb(72, 54, 62)
$btnResetAll.Add_Click({
    foreach ($def in $SlotDefs) { Set-SlotImage -Key $def.Key -Path "" }
    [void](Invoke-SyncPreview -Reason "全部恢复默认")
})
$form.Controls.Add($btnResetAll)

$statusLbl = New-Object System.Windows.Forms.Label
$statusLbl.Location = New-Object System.Drawing.Point(20, 552)
$statusLbl.Size = New-Object System.Drawing.Size(786, 52)
$statusLbl.Text = "准备就绪：把 PNG 拖进上方方框，或直接点「启动游戏看效果」。"
$statusLbl.ForeColor = [System.Drawing.Color]::FromArgb(142, 224, 245)
$script:StatusLabel = $statusLbl
$form.Controls.Add($statusLbl)

# 加载上次预览原图（若 sources 目录已有图）
foreach ($def in $SlotDefs) {
    $candidate = Join-Path $SourcesDir $def.DefaultFile
    if (Test-Path -LiteralPath $candidate) {
        try { Set-SlotImage -Key $def.Key -Path $candidate } catch { }
    }
}

# 定时监听原图保存并自动刷新
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 700
$timer.Add_Tick({
    if (-not $script:WatchCheck.Checked) { return }
    $changed = $false
    foreach ($def in $SlotDefs) {
        $p = $script:SlotPaths[$def.Key]
        if ([string]::IsNullOrWhiteSpace($p)) { continue }
        $stamp = Get-FileStamp -Path $p
        if ($stamp -ne "" -and $stamp -ne $script:SlotFinger[$def.Key]) {
            try {
                Set-SlotImage -Key $def.Key -Path $p
                $changed = $true
            } catch {
                # 画图软件正在写入瞬间允许下一拍重试
            }
        }
    }
    if ($changed) {
        [void](Invoke-SyncPreview -Reason "检测到原图保存自动刷新")
    }
})
$timer.Start()

$form.Add_FormClosed({ $timer.Stop(); $timer.Dispose() })
[void]$form.ShowDialog()


