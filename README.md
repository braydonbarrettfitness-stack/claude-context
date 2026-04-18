# claude-context

Single source of truth for my Claude context across machines.

## What lives here

- **`global/CLAUDE.md`** - Master operating instructions. Loaded on every Claude session.
- **`global/memory/`** - Long-term memory files (who I am, preferences, project notes).
- **`global/MEMORY.md`** - Index of memory files.
- **`global/skills/`** - Custom skills I want available everywhere.
- **`global/commands/`** - Custom slash commands.
- **`projects/<name>/`** - Per-project context files (when not checked into the project's own repo).
- **`setup/`** - Plugin lists, MCP connector lists, Claude Desktop config template.
- **`scripts/`** - Bootstrap and sync scripts for each OS.

## On a new machine

1. Clone this repo somewhere you'll remember (I use `~/claude-context`).
2. Run the matching bootstrap script from `scripts/`.
3. Open Claude Code or Cowork and verify context is loading.

### Windows

```powershell
git clone https://github.com/<YOUR-USERNAME>/claude-context.git $HOME/claude-context
cd $HOME/claude-context
powershell -ExecutionPolicy Bypass -File scripts/bootstrap-windows.ps1
```

### macOS

```bash
git clone https://github.com/<YOUR-USERNAME>/claude-context.git ~/claude-context
cd ~/claude-context
bash scripts/bootstrap-macos.sh
```

## Daily use

The sync is automatic if you installed the session-start hook (see bootstrap scripts). Otherwise:

```bash
cd ~/claude-context && git pull
```

To save changes you made locally (e.g. a new memory file Claude wrote):

```bash
cd ~/claude-context
git add .
git commit -m "update memory"
git push
```

## Reading/editing the files

Any of these work on the same files:

- **VS Code** - Fast, searchable, good Markdown preview.
- **Obsidian** (recommended) - Open the `claude-context/` folder as a vault. Gets you a Notion-like hierarchy, backlinks, mobile app support.
- **GitHub web** - Renders Markdown nicely, works from anywhere, great for reviewing diffs.
- **Any text editor** - The files are plain Markdown.

## Mobile access

Claude on mobile can read files from this repo via raw GitHub URLs:

```
https://raw.githubusercontent.com/<YOUR-USERNAME>/claude-context/main/global/CLAUDE.md
```

Paste the URL into Claude mobile and ask it to fetch.
