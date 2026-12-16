# Pencil Name Topper: fix the layout on phones in portrait orientation.
# Replaces only the block "@media (max-width: 760px) { ... }" in style.css; everything else stays unchanged.
#   .\update-project-pencil-topper.ps1                 # default folder D:\DataGitHub\pencil-name-topper
#   .\update-project-pencil-topper.ps1 -Path <folder>
param(
    [string]$Path = 'D:\DataGitHub\pencil-name-topper'
)
$ErrorActionPreference = 'Stop'

$file = Join-Path $Path 'style.css'
if (-not (Test-Path $file)) { throw "Not found: $file" }

$css = [System.IO.File]::ReadAllText($file)
$nl = if ($css.Contains("`r`n")) { "`r`n" } else { "`n" }

if ($css.Contains('order: -1; height: 50vh')) {
    Write-Host 'style.css is already up to date, nothing changed.'
    return
}

# The old block: narrow screens with column-reverse
$pattern = '@media \(max-width: 760px\) \{\s*body \{ flex-direction: column-reverse; \}[\s\S]*?\r?\n\}'
$found = [regex]::Matches($css, $pattern)
if ($found.Count -ne 1) { throw "Expected exactly one mobile block with column-reverse in style.css, found $($found.Count). Nothing changed." }

$new = @(
    '@media (max-width: 760px) {',
    '  /* Narrow screens: 3D view on top, settings below; the page scrolls as a whole',
    '     (column-reverse with a fixed body height pushed the top out of reach) */',
    '  html, body { height: auto; min-height: 100%; }',
    '  body { flex-direction: column; }',
    '  #resizer { display: none; }',
    '  #viewer { order: -1; height: 50vh; height: 50svh; flex: none; }',
    '  #panel { width: 100%; height: auto; overflow-y: visible; border-right: 0; border-top: 1px solid var(--border); }',
    '}'
) -join $nl

$css = $css.Substring(0, $found[0].Index) + $new + $css.Substring($found[0].Index + $found[0].Length)
[System.IO.File]::WriteAllText($file, $css, (New-Object System.Text.UTF8Encoding($false)))
Write-Host 'style.css updated: layout on phones in portrait orientation fixed.'
Write-Host 'Test locally, then push with the commit message: Fix layout on phones in portrait orientation'
