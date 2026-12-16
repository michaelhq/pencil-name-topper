# Pencil Name Topper - als oeffentliches GitHub-Repo veroeffentlichen und GitHub Pages einschalten
# Voraussetzungen: Git und GitHub CLI (gh) installiert, einmalig angemeldet mit:  gh auth login
# Aufruf (PowerShell):
#   powershell -ExecutionPolicy Bypass -File .\2-publish-github.ps1
param(
    [string]$Path = 'D:\DataGitHub\pencil-name-topper',
    [string]$RepoName = 'pencil-name-topper',
    [string]$Description = 'Parametrischer Name-Topper fuer Bleistifte - OpenSCAD im Browser, 3MF-Export fuer PrusaSlicer'
)
$ErrorActionPreference = 'Stop'

# Native Programme (git, gh) schreiben Meldungen auf stderr; massgebend ist nur der Exit-Code.
function Invoke-Native([string]$What, [scriptblock]$Cmd) {
    Write-Host "> $What"
    $ErrorActionPreference = 'Continue'
    & $Cmd
    if ($LASTEXITCODE -ne 0) { throw "Fehlgeschlagen: $What (Exit-Code $LASTEXITCODE)" }
}
function Test-Native([scriptblock]$Cmd) {
    $ErrorActionPreference = 'Continue'
    & $Cmd *> $null
    return ($LASTEXITCODE -eq 0)
}

# --- Voraussetzungen pruefen ---
foreach ($tool in 'git', 'gh') {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "$tool ist nicht installiert oder nicht im PATH." }
}
if (-not (Test-Native { gh auth status })) { throw 'GitHub CLI ist nicht angemeldet. Zuerst ausfuehren: gh auth login' }
if (-not (Test-Path (Join-Path $Path 'index.html'))) { throw "Keine Projektdateien in $Path. Zuerst 1-create-project.ps1 ausfuehren." }

Set-Location $Path
$owner = "$(gh api user --jq .login)".Trim()
if (-not $owner) { throw 'GitHub-Benutzername konnte nicht ermittelt werden.' }
Write-Host "GitHub-Benutzer: $owner"

# --- Lokales Repo und erster Commit ---
if (-not (Test-Path '.git')) {
    Invoke-Native 'git init' { git init -b main }
}
if (-not "$(git config user.name)")  { throw 'git user.name fehlt:  git config --global user.name "Dein Name"' }
if (-not "$(git config user.email)") { throw 'git user.email fehlt: git config --global user.email "du@example.com"' }

Invoke-Native 'git add' { git add -A }
if (-not (Test-Native { git diff --cached --quiet })) {
    Invoke-Native 'git commit' { git commit -m 'Pencil Name Topper: OpenSCAD-Generator fuer GitHub Pages' }
} else {
    Write-Host 'Keine neuen Aenderungen zum Committen.'
}

# --- Repo auf GitHub anlegen (ohne Push, damit Pages vor dem ersten Workflow-Lauf aktiv ist) ---
if (-not (Test-Native { gh repo view "$owner/$RepoName" })) {
    Invoke-Native "gh repo create $RepoName" {
        gh repo create $RepoName --public --source . --remote origin --description $Description
    }
} else {
    Write-Host "Repo $owner/$RepoName existiert bereits."
    if (-not (Test-Native { git remote get-url origin })) { Invoke-Native 'git remote add' { git remote add origin "https://github.com/$owner/$RepoName.git" } }
}

# --- GitHub Pages mit Quelle "GitHub Actions" einschalten ---
if (-not (Test-Native { gh api "repos/$owner/$RepoName/pages" })) {
    Invoke-Native 'GitHub Pages einschalten (build_type=workflow)' {
        gh api --method POST "repos/$owner/$RepoName/pages" -f build_type=workflow | Out-Null
    }
} else {
    Write-Host 'GitHub Pages ist bereits eingeschaltet; setze Quelle auf GitHub Actions.'
    Invoke-Native 'Pages-Quelle setzen' { gh api --method PUT "repos/$owner/$RepoName/pages" -f build_type=workflow | Out-Null }
}

# --- Push loest den Workflow aus ---
Invoke-Native 'git push' { git push -u origin main }

Write-Host ''
Write-Host "Repo:  https://github.com/$owner/$RepoName"
Write-Host "Seite: https://$($owner.ToLower()).github.io/$RepoName/   (nach 1-2 Minuten, sobald der Workflow fertig ist)"
Write-Host "Status des Workflows:  gh run watch --repo $owner/$RepoName"
