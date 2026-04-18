# Per-project context

Put per-project context here when the project itself isn't in a git repo (or when you want the context shared across teams without leaking into the project repo).

## Structure

```
projects/
└── <project-name>/
    ├── CLAUDE.md        Project-specific instructions (goals, constraints, tone)
    ├── MEMORY.md        Project memory index
    └── memory/          Project-specific memory files
```

## When to use this vs checking CLAUDE.md into the project's own repo

- **Here:** project isn't in git, or context needs to be private while project is public, or context is cross-project.
- **In the project repo:** project is in git and the CLAUDE.md is tightly coupled to its code.

Default to here for now. Move a project out when it grows up.
