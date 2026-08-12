# macOS permission prompts during warmup

**Updated:** 2026-08-12  
**Symptom:** Claude / macOS prompts for access to Application Data, cloud volumes (iCloud), external volumes, Desktop/Documents-style locations, etc., when the scheduled warmup runs.

---

## Root cause

**Not** because scripts live in `~/.claude-warmup`.

**Because** launchd started Claude with **working directory = `/`** (filesystem root).

### Chain

1. User LaunchAgents (`com.claude.warmup`, `com.claude.warmup.catchup`) had **no `WorkingDirectory`**.
2. launchd’s default cwd for those jobs is **`/`**.
3. Claude Code treats **cwd as the project root**.
4. Sessions were stored under:

   ```text
   ~/.claude/projects/-
   ```

   The folder named `-` means project root was `/`.

5. From `/`, Claude/macOS can touch broad paths → **TCC permission prompts** (Application Support / “application data”, cloud volumes, removable volumes, etc.).

### Evidence

- Hundreds of warmup session files under `~/.claude/projects/-`.
- After the fix, new sessions appear under:

  ```text
  ~/.claude/projects/-Users-<user>--claude-warmup-workspace
  ```

  not under `projects/-`.

---

## What you should / should not move

| Action | Needed? |
|--------|---------|
| Move `warmup.sh` out of home | **No** |
| Move whole install to another drive | **No** (optional only) |
| Isolate **Claude’s cwd** to a tiny sandbox | **Yes** |

---

## Fix (implemented)

### 1. Sandbox workspace

```text
~/.claude-warmup/workspace/
  CLAUDE.md    # minimal: “warmup only, do not explore filesystem”
```

Project template copy:

```text
scripts/workspace-template/CLAUDE.md
```

### 2. Script always `cd`s before Claude

In `scripts/warmup.sh` / `~/.claude-warmup/warmup.sh`:

- `WORKSPACE=$DIR/workspace`
- `cd "$WORKSPACE"` before `claude -p ...`
- Flags:
  - `--permission-mode dontAsk` — no interactive tool permission UI for a chat ping
  - `--disable-slash-commands` — less surface area

### 3. LaunchAgent `WorkingDirectory`

In both:

- `launchd/com.claude.warmup.plist`
- `launchd/com.claude.warmup.catchup.plist`

```xml
<key>WorkingDirectory</key>
<string>/Users/<user>/.claude-warmup/workspace</string>
```

### 4. Verified

Manual run after fix:

```text
LAST=SUCCESS ... trigger=manual
```

New Claude project path:

```text
-Users-<user>--claude-warmup-workspace
```

---

## Optional cleanup (old root sessions)

Old junk only (do not delete other project folders under `~/.claude/projects/`):

```bash
# Inspect first
ls ~/.claude/projects/- | head

# Only if you are sure these are warmup-only root sessions
# rm -rf ~/.claude/projects/-
```

Prefer inspecting ages/sizes before deleting.

---

## If prompts still appear

1. Confirm plists have `WorkingDirectory` → sandbox.  
2. Confirm script `cd`s to workspace (grep `WORKSPACE` in `warmup.sh`).  
3. Run once: `~/.claude-warmup/warmup.sh manual` and check  
   `ls -lt ~/.claude/projects | head` — should **not** create new files under `projects/-`.  
4. Deny leftover System Settings → Privacy prompts if they are stale.  
5. You should **not** need Full Disk Access for warmup if sandbox is correct.

---

## Related docs

- [ARCHITECTURE.md](./ARCHITECTURE.md) — full system design  
- [../MEMORY.md](../MEMORY.md) — agent continuity  
- [../README.md](../README.md) — deploy / status
