# Copies CallMap's runtime files from this source folder to the live addon folder.
# Usage (from anywhere):  powershell -ExecutionPolicy Bypass -File tools\deploy.ps1
# Then /reload in game.

$ErrorActionPreference = 'Stop'
$src  = Split-Path -Parent $PSScriptRoot
$dest = Join-Path (Split-Path -Parent $src) 'AddOns\CallMap'

# /MIR keeps AddOns\CallMap an exact copy of the runtime files (removes files deleted here).
# Dev-only files and folders are excluded.
robocopy $src $dest /MIR /NJH /NJS /NP `
    /XD .git .github .vscode .idea tools tests dist art branding `
    /XF .gitignore .gitattributes .pkgmeta .luacheckrc CHANGELOG.md CURSEFORGE.md CLAUDE.md LICENSE *.swp Thumbs.db desktop.ini | Out-Host

# robocopy: exit codes below 8 mean success.
if ($LASTEXITCODE -ge 8) { throw "robocopy failed with exit code $LASTEXITCODE" }
$global:LASTEXITCODE = 0
Write-Host "Deployed CallMap to $dest"
