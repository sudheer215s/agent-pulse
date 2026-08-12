# Claude Warmup — architecture

**Project (git):** `$HOME/Dev/Products/v2/agent-pulse` (repo: agent-pulse)  
**Live runtime:** `~/.claude-warmup/` (migrates to `~/.agent-pulse` in Plan B)  
**Updated:** 2026-08-12

---

## Goal

Keep Claude Code reachable with lightweight scheduled pings. Prefer **no silent failure**: detect success, retry, alert, catch up after sleep, wake the Mac before slots, safe re-sleep when unused.

---

## Two layers

| Layer | Path | Role |
|-------|------|------|
| Project (git / source) | `Dev/Products/v2/agent-pulse` | Scripts, launchd plists, docs, MEMORY |
| Runtime (live) | `~/.claude-warmup/` | What launchd executes daily |

Deploy = copy project → runtime (see README). Editing only the project does not change live behavior until redeployed.

---

## Components

```text
                    ┌─────────────────────────────────────┐
                    │  pmset wakeorpoweron (root daemon)  │
                    │  T−2 min before each ping slot      │
                    └─────────────────┬───────────────────┘
                                      │ Mac wakes
                                      ▼
┌──────────────┐   calendar    ┌──────────────────────────┐
│ launchd user │──────────────►│ warmup.sh scheduled      │
│ com.claude.  │               │ cwd → workspace sandbox  │
│ warmup       │               │ claude -p (haiku)        │
└──────────────┘               └────────────┬─────────────┘
                                            │
┌──────────────┐  login+30m    ┌────────────▼─────────────┐
│ com.claude.  │──────────────►│ retries 5m / 15m / 30m   │
│ warmup.      │   if last     │ SUCCESS / FAILED + alert │
│ catchup      │   success>8h  │ safe resleep if idle     │
└──────────────┘               └──────────────────────────┘

┌──────────────┐  07:00+boot   ┌──────────────────────────┐
│ LaunchDaemon │──────────────►│ schedule-wakes.sh (root) │
│ com.claude.  │               │ refresh 3-day wake window│
│ warmup.wakes │               └──────────────────────────┘
└──────────────┘
```

---

## Scripts

| File | Role |
|------|------|
| `scripts/warmup.sh` | Ping, success detection, retries, lock, caffeinate, catch-up policy, safe resleep |
| `scripts/schedule-wakes.sh` | `pmset schedule wakeorpoweron` (must run as root) |
| `scripts/install-wakes-daemon.sh` | Install `/Library/LaunchDaemons/...` + first schedule |
| `scripts/workspace-template/CLAUDE.md` | Template for isolated Claude cwd |

### Claude invocation (important)

- **Working directory:** `~/.claude-warmup/workspace` only (never `/` or bare `$HOME`)  
- **Binary:** `/opt/homebrew/bin/claude`  
- **Model:** `claude-haiku-4-5`  
- **Flags:** `-p`, `--permission-mode dontAsk`, `--disable-slash-commands`  
- **Why:** avoids TCC prompts and interactive tool permission UI. See [PERMISSION-PROMPTS.md](./PERMISSION-PROMPTS.md).

---

## launchd

| Label | Type | When | Runs |
|-------|------|------|------|
| `com.claude.warmup` | LaunchAgent | 08:54, 14:00, 19:06, 00:12 | `warmup.sh scheduled` |
| `com.claude.warmup.catchup` | LaunchAgent | RunAtLoad + every 1800s | `warmup.sh catchup` |
| `com.claude.warmup.wakes` | LaunchDaemon (root) | RunAtLoad + daily 07:00 | `schedule-wakes.sh` |

Plists set:

- `PATH` / `HOME`
- **`WorkingDirectory`** = `~/.claude-warmup/workspace` (user agents)

User-level wake agent was disabled (could not sudo). Root daemon is correct.

---

## Schedule detail

| Clock | Event |
|-------|--------|
| 08:52 / 13:58 / 19:04 / 00:10 | Wake from sleep (`pmset`) |
| 08:54 / 14:00 / 19:06 / 00:12 | Ping slot |
| 07:00 daily | Refresh next 3 days of wakes |
| Login + every 30m | Catch-up if last SUCCESS age > 8h |

### Per-slot retries

1. Immediate  
2. Wait **5 min**  
3. Wait **15 min**  
4. Wait **30 min**  
5. Still fail → notification + sound + `last-status=FAILED`

### Success criteria

- Process exit 0  
- Non-empty reply body  
- Body does not match known error patterns (API Error, ENOTFOUND, auth, rate limit, empty, timeout, …)

### Catch-up

- Only if last success older than **8 hours**  
- Throttle: one catch-up start per hour  
- Same retry/alert rules  

### Safe re-sleep (scheduled/catchup only; never manual)

Requires all of:

- Display off (powerd not holding “Prevent sleep while display is on”)  
- HID idle ≥ 60s  
- Not `UserIsActive`  
- No hard `PreventSystemSleep` from other processes  

Then `pmset sleepnow`. Max wait 180s. Tunables: `RESLEEP_*` in `warmup.sh`.

---

## Runtime status files

| File | Meaning |
|------|---------|
| `last-status` | `LAST=SUCCESS\|FAILED time=… attempts=… reason=… trigger=…` |
| `last-success` | Unix epoch of last verified success |
| `last-catchup-start` | Epoch when catch-up last started (throttle) |
| `last-wake-schedule` | Epoch when wakes last refreshed |
| `warmup.log` | Full history (~7 days trimmed) |
| `workspace/` | Isolated Claude project cwd |

---

## Reliability contract

**Promise:**

- No silent “Done.” without SUCCESS/FAILED  
- Retries with defined backoff  
- Loud alert on final failure  
- Catch-up after long gaps when machine is usable  
- Wake before slots when daemon installed  

**Honest limits:**

- Mac off / no network / Anthropic outage → fail after retries + alert  
- Lid closed + battery: wake less reliable  
- Overlapping run → `SKIP already_running` (log only)  
- Duplicate pmset wake rows possible if refresh races — usually still works  

---

## Optional: GitHub Actions

`.github/workflows/warmup.yml` — cloud pings via `claude -p`. Cron times may **not** match local slots. Local launchd is the primary system.

---

## Ops cheatsheet

```bash
# Health
cat ~/.claude-warmup/last-status
tail -40 ~/.claude-warmup/warmup.log
launchctl list | grep warmup
pmset -g sched

# Manual ping (never auto-resleeps)
~/.claude-warmup/warmup.sh manual

# Refresh wakes (root)
sudo ~/.claude-warmup/schedule-wakes.sh

# Install/reinstall root daemon
sudo ~/.claude-warmup/install-wakes-daemon.sh
```

---

## Related

- [PERMISSION-PROMPTS.md](./PERMISSION-PROMPTS.md)  
- [article-claude-warmup.md](./article-claude-warmup.md)  
- [../MEMORY.md](../MEMORY.md)  
- [../README.md](../README.md)
