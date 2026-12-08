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
