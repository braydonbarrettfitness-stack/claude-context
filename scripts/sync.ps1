<#
Pulls latest and pushes any pending changes. Safe to run anytime.
#>
param([string]$RepoRoot = (Split-Path -Parent $PSScriptRoot))
$ErrorActionPreference = "Stop"
Set-Location $RepoRoot
git pull --quiet --rebase --autostash
$status = git status --porcelain
if ($status) {
  git add -A
  git commit -m "sync from $env:COMPUTERNAME at $(Get-Date -Format o)"
  git push
}
