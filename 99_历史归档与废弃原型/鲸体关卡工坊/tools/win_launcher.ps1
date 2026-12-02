param(
  [string]$RootDir = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path,
  [switch]$ServerOnly,
  [int]$Port = 0
)

$ErrorActionPreference = "Stop"
$RootNorm = (Resolve-Path $RootDir).Path.TrimEnd("\")

function Test-WhaleServer([int]$p) {
  try {
    $res = Invoke-RestMethod -Uri "http://127.0.0.1:$p/__whaleforge_health" -TimeoutSec 1
    if ($res.ok -and ($res.root.TrimEnd("\") -ieq $RootNorm)) {
      return "same"
    }
    return "other"
  } catch {
    return "free"
  }
}

function Open-WhaleWindow([string]$url) {
  $candidates = @(
    "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
    "${env:ProgramFiles}\Microsoft\Edge\Application\msedge.exe",
    "${env:ProgramFiles}\Google\Chrome\Application\chrome.exe",
    "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
    "${env:LocalAppData}\Google\Chrome\Application\chrome.exe"
  )
  foreach ($exe in $candidates) {
    if ($exe -and (Test-Path $exe)) {
      Start-Process -FilePath $exe -ArgumentList "--app=$url", "--window-size=1360,860"
      return
    }
  }
  Start-Process $url
}

if ($ServerOnly) {
  $mime = @{
    ".html" = "text/html; charset=utf-8"
    ".htm"  = "text/html; charset=utf-8"
    ".js"   = "application/javascript; charset=utf-8"
    ".mjs"  = "application/javascript; charset=utf-8"
    ".css"  = "text/css; charset=utf-8"
    ".ogg" = "audio/ogg"
    ".webp" = "image/webp"
    ".json" = "application/json; charset=utf-8"
    ".png"  = "image/png"
    ".jpg"  = "image/jpeg"
    ".jpeg" = "image/jpeg"
    ".svg"  = "image/svg+xml"
    ".ico"  = "image/x-icon"
    ".txt"  = "text/plain; charset=utf-8"
    ".md"   = "text/markdown; charset=utf-8"
  }
  $listener = New-Object System.Net.HttpListener
  $listener.Prefixes.Add("http://127.0.0.1:$Port/")
  $listener.Start()
  try {
    while ($listener.IsListening) {
      $ctx = $listener.GetContext()
      $req = $ctx.Request
      $res = $ctx.Response
      $res.Headers["Cache-Control"] = "no-store, no-cache, must-revalidate"
      $relPath = [System.Uri]::UnescapeDataString($req.Url.AbsolutePath)
      if ($relPath -eq "/__whaleforge_health") {
        $isGit = $false
        $probe = $RootNorm
        for ($d = 0; $d -lt 3; $d++) {
          if (Test-Path (Join-Path $probe ".git")) { $isGit = $true; break }
          $parent = Split-Path $probe -Parent
          if ([string]::IsNullOrEmpty($parent) -or $parent -eq $probe) { break }
          $probe = $parent
        }
        $vInfo = @{ version = "1.1.0"; commitSha = "" }
        $vFile = Join-Path $RootNorm "version.json"
        if (Test-Path $vFile -PathType Leaf) {
          try { $vInfo = (Get-Content -Raw -Encoding UTF8 $vFile | ConvertFrom-Json) } catch {}
        }
        $json = (@{ ok = $true; root = $RootNorm; selfUpdate = (-not $isGit); isGitRepo = $isGit; versionInfo = $vInfo } | ConvertTo-Json -Compress -Depth 4)
        $buf = [System.Text.Encoding]::UTF8.GetBytes($json)
        $res.StatusCode = 200
        $res.ContentType = "application/json; charset=utf-8"
        $res.ContentLength64 = $buf.Length
        $res.OutputStream.Write($buf, 0, $buf.Length)
        $res.Close()
        continue
      }
      if ($relPath -eq "/__whaleforge_apply_update" -and $req.HttpMethod -eq "POST") {
        $sendJson = {
          param([int]$code, $obj)
          $txt = ($obj | ConvertTo-Json -Compress -Depth 4)
          $b = [System.Text.Encoding]::UTF8.GetBytes($txt)
          $res.StatusCode = $code
          $res.ContentType = "application/json; charset=utf-8"
          $res.ContentLength64 = $b.Length
          $res.OutputStream.Write($b, 0, $b.Length)
          $res.Close()
        }
        $isGit = $false
        $probe = $RootNorm
        for ($d = 0; $d -lt 3; $d++) {
          if (Test-Path (Join-Path $probe ".git")) { $isGit = $true; break }
          $parent = Split-Path $probe -Parent
          if ([string]::IsNullOrEmpty($parent) -or $parent -eq $probe) { break }
          $probe = $parent
        }
        if ($isGit) { & $sendJson 403 @{ ok = $false; error = "当前位于 Git 开发库内，请使用 git pull 更新" }; continue }
        try {
          $reader = New-Object System.IO.StreamReader($req.InputStream, [System.Text.Encoding]::UTF8)
          $body = ($reader.ReadToEnd() | ConvertFrom-Json)
          $allowedRoot = @("index.html", "styles.css", "manifest.json", "version.json")
          $allowedExts = @(".html", ".css", ".js", ".mjs", ".json", ".png", ".jpg", ".jpeg", ".svg")
          $staged = @()
          foreach ($item in $body.files) {
            $rel = [string]$item.path
            if ([string]::IsNullOrEmpty($rel) -or $rel.Contains("\") -or $rel.StartsWith("/") -or $rel.Contains("..")) {
              throw "路径不在热更新白名单内：$rel"
            }
            $isOk = ($allowedRoot -contains $rel -or $rel -ceq "assets/requiem/i18n_8lang.json")
            if ($rel.StartsWith("assets/requiem/audio/")) {
              $isOk = $rel -cmatch '^assets/requiem/audio/[a-z0-9_]+\.ogg$'
            } elseif ($rel.StartsWith("assets/requiem/pixel/")) {
              $isOk = $rel -cmatch '^assets/requiem/pixel/(?:[a-z0-9_]+\.png|pixel_manifest\.json)$'
            } elseif (-not $isOk -and ($rel.StartsWith("js/") -or $rel.StartsWith("assets/"))) {
              $extCheck = [System.IO.Path]::GetExtension($rel).ToLowerInvariant()
              if ($allowedExts -contains $extCheck) { $isOk = $true }
            }
            if (-not $isOk) { throw "路径不在热更新白名单内：$rel" }
            $target = [System.IO.Path]::GetFullPath((Join-Path $RootNorm ($rel.Replace("/", "\"))))
            if (-not $target.StartsWith($RootNorm + "\", [System.StringComparison]::OrdinalIgnoreCase)) {
              throw "非法写入路径：$rel"
            }
            $bytes = [System.Convert]::FromBase64String([string]$item.base64)
            $staged += ,@($target, $bytes)
          }
          foreach ($pair in $staged) {
            $dir = Split-Path $pair[0] -Parent
            if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            [System.IO.File]::WriteAllBytes($pair[0], $pair[1])
          }
          $vObj = @{ version = ([string]$body.version); commitSha = ([string]$body.commitSha); updatedAt = ([string]$body.updatedAt) }
          [System.IO.File]::WriteAllText((Join-Path $RootNorm "version.json"), ($vObj | ConvertTo-Json -Depth 3), [System.Text.Encoding]::UTF8)
          & $sendJson 200 @{ ok = $true; updatedCount = $staged.Count; versionInfo = $vObj }
        } catch {
          & $sendJson 403 @{ ok = $false; error = $_.Exception.Message }
        }
        continue
      }
      if ($relPath -eq "/" -or [string]::IsNullOrEmpty($relPath)) {
        $relPath = "/index.html"
      }
      $clean = $relPath.TrimStart("/").Replace("/", "\")
      $fullPath = [System.IO.Path]::GetFullPath((Join-Path $RootNorm $clean))
      if (-not $fullPath.StartsWith($RootNorm, [System.StringComparison]::OrdinalIgnoreCase) -or -not (Test-Path $fullPath -PathType Leaf)) {
        $res.StatusCode = 404
        $res.Close()
        continue
      }
      $ext = [System.IO.Path]::GetExtension($fullPath).ToLowerInvariant()
      $res.ContentType = if ($mime.ContainsKey($ext)) { $mime[$ext] } else { "application/octet-stream" }
      $bytes = [System.IO.File]::ReadAllBytes($fullPath)
      $res.StatusCode = 200
      $res.ContentLength64 = $bytes.Length
      $res.OutputStream.Write($bytes, 0, $bytes.Length)
      $res.Close()
    }
  } finally {
    $listener.Stop()
  }
  exit 0
}

$chosenPort = 0
for ($p = 4173; $p -le 4199; $p++) {
  $state = Test-WhaleServer $p
  if ($state -eq "same") {
    Open-WhaleWindow "http://127.0.0.1:$p/"
    exit 0
  }
  if ($state -eq "free" -and $chosenPort -eq 0) {
    $chosenPort = $p
  }
}

if ($chosenPort -eq 0) { $chosenPort = 4173 }

Start-Process -FilePath "powershell.exe" -WindowStyle Hidden -ArgumentList @(
  "-NoProfile", "-ExecutionPolicy", "Bypass",
  "-File", $PSCommandPath,
  "-RootDir", $RootNorm,
  "-ServerOnly", "-Port", "$chosenPort"
)

for ($i = 0; $i -lt 30; $i++) {
  Start-Sleep -Milliseconds 150
  if ((Test-WhaleServer $chosenPort) -eq "same") { break }
}

Open-WhaleWindow "http://127.0.0.1:$chosenPort/"
