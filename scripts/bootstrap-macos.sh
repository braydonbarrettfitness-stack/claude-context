#\!/usr/bin/env bash
# First-run bootstrap for claude-context on macOS.
# Links the repo's files into ~/.claude/ and installs a SessionStart hook.
# Run from inside the cloned repo root:
#   bash scripts/bootstrap-macos.sh

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CLAUDE_HOME="$HOME/.claude"
BACKUP_DIR="$CLAUDE_HOME/_backup_$(date +%Y-%m-%d_%H%M%S)"

blue()   { printf "\033[36m==> %s\033[0m\n" "$1"; }
green()  { printf "\033[32m    %s\033[0m\n" "$1"; }
yellow() { printf "\033[33m    %s\033[0m\n" "$1"; }

blue "Bootstrapping claude-context on macOS"
echo "    Repo: $REPO_ROOT"
echo "    Target: $CLAUDE_HOME"

mkdir -p "$CLAUDE_HOME"

backup_if_exists() {
  local path="$1"
  if [ -e "$path" ] || [ -L "$path" ]; then
    mkdir -p "$BACKUP_DIR"
    mv "$path" "$BACKUP_DIR/"
    yellow "Backed up existing $(basename "$path") to $BACKUP_DIR"
  fi
}

link_item() {
  local source="$1"
  local target="$2"
  if [ \! -e "$source" ]; then
    yellow "Source missing, skipping: $source"
    return
  fi
  backup_if_exists "$target"
  ln -s "$source" "$target"
  green "Linked $target -> $source"
}

blue "Linking global files"
link_item "$REPO_ROOT/global/CLAUDE.md" "$CLAUDE_HOME/CLAUDE.md"
link_item "$REPO_ROOT/global/MEMORY.md" "$CLAUDE_HOME/MEMORY.md"
link_item "$REPO_ROOT/global/memory"   "$CLAUDE_HOME/memory"
link_item "$REPO_ROOT/global/skills"   "$CLAUDE_HOME/skills"
link_item "$REPO_ROOT/global/commands" "$CLAUDE_HOME/commands"

blue "Installing SessionStart auto-pull hook"
SETTINGS="$CLAUDE_HOME/settings.json"
HOOK_CMD="cd \"$REPO_ROOT\" && git pull --quiet"

# Requires jq. Install hint: brew install jq
if \! command -v jq >/dev/null 2>&1; then
  yellow "jq not found. Install with: brew install jq"
  yellow "Skipping auto-pull hook installation. You can re-run this script after installing jq,"
  yellow "or pull manually with: cd $REPO_ROOT && git pull"
else
  if [ \! -f "$SETTINGS" ]; then
    echo '{}' > "$SETTINGS"
  fi
  # Only add the hook if not already present
  if \! jq -e --arg c "$HOOK_CMD" '.hooks.SessionStart[]?.hooks[]? | select(.command == $c)' "$SETTINGS" >/dev/null 2>&1; then
    tmp=$(mktemp)
    jq --arg c "$HOOK_CMD" '
      .hooks //= {} |
      .hooks.SessionStart //= [] |
      .hooks.SessionStart += [{"hooks":[{"type":"command","command":$c}]}]
    ' "$SETTINGS" > "$tmp" && mv "$tmp" "$SETTINGS"
    green "Added SessionStart hook -> $HOOK_CMD"
  else
    green "SessionStart hook already installed"
  fi
fi

blue "Installing gitleaks pre-commit hook"
HOOK_SRC="$REPO_ROOT/scripts/pre-commit"
HOOK_DST="$REPO_ROOT/.git/hooks/pre-commit"
if [ -f "$HOOK_SRC" ]; then
  mkdir -p "$REPO_ROOT/.git/hooks"
  cp "$HOOK_SRC" "$HOOK_DST"
  chmod +x "$HOOK_DST"
  green "Pre-commit hook installed -> $HOOK_DST"
  if ! command -v gitleaks &>/dev/null; then
    yellow "gitleaks not installed — hook is in place but will no-op until gitleaks is installed."
    yellow "Install with: brew install gitleaks"
  fi
else
  yellow "scripts/pre-commit not found, skipping hook installation"
fi

blue "Done"
echo
echo "Next: open Claude Code or Cowork. CLAUDE.md and memory/ should load automatically."
echo "To confirm: ls -la $CLAUDE_HOME/CLAUDE.md"
