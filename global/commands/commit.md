# Commit — stage, commit, and push changes

Commit and push changes in the current git repository. Use this when the user types `/commit` or says things like "commit that", "push the changes", "ship it".

**Invoking this skill counts as explicit authorization for the commit + push.** You still need to show the plan before executing so the user can catch mistakes, but you do NOT need a second round of approval unless something unexpected comes up (secrets, destructive operations, unrelated changes mixed in).

---

## Default flow

Run these in parallel first, to see what you're working with:

1. `git status --short`
2. `git diff --stat` (and `git diff` if it's small enough to skim)
3. `git log --oneline -5` (to match the repo's commit message style)
4. `git rev-parse --abbrev-ref HEAD` (current branch — warn if `main` or `master` and push protection isn't obvious)

Then:

### 1. Read the changes and understand what they are

Skim the actual diffs. Don't just read the file paths — look at what changed so the commit message reflects the **why**, not just the **what**.

If multiple unrelated changes are staged together, **split them into separate commits**. For example, a new skill + an unrelated edit to another skill is two commits, not one. Ask the user which they want to include if the split isn't obvious.

### 2. Scan for secrets

Before staging, grep the diff for anything that looks like a credential:

```bash
git diff --cached 2>/dev/null; git diff
```

Pipe through a pattern check for common secret shapes:
- API keys (`sk-`, `xoxb-`, `ghp_`, `ntn_`, `EAA`, `AIza`, bearer tokens, long random strings in env-var-like contexts)
- Private keys (`-----BEGIN.*PRIVATE KEY-----`)
- Passwords in plain text
- `.env` files staged by accident

If anything looks suspicious, **stop and show it to the user** before proceeding. Better to be paranoid than to leak a token into git history.

The claude-context repo has a gitleaks pre-commit hook, but it silently skips if gitleaks isn't installed (the output says "gitleaks not found — skipping secret scan"). Don't rely on it.

### 3. Draft the commit message(s)

Match the repo's existing style. Check `git log --oneline -5` before writing:
- Does it use conventional commits (`feat:`, `fix:`, `chore:`)? Match that.
- Does it use sentence-case imperative ("Add foo", "Fix bar")? Match that.
- Are messages one-line or multi-paragraph? Match that.

Keep the subject under 70 chars. If the change needs more explanation, use a blank line and a body. Focus the body on **why** the change matters, not a file-by-file recap of what changed (the diff says that).

Always include the trailer:

```
Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
```

### 4. Show the plan, then execute

Before running anything destructive, show the user:
- Files being staged (by group if multiple commits)
- Commit message(s)
- Target branch
- Whether push is safe (not `--force`, not on a protected branch without clear intent)

One-line presentation is fine — don't ceremony this up. Then:

```bash
git add <specific files — NOT -A or .>
git commit -m "$(cat <<'EOF'
Subject line

Optional body.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
git push
git status  # confirm clean tree
```

**Always pass the commit message via heredoc**, not `-m "..."` — shell interpretation will mangle quotes, backticks, `$`, and multiline content.

### 5. Report the result

Link to the commit on GitHub/GitLab/etc if you can construct the URL from `git remote -v`. A one-line summary is enough:

> ✅ `abc1234` on `main` pushed — [link]

---

## Things NOT to do

- `git add -A` or `git add .` — always add specific files. Tempting but accidentally stages `.env`, `node_modules/.cache`, etc.
- `git push --force` (or `-f`) unless the user explicitly asks and confirms again, and even then NEVER to `main` / `master` without loud warnings.
- `git commit --amend` after a push — creates history divergence. Prefer a new commit.
- Skip hooks (`--no-verify`, `--no-gpg-sign`) — a failing hook usually means something actually wrong. Investigate and fix rather than bypass. Only skip if the user explicitly tells you the hook is broken and they want you to bypass it.
- Commit multiple unrelated changes as one "WIP" commit — split them.
- Invent a commit message that doesn't match what you actually see in the diff.

## Things to volunteer if you see them

- Modified files that look accidental (e.g., formatter reflowed a whole file) — flag and ask
- Large binary files being committed — ask if they should be git-lfs'd or gitignored
- A `.env` or `secrets.txt` staged — stop immediately
- Branch is significantly behind `origin/main` — suggest pulling/rebasing first
- Working tree has untracked files you're NOT committing — list them so user knows what's still dirty

---

## Special case: claude-context repo

When working in `C:/Users/brayd/.claude/projects/GIT Consistent Context Project/claude-context/`:

- The SessionStart hook does `git pull --quiet` automatically, so you shouldn't need to pull first
- Commits here usually add/modify a single skill file under `global/commands/` or a memory file
- Keep commit subjects terse: "Add foo skill", "Update bar for new pattern"
- Remote is https://github.com/braydonbarrettfitness-stack/claude-context
