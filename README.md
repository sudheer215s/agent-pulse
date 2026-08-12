# agent-pulse

**Keep AI coding agents warm and reachable** — scheduled lightweight pings with retries, catch-up, sleep wakes, and safe re-sleep.

> Formerly *claude-warmup*. Local first (macOS + Claude Code); designed as a small installable keep-alive product (**agent-pulse**).

| Doc | Purpose |
|-----|---------|
| **[MEMORY.md](./MEMORY.md)** | Project memory for agents / continuity |
| **[docs/PLAN-B.md](./docs/PLAN-B.md)** | Plan B path (attachable layer; **Python** CLI+MCP) |
| **[docs/research/](./docs/research/README.md)** | Research: MCP, skills, stack, features |
| **[docs/ARCHITECTURE.md](./docs/ARCHITECTURE.md)** | Current system design |
| **[docs/PERMISSION-PROMPTS.md](./docs/PERMISSION-PROMPTS.md)** | Why macOS access prompts happened + fix |

Machine-specific paths are **not** stored in git. Install renders them for the current user.

---

## Quick install

```bash
git clone https://github.com/sudheer215s/agent-pulse.git
cd agent-pulse
./scripts/install.sh

# Optional: wake Mac from sleep before each slot (needs admin once)
sudo ./scripts/install-wakes-daemon.sh
# or: sudo ~/.claude-warmup/install-wakes-daemon.sh
```

## Live runtime (after install)

| Role | Path |
|------|------|
| Runtime home | `~/.claude-warmup/` |
| Main script | `~/.claude-warmup/warmup.sh` |
| Claude sandbox (cwd) | `~/.claude-warmup/workspace/` |
| Generated plists | `~/.claude-warmup/generated/` (local only) |
| User agents | `~/Library/LaunchAgents/com.claude.warmup*.plist` |
| System wake daemon | `/Library/LaunchDaemons/com.claude.warmup.wakes.plist` |

---

## Layout (repo)

```
scripts/
  install.sh                 # install for current user (renders plists)
  install-wakes-daemon.sh    # root daily wake scheduler
  warmup.sh
  schedule-wakes.sh
  lib.sh                     # path/user resolution (no hardcodes)
  workspace-template/CLAUDE.md
launchd/
  templates/*.plist.template # __HOME__ / __USER__ placeholders
  README.md
docs/
  ARCHITECTURE.md
  PERMISSION-PROMPTS.md
  INDEX.md
MEMORY.md
README.md
```

---

## Schedule

| Time | What |
|------|------|
| 08:52 / 13:58 / 19:04 / 00:10 | Mac wakes (pmset, T−2 min) if daemon installed |
| 08:54 / 14:00 / 19:06 / 00:12 | Warmup ping slots |
| 07:00 daily | Refresh 3-day wake window (root daemon) |
| Login + every 30m | Catch-up if last SUCCESS older than 8h |

Retries: immediate → **5m → 15m → 30m**. Final failure: macOS notification.

---

## Privacy / no personal paths in git

- Scripts use `$HOME`, `SUDO_USER`, console user, or env vars (`CLAUDE_WARMUP_HOME`, `CLAUDE_WARMUP_DIR`, `CLAUDE_WARMUP_USER`).
- launchd plists are **templates**; real absolute paths are generated at install time only.
- Do not commit `~/.claude-warmup/` or `launchd/*.plist` rendered files.

---

## Permission prompts

If you see Application Data / cloud volume prompts: Claude was started with cwd `/`. Install sets `WorkingDirectory` to `~/.claude-warmup/workspace`. See [docs/PERMISSION-PROMPTS.md](./docs/PERMISSION-PROMPTS.md).

---

## Status checks

```bash
cat ~/.claude-warmup/last-status
tail -40 ~/.claude-warmup/warmup.log
launchctl list | grep warmup
pmset -g sched
~/.claude-warmup/warmup.sh manual
```
