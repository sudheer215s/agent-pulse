# Project Memory — claude-warmup

**Workspace:** `/Users/<user>/Dev/Products/v2/claude-warmup`  
**Purpose:** Keep Claude Code “warm” with reliable lightweight pings. Prefer **no silent failure**.  
**Updated:** 2026-08-12

---

## What this project is

Local macOS automation that:

1. Pings Claude CLI on a fixed daily schedule  
2. Retries with backoff if the ping fails  
3. Alerts on final failure  
4. Catch-up if the machine was asleep / last success is old  
5. Wakes the Mac from sleep shortly before each slot (`pmset`)  
6. Optionally re-sleeps only when display is off and the machine is idle  
7. Runs Claude only inside a **sandbox workspace** (avoids macOS permission spam)

There is also an older **GitHub Actions** workflow (`.github/workflows/warmup.yml`) for cloud pings; the **primary system is local launchd + `~/.claude-warmup`**.

---

## Docs index (read these)

| Doc | Contents |
|-----|----------|
| [README.md](./README.md) | Deploy, status, quick layout |
| [MEMORY.md](./MEMORY.md) | This file — agent continuity |
| [docs/ARCHITECTURE.md](./docs/ARCHITECTURE.md) | Full design, components, schedule, contract |
| [docs/PERMISSION-PROMPTS.md](./docs/PERMISSION-PROMPTS.md) | Why TCC prompts happened + fix |
| [docs/article-claude-warmup.md](./docs/article-claude-warmup.md) | Earlier article/notes |

---

## Two layers (do not confuse)

| Layer | Path | Role |
|-------|------|------|
| **Project (source)** | `/Users/<user>/Dev/Products/v2/claude-warmup` | Git: scripts, launchd, docs, memory |
| **Runtime (live)** | `~/.claude-warmup/` | What launchd runs every day |

Deploy = copy project → runtime. Edit project, then redeploy, or live won’t change.

---

## Runtime paths (this machine)

| Role | Path |
|------|------|
| Runtime home | `~/.claude-warmup/` |
| Main script | `~/.claude-warmup/warmup.sh` |
| **Claude sandbox cwd** | `~/.claude-warmup/workspace/` |
| Wake scheduler | `~/.claude-warmup/schedule-wakes.sh` |
| Daemon installer | `~/.claude-warmup/install-wakes-daemon.sh` |
| Health | `~/.claude-warmup/last-status` |
| Last success epoch | `~/.claude-warmup/last-success` |
| Log | `~/.claude-warmup/warmup.log` |
| User agents | `~/Library/LaunchAgents/com.claude.warmup.plist` |
| | `~/Library/LaunchAgents/com.claude.warmup.catchup.plist` |
| System wake daemon | `/Library/LaunchDaemons/com.claude.warmup.wakes.plist` |

**Claude binary:** `/opt/homebrew/bin/claude`  
**Model:** `claude-haiku-4-5`

---

## Schedule (local)

| Clock | Event |
|-------|--------|
| **08:52, 13:58, 19:04, 00:10** | `pmset wakeorpoweron` (T−2 min) |
| **08:54, 14:00, 19:06, 00:12** | Warmup slot (`scheduled`) |
| **07:00 daily + boot** | Root daemon refreshes 3-day wake window |
| **Login + every 30 min** | Catch-up if last SUCCESS age **> 8 hours** |

### Retry policy (per slot)

1. Attempt 1 — immediate  
2. Retry 1 — after **5 min**  
3. Retry 2 — after **15 min**  
4. Retry 3 — after **30 min**  
5. Still failing → macOS notification + sound (`Basso`) + `last-status=FAILED`

### Catch-up

- Trigger: `catchup`  
- Only if last success older than **8h**  
- Throttle: at most one catch-up start per **1h**  
- Same retry/alert rules as scheduled  

### Safe re-sleep (after scheduled/catchup only)

- **Never** on `manual`  
- Requires: display off + HID idle ≥ **60s** + not UserIsActive  
- Max wait **180s**, poll every **10s**  
- Then `pmset sleepnow`; else natural idle sleep  
- Tunables: `RESLEEP_*` in `warmup.sh`

