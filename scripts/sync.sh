#\!/usr/bin/env bash
# Pull latest, then push anything pending. Safe to run anytime.
set -euo pipefail
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"
git pull --quiet --rebase --autostash
if \! git diff-index --quiet HEAD --; then
  git add -A
  git commit -m "sync from $(hostname) at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  git push
fi
