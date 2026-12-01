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
        $json = (@{ ok = $true; root = $RootNorm } | ConvertTo-Json -Compress)
        $buf = [System.Text.Encoding]::UTF8.GetBytes($json)
        $res.StatusCode = 200
        $res.ContentType = "application/json; charset=utf-8"
        $res.ContentLength64 = $buf.Length
        $res.OutputStream.Write($buf, 0, $buf.Length)
        $res.Close()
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