---

## Permission prompts (critical)

**Symptom:** prompts for Application Data, cloud volumes, etc.

**Cause:** launchd default **cwd = `/`** → Claude project root was `/` → sessions in `~/.claude/projects/-`.

**Fix (done):**

1. Sandbox `~/.claude-warmup/workspace`  
2. Script `cd` there before `claude -p`  
3. LaunchAgent `WorkingDirectory` set to sandbox  
4. `--permission-mode dontAsk` + `--disable-slash-commands`  

**Do not** “fix” by moving the whole install out of home. Isolate Claude’s **cwd**.

Full write-up: [docs/PERMISSION-PROMPTS.md](./docs/PERMISSION-PROMPTS.md).

After fix, sessions should appear under:

```text
~/.claude/projects/-Users-<user>--claude-warmup-workspace
```

not under `~/.claude/projects/-`.

---

## Project layout

```
claude-warmup/
├── MEMORY.md
├── README.md
├── scripts/
│   ├── warmup.sh
│   ├── schedule-wakes.sh
│   ├── install-wakes-daemon.sh
│   └── workspace-template/CLAUDE.md
├── launchd/
│   ├── com.claude.warmup.plist
│   ├── com.claude.warmup.catchup.plist
│   ├── com.claude.warmup.wakes.plist
│   └── com.claude.warmup.wakes.system.plist
├── docs/
│   ├── ARCHITECTURE.md
│   ├── PERMISSION-PROMPTS.md
│   └── article-claude-warmup.md
└── .github/workflows/warmup.yml
```

---

## Agents / daemons

| Label | Type | What |
|-------|------|------|
| `com.claude.warmup` | LaunchAgent | `warmup.sh scheduled` on calendar times |
| `com.claude.warmup.catchup` | LaunchAgent | `warmup.sh catchup` RunAtLoad + 30m |
| `com.claude.warmup.wakes` | LaunchDaemon root | `schedule-wakes.sh` daily 07:00 + boot |

Install daemon once:

```bash
sudo ~/.claude-warmup/install-wakes-daemon.sh
```

---

## Design decisions (2026-08-12)

1. Success = exit 0 + non-empty body + not known error strings.  
2. Backoff **5 / 15 / 30 min** (user request).  
3. Soft awake + scheduled `pmset` wakes; safe resleep only if unused.  
4. `schedule-wakes.sh` as **root** only; hardcode user home when daemon runs as root.  
5. Project under `Products/v2/claude-warmup`; live under `~/.claude-warmup`.  
6. **Never** run Claude with cwd `/` or bare `$HOME` — always sandbox workspace.  
7. Redeploy after project edits or launchd keeps old runtime copies.

---

## How to check health

```bash
cat ~/.claude-warmup/last-status
tail -40 ~/.claude-warmup/warmup.log
launchctl list | grep warmup
pmset -g sched
~/.claude-warmup/warmup.sh manual
ls -lt ~/.claude/projects | head   # should show ...claude-warmup-workspace, not only "-"
```

---

## Known issues / follow-ups

- [x] macOS permission prompts from cwd=`/` — fixed with sandbox + WorkingDirectory  
- [ ] Duplicate pmset wake rows if refresh races  
- [ ] Silent SKIP when lock held (consider alert for scheduled)  
- [ ] GitHub Actions cron ≠ local slot times (legacy/optional)  
- [ ] Lid closed + battery: wake reliability limited  
- [ ] Optional cleanup of old `~/.claude/projects/-` junk  

---

## Agent guidance

1. Edit under **this project**, then deploy to `~/.claude-warmup` if live behavior should change.  
2. Keep `MEMORY.md`, `README.md`, and `docs/*` in sync when schedule/paths change.  
3. Never remove sandbox cwd or `WorkingDirectory` without understanding TCC risk.  
4. Never `pmset sleepnow` without safe resleep guards.  
5. `schedule-wakes` / daemon install needs **sudo** — user must enter password if required.  
6. Prefer `docs/ARCHITECTURE.md` for full system detail; this file for session continuity.
