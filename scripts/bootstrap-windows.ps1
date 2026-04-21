<#
.SYNOPSIS
  First-run bootstrap for claude-context on Windows.

.DESCRIPTION
  Links the repo's files into ~\.claude\ so Claude Code and Cowork pick them up
  automatically. Installs a SessionStart hook that does a git pull on every new
  session. Backs up anything it would overwrite.

.NOTES
  Run from inside the cloned repo root:
    powershell -ExecutionPolicy Bypass -File scripts\bootstrap-windows.ps1

  Symlinks on Windows require Developer Mode OR running as admin.
  If neither is available, the script falls back to directory junctions for
  folders and copies for files. File copies do not auto-sync edits back to the
  repo - you would need to re-run this script or manually copy changes.
#>

param(
  [string]$RepoRoot = (Split-Path -Parent $PSScriptRoot),
  [string]$ClaudeHome = (Join-Path $env:USERPROFILE ".claude")
)

$ErrorActionPreference = "Stop"

function Write-Step($msg) { Write-Host "==> $msg" -ForegroundColor Cyan }
function Write-Ok($msg)   { Write-Host "    $msg" -ForegroundColor Green }
function Write-Warn($msg) { Write-Host "    $msg" -ForegroundColor Yellow }

Write-Step "Bootstrapping claude-context on Windows"
Write-Host "    Repo: $RepoRoot"
Write-Host "    Target: $ClaudeHome"

# Ensure ~/.claude exists
if (-not (Test-Path $ClaudeHome)) {
  New-Item -ItemType Directory -Path $ClaudeHome | Out-Null
  Write-Ok "Created $ClaudeHome"
}

# Backup dir
$BackupDir = Join-Path $ClaudeHome ("_backup_" + (Get-Date -Format "yyyy-MM-dd_HHmmss"))

function Backup-IfExists($path) {
  if (Test-Path $path) {
    if (-not (Test-Path $BackupDir)) { New-Item -ItemType Directory -Path $BackupDir | Out-Null }
    $leaf = Split-Path $path -Leaf
    Move-Item -Path $path -Destination (Join-Path $BackupDir $leaf) -Force
    Write-Warn "Backed up existing $leaf to $BackupDir"
  }
}

function Link-Item($source, $target, [switch]$IsDirectory) {
  if (-not (Test-Path $source)) {
    Write-Warn "Source missing, skipping: $source"
    return
  }
  Backup-IfExists $target
  try {
    if ($IsDirectory) {
      New-Item -ItemType SymbolicLink -Path $target -Target $source -ErrorAction Stop | Out-Null
      Write-Ok "Linked (symlink) $target -> $source"
    } else {
      New-Item -ItemType SymbolicLink -Path $target -Target $source -ErrorAction Stop | Out-Null
      Write-Ok "Linked (symlink) $target -> $source"
    }
  } catch {
    if ($IsDirectory) {
      # Fallback: directory junction (no admin required)
      cmd /c mklink /J "$target" "$source" | Out-Null
      Write-Ok "Linked (junction) $target -> $source"
    } else {
      # Fallback: copy the file (no auto-sync)
      Copy-Item -Path $source -Destination $target -Force
      Write-Warn "Copied (not symlinked) $target <- $source. Edits will not sync back without re-running bootstrap."
    }
  }
}

Write-Step "Linking global files"
Link-Item (Join-Path $RepoRoot "global\CLAUDE.md")  (Join-Path $ClaudeHome "CLAUDE.md")
Link-Item (Join-Path $RepoRoot "global\MEMORY.md")  (Join-Path $ClaudeHome "MEMORY.md")
Link-Item (Join-Path $RepoRoot "global\memory")    (Join-Path $ClaudeHome "memory")    -IsDirectory
Link-Item (Join-Path $RepoRoot "global\skills")    (Join-Path $ClaudeHome "skills")    -IsDirectory
Link-Item (Join-Path $RepoRoot "global\commands")  (Join-Path $ClaudeHome "commands")  -IsDirectory

Write-Step "Installing SessionStart auto-pull hook"
$SettingsPath = Join-Path $ClaudeHome "settings.json"
$HookCommand = "cd `"$RepoRoot`" && git pull --quiet"

if (Test-Path $SettingsPath) {
  try {
    $settings = Get-Content $SettingsPath -Raw | ConvertFrom-Json -Depth 20
  } catch {
    Write-Warn "Existing settings.json is not valid JSON. Backing up and starting fresh."
    Backup-IfExists $SettingsPath
    $settings = [pscustomobject]@{}
  }
} else {
  $settings = [pscustomobject]@{}
}

if (-not $settings.PSObject.Properties.Name -contains "hooks") {
  $settings | Add-Member -NotePropertyName "hooks" -NotePropertyValue ([pscustomobject]@{}) -Force
}
if (-not $settings.hooks.PSObject.Properties.Name -contains "SessionStart") {
  $settings.hooks | Add-Member -NotePropertyName "SessionStart" -NotePropertyValue @() -Force
}

$alreadyInstalled = $false
foreach ($entry in $settings.hooks.SessionStart) {
  if ($entry.hooks) {
    foreach ($h in $entry.hooks) {
      if ($h.command -and $h.command -like "*claude-context*git pull*") { $alreadyInstalled = $true }
    }
  }
}

if (-not $alreadyInstalled) {
  $newHook = [pscustomobject]@{
    hooks = @(
      [pscustomobject]@{ type = "command"; command = $HookCommand }
    )
  }
  $settings.hooks.SessionStart += $newHook
  $settings | ConvertTo-Json -Depth 20 | Set-Content -Path $SettingsPath -Encoding UTF8
  Write-Ok "Added SessionStart hook -> $HookCommand"
} else {
  Write-Ok "SessionStart hook already installed"
}

Write-Step "Installing gitleaks pre-commit hook"
$HookSrc  = Join-Path $RepoRoot "scripts\pre-commit"
$HooksDir = Join-Path $RepoRoot ".git\hooks"
$HookDst  = Join-Path $HooksDir "pre-commit"
if (Test-Path $HookSrc) {
  if (-not (Test-Path $HooksDir)) { New-Item -ItemType Directory -Path $HooksDir | Out-Null }
  Copy-Item -Path $HookSrc -Destination $HookDst -Force
  Write-Ok "Pre-commit hook installed -> $HookDst"
} else {
  Write-Warn "scripts\pre-commit not found, skipping hook installation"
}

Write-Step "Done"
Write-Host ""
Write-Host "Next: open Claude Code or Cowork. CLAUDE.md and memory/ should load automatically." -ForegroundColor Green
Write-Host "To confirm the symlinks: " -NoNewline; Write-Host "Get-Item $ClaudeHome\CLAUDE.md | Select-Object LinkType, Target" -ForegroundColor White
