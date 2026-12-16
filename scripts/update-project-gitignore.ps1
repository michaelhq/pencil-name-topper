# Pencil Name Topper - create or update the project files
# Usage (PowerShell 7):
#   .\update-project-gitignore.ps1                      # default folder D:\DataGitHub\pencil-name-topper
#   .\update-project-gitignore.ps1 -Path D:\other\path
# Creates the folder if needed and writes all files (text: UTF-8 without BOM, LF). No Git commands; LICENSE and .git are not touched.
# Updates only .gitignore and scripts/push-changes.ps1
param(
    [string]$Path = 'D:\DataGitHub\pencil-name-topper'
)
$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding $false

if (-not (Test-Path $Path)) { New-Item -ItemType Directory -Path $Path -Force | Out-Null; Write-Host "Created folder: $Path" }
$Path = (Resolve-Path $Path).Path
Write-Host "Target folder: $Path"

function Get-FullPath([string]$Rel) {
    $full = Join-Path $Path ($Rel -replace '/', [IO.Path]::DirectorySeparatorChar)
    $dir = Split-Path -Parent $full
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $full
}
function Write-ProjectFile([string]$Rel, [string]$Content) {
    $text = ($Content -replace "`r`n", "`n") + "`n"
    [IO.File]::WriteAllText((Get-FullPath $Rel), $text, $utf8)
    Write-Host "  $Rel"
}
function Write-BinaryFile([string]$Rel, [string]$Base64) {
    [IO.File]::WriteAllBytes((Get-FullPath $Rel), [Convert]::FromBase64String(($Base64 -replace '\s', '')))
    Write-Host "  $Rel"
}

Write-ProjectFile '.gitignore' @'
engine/
_site/
# local helpers, not part of the repository (patterns without "/" match in every folder)
push-changes.ps1
update-project*.ps1
1-create-project*.ps1
2-publish-github*.ps1
'@

Write-ProjectFile 'scripts/push-changes.ps1' @'
# Commit all changes and push them to GitHub (main). GitHub Actions then rebuilds the page.
# Usage, from the project folder:
#   .\scripts\push-changes.ps1                       # asks for a commit message
#   .\scripts\push-changes.ps1 -Message "Fix hole"
param(
    [string]$Message
)
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

function Invoke-Native([string]$What, [scriptblock]$Cmd) {
    $ErrorActionPreference = 'Continue'
    & $Cmd
    if ($LASTEXITCODE -ne 0) { throw "Failed: $What (exit code $LASTEXITCODE)" }
}

$branch = "$(git rev-parse --abbrev-ref HEAD)".Trim()
if ($branch -ne 'main') { throw "Current branch is '$branch', expected 'main'." }

Invoke-Native 'git pull' { git pull --ff-only origin main }

# Local helpers (listed in .gitignore). If one is still tracked, remove it from the repository
# (the files on disk stay).
foreach ($helper in @('push-changes.ps1', 'update-project*.ps1', '1-create-project*.ps1', '2-publish-github*.ps1')) {
    foreach ($f in @(git ls-files -- $helper "*/$helper")) {
        Invoke-Native "untrack $f" { git rm --cached --quiet -- $f }
    }
}

$changes = @(git status --porcelain)
if ($changes.Count -eq 0) { Write-Host 'Nothing to commit.'; exit 0 }
Write-Host 'Changes:'
git status --short

if (-not $Message) { $Message = Read-Host 'Commit message' }
if (-not $Message) { throw 'A commit message is required.' }
$answer = Read-Host "Commit and push to origin/main? [y/N]"
if ($answer -notmatch '^(y|yes|j|ja)$') { Write-Host 'Cancelled, nothing changed.'; exit 0 }

Invoke-Native 'git add' { git add -A }
Invoke-Native 'git commit' { git commit -m $Message }
Invoke-Native 'git push' { git push origin main }
Write-Host 'Pushed. Watch the build with:  gh run watch'
'@

Write-Host ''
Write-Host 'Files written. Nothing has been committed or pushed.'
Write-Host "  cd `"$Path`""
Write-Host '  .\scripts\test-local.ps1      # test locally'
Write-Host '  .\scripts\push-changes.ps1    # publish, when you are ready'
