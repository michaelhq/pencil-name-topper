# Holt die OpenSCAD-WASM-Engine (2025.03.25, Manifold-Backend) und die Schriften nach .\engine
# Windows-Gegenstueck zu fetch-engine.sh, nur fuer lokale Tests (engine\ ist nicht im Git-Repo).
# Benoetigt: Windows 10/11 (tar.exe ist enthalten), PowerShell 5.1 oder 7.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Set-Location (Split-Path -Parent $PSScriptRoot)

$Version = '2.4.0'
$Fonts = @('fonts.conf', 'LICENSE', 'AUTHORS',
    'LiberationSans-Regular.ttf', 'LiberationSans-Bold.ttf', 'LiberationSans-Italic.ttf', 'LiberationSans-BoldItalic.ttf',
    'NotoSans-Regular.ttf', 'NotoSans-Bold.ttf', 'NotoSans-Italic.ttf')
$ComicNeue = @('Regular', 'Bold', 'Italic', 'BoldItalic', 'Light', 'LightItalic')
$GF = 'https://raw.githubusercontent.com/google/fonts/main/ofl'

$tmp = Join-Path ([IO.Path]::GetTempPath()) ("scad-engine-" + [Guid]::NewGuid())
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
    Write-Host "Lade openscad-playground $Version ..."
    $tgz = Join-Path $tmp 'pkg.tgz'
    Invoke-WebRequest -UseBasicParsing -Uri "https://registry.npmjs.org/openscad-playground/-/openscad-playground-$Version.tgz" -OutFile $tgz
    tar -xzf $tgz -C $tmp
    if ($LASTEXITCODE -ne 0) { throw 'tar konnte das Paket nicht entpacken.' }

    if (Test-Path engine) { Remove-Item engine -Recurse -Force }
    New-Item -ItemType Directory -Path 'engine\fonts' | Out-Null
    Copy-Item "$tmp\package\dist\wasm\openscad.js", "$tmp\package\dist\wasm\openscad.wasm" engine\

    Expand-Archive -Path "$tmp\package\dist\libraries\fonts.zip" -DestinationPath "$tmp\fonts" -Force
    foreach ($f in $Fonts) { Copy-Item "$tmp\fonts\$f" engine\fonts\ }

    Write-Host 'Lade Comic Neue (Google Fonts) ...'
    foreach ($s in $ComicNeue) {
        Invoke-WebRequest -UseBasicParsing -Uri "$GF/comicneue/ComicNeue-$s.ttf" -OutFile "engine\fonts\ComicNeue-$s.ttf"
    }
    Invoke-WebRequest -UseBasicParsing -Uri "$GF/comicneue/OFL.txt" -OutFile 'engine\fonts\OFL-ComicNeue.txt'

    # Liste der Fonts fuer den Worker
    $list = @(Get-ChildItem engine\fonts -File | Where-Object { $_.Extension -in '.ttf', '.otf', '.conf' } |
        Sort-Object Name | ForEach-Object { $_.Name })
    $json = ConvertTo-Json -InputObject $list -Compress
    [IO.File]::WriteAllText((Join-Path (Get-Location) 'engine\fonts\list.json'), $json, (New-Object Text.UTF8Encoding $false))

    $size = (Get-ChildItem engine -Recurse -File | Measure-Object Length -Sum).Sum / 1MB
    Write-Host ("Engine bereit: {0:N1} MB in .\engine" -f $size)
}
finally {
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
