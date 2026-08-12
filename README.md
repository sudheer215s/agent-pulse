# Claude Warmup

Keeps Claude Code reachable with scheduled lightweight pings, retries, catch-up, sleep wakes, and safe re-sleep.

| Doc | Purpose |
|-----|---------|
| **[MEMORY.md](./MEMORY.md)** | Project memory for agents / continuity |
| **[docs/ARCHITECTURE.md](./docs/ARCHITECTURE.md)** | Full system design |
| **[docs/PERMISSION-PROMPTS.md](./docs/PERMISSION-PROMPTS.md)** | Why macOS access prompts happened + fix |

---

## Live install paths (this machine)

| Role | Path |
|------|------|
| Runtime home | `~/.claude-warmup/` |
| Main script | `~/.claude-warmup/warmup.sh` |
| **Claude sandbox (cwd)** | `~/.claude-warmup/workspace/` |
| Wake scheduler | `~/.claude-warmup/schedule-wakes.sh` |
| Daily daemon installer | `~/.claude-warmup/install-wakes-daemon.sh` |
| User agents | `~/Library/LaunchAgents/com.claude.warmup*.plist` |
| System wake daemon | `/Library/LaunchDaemons/com.claude.warmup.wakes.plist` |

This repo is the **project copy** under:

`/Users/<user>/Dev/Products/v2/claude-warmup`

---

## Layout

```
scripts/
  warmup.sh                      # ping + retries + catchup + safe resleep
  schedule-wakes.sh              # pmset wake times (needs root)
  install-wakes-daemon.sh        # install daily root LaunchDaemon
  workspace-template/CLAUDE.md   # template for isolated Claude cwd
launchd/
  com.claude.warmup.plist              # daily slots (+ WorkingDirectory)
  com.claude.warmup.catchup.plist      # login + every 30m
  com.claude.warmup.wakes.plist        # root daemon definition
  com.claude.warmup.wakes.system.plist # installed system copy (if present)
docs/
  ARCHITECTURE.md
  PERMISSION-PROMPTS.md
  article-claude-warmup.md
MEMORY.md
README.md
```

---

## Schedule

| Time | What |
|------|------|
| 08:52 / 13:58 / 19:04 / 00:10 | Mac wakes (pmset, T−2 min) |
| 08:54 / 14:00 / 19:06 / 00:12 | Warmup ping slots |
| 07:00 daily | Refresh 3-day wake window (root daemon) |
| Login + every 30m | Catch-up if last SUCCESS older than 8h |

Retries per slot: immediate → **5m → 15m → 30m**. Final failure: macOS notification.

---

## Critical: permission prompts

If you see prompts for **Application Data / cloud volumes / disks**:

- **Cause:** Claude was started with cwd **`/`** (launchd default) → project `~/.claude/projects/-`
- **Fix:** Always use sandbox cwd `~/.claude-warmup/workspace` + LaunchAgent `WorkingDirectory`
- **Do not** need to move scripts out of home for this

Details: [docs/PERMISSION-PROMPTS.md](./docs/PERMISSION-PROMPTS.md)

---

## Deploy / re-install on this Mac

```bash
cd /Users/<user>/Dev/Products/v2/claude-warmup

# 1) Runtime scripts + sandbox
mkdir -p ~/.claude-warmup/workspace
cp -p scripts/warmup.sh scripts/schedule-wakes.sh scripts/install-wakes-daemon.sh \
      launchd/com.claude.warmup.wakes.plist ~/.claude-warmup/
cp -p scripts/workspace-template/CLAUDE.md ~/.claude-warmup/workspace/CLAUDE.md
chmod +x ~/.claude-warmup/*.sh

# 2) User LaunchAgents (scheduled + catchup; includes WorkingDirectory)
cp -p launchd/com.claude.warmup.plist launchd/com.claude.warmup.catchup.plist \
      ~/Library/LaunchAgents/
launchctl bootout gui/$(id -u)/com.claude.warmup 2>/dev/null || true
launchctl bootout gui/$(id -u)/com.claude.warmup.catchup 2>/dev/null || true
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.claude.warmup.plist
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.claude.warmup.catchup.plist

# 3) Root wake daemon (password once)
sudo ~/.claude-warmup/install-wakes-daemon.sh

# 4) Manual test
~/.claude-warmup/warmup.sh manual
pmset -g sched
ls -lt ~/.claude/projects | head   # expect ...claude-warmup-workspace, not only "-"
```

---

## Status checks

```bash
cat ~/.claude-warmup/last-status
tail -40 ~/.claude-warmup/warmup.log
launchctl list | grep warmup
pmset -g sched
```
