# Local test server for the generator (PowerShell 7, no Python needed).
# Usage, from the project folder:
#   .\scripts\test-local.ps1              # downloads the engine if missing or fonts.json changed, serves on http://localhost:8000
#   .\scripts\test-local.ps1 -Refresh     # downloads the engine again
#   .\scripts\test-local.ps1 -Port 8080 -NoBrowser
# Stop with Ctrl+C. Files are served without caching, so a browser reload shows your latest changes.
param(
    [int]$Port = 8000,
    [switch]$Refresh,
    [switch]$NoBrowser
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

# Download the engine if it is missing, if -Refresh is given or if fonts.json changed since the last download
$list = Join-Path $root 'engine/fonts/list.json'
$stale = -not (Test-Path (Join-Path $root 'engine/openscad.wasm')) -or -not (Test-Path $list) -or
    ((Get-Item (Join-Path $root 'fonts.json')).LastWriteTime -gt (Get-Item $list).LastWriteTime)
if ($Refresh -or $stale) {
    & (Join-Path $PSScriptRoot 'fetch-engine.ps1')
}

$mime = @{
    '.html' = 'text/html; charset=utf-8'; '.js' = 'text/javascript; charset=utf-8'; '.mjs' = 'text/javascript; charset=utf-8'
    '.css' = 'text/css; charset=utf-8'; '.json' = 'application/json'; '.wasm' = 'application/wasm'
    '.scad' = 'text/plain; charset=utf-8'; '.txt' = 'text/plain; charset=utf-8'; '.md' = 'text/plain; charset=utf-8'
    '.conf' = 'text/xml'; '.ttf' = 'font/ttf'; '.otf' = 'font/otf'; '.png' = 'image/png'; '.svg' = 'image/svg+xml'; '.ico' = 'image/x-icon'
}

$url = "http://localhost:$Port/"
$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add($url)
$listener.Start()
Write-Host "Serving $root"
Write-Host "Open $url  (stop with Ctrl+C)"
if (-not $NoBrowser -and $IsWindows) { Start-Process $url }

$rootFull = [IO.Path]::GetFullPath($root)
try {
    while ($listener.IsListening) {
        $task = $listener.GetContextAsync()
        while (-not $task.Wait(250)) { }          # short waits keep Ctrl+C responsive
        $ctx = $task.Result
        $req = $ctx.Request; $res = $ctx.Response
        try {
            $rel = [Uri]::UnescapeDataString($req.Url.AbsolutePath).TrimStart('/')
            if ($rel -eq '' -or $rel.EndsWith('/')) { $rel += 'index.html' }
            $file = [IO.Path]::GetFullPath((Join-Path $rootFull $rel))
            if (-not $file.StartsWith($rootFull) -or $rel -match '(^|/)\.git(/|$)' -or -not (Test-Path $file -PathType Leaf)) {
                $res.StatusCode = 404
                $bytes = [Text.Encoding]::UTF8.GetBytes('Not found')
            } else {
                $ext = [IO.Path]::GetExtension($file).ToLowerInvariant()
                $res.ContentType = $mime[$ext] ?? 'application/octet-stream'
                $bytes = [IO.File]::ReadAllBytes($file)
            }
            $res.Headers['Cache-Control'] = 'no-store'
            $res.ContentLength64 = $bytes.Length
            $res.OutputStream.Write($bytes, 0, $bytes.Length)
            Write-Host ("{0} {1} {2}" -f $res.StatusCode, $req.HttpMethod, $req.Url.AbsolutePath)
        } catch {
            Write-Warning $_
        } finally {
            $res.Close()
        }
    }
} finally {
    $listener.Stop()
    $listener.Close()
    Write-Host 'Server stopped.'
}
