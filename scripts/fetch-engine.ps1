# Downloads the OpenSCAD WASM engine (2025.03.25, Manifold backend) and the fonts listed in fonts.json to .\engine
# Windows counterpart of fetch-engine.sh, for local testing only (engine\ is not in the Git repository).
# Requires Windows 10/11 (includes tar.exe) and PowerShell 7.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Set-Location (Split-Path -Parent $PSScriptRoot)

$Version = '2.4.0'
$GF = 'https://raw.githubusercontent.com/google/fonts/main'
$fonts = Get-Content fonts.json -Raw | ConvertFrom-Json

$tmp = Join-Path ([IO.Path]::GetTempPath()) ("scad-engine-" + [Guid]::NewGuid())
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
    Write-Host "Downloading openscad-playground $Version ..."
    $tgz = Join-Path $tmp 'pkg.tgz'
    Invoke-WebRequest -UseBasicParsing -Uri "https://registry.npmjs.org/openscad-playground/-/openscad-playground-$Version.tgz" -OutFile $tgz
    tar -xzf $tgz -C $tmp
    if ($LASTEXITCODE -ne 0) { throw 'tar could not extract the package.' }

    if (Test-Path engine) { Remove-Item engine -Recurse -Force }
    New-Item -ItemType Directory -Path 'engine/fonts' | Out-Null
    Copy-Item "$tmp/package/dist/wasm/openscad.js", "$tmp/package/dist/wasm/openscad.wasm" engine/
    Expand-Archive -Path "$tmp/package/dist/libraries/fonts.zip" -DestinationPath "$tmp/fonts" -Force
    Copy-Item "$tmp/fonts/fonts.conf" engine/fonts/
    Copy-Item "$tmp/fonts/LICENSE" engine/fonts/LICENSE-Liberation-Noto.txt

    Write-Host 'Downloading fonts ...'
    foreach ($f in $fonts) {
        foreach ($file in $f.styles.PSObject.Properties.Value) {
            if ($f.source -eq 'playground') { Copy-Item "$tmp/fonts/$file" "engine/fonts/$file" }
            else { Invoke-WebRequest -UseBasicParsing -Uri "$GF/$($f.source)/$file" -OutFile "engine/fonts/$file" }
        }
        if ($f.license) {
            $target = ($f.family -replace ' ', '') + '-' + $f.license
            Invoke-WebRequest -UseBasicParsing -Uri "$GF/$($f.source)/$($f.license)" -OutFile "engine/fonts/$target"
        }
    }

    # Font list for the worker
    $families = [ordered]@{}
    foreach ($f in $fonts) {
        $styles = [ordered]@{}
        foreach ($p in $f.styles.PSObject.Properties) { $styles[$p.Name] = $p.Value }
        $families[$f.family] = $styles
    }
    $list = [ordered]@{ base = @('fonts.conf', 'LiberationSans-Regular.ttf'); families = $families }
    $json = ConvertTo-Json -InputObject $list -Compress -Depth 5
    [IO.File]::WriteAllText((Join-Path (Get-Location) 'engine/fonts/list.json'), $json, (New-Object Text.UTF8Encoding $false))

    $size = (Get-ChildItem engine -Recurse -File | Measure-Object Length -Sum).Sum / 1MB
    Write-Host ("Engine ready: {0:N1} MB in .\engine" -f $size)
}
finally {
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
