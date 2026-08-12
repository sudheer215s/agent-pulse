# launchd templates

Plists in git use **placeholders** only:

- `__HOME__` → user home (e.g. `/Users/you`)
- `__USER__` → macOS username

Do **not** commit rendered plists with real paths.

Install generates them locally:

```bash
./scripts/install.sh
# writes ~/.claude-warmup/generated/*.plist and ~/Library/LaunchAgents/...
```

Templates:

| Template | Agent |
|----------|--------|
| `templates/com.claude.warmup.plist.template` | Daily slots |
| `templates/com.claude.warmup.catchup.plist.template` | Catch-up |
| `templates/com.claude.warmup.wakes.plist.template` | Root wake daemon |
