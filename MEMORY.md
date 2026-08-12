# Project Memory — agent-pulse

**Product name:** `agent-pulse` (repo / brand). Runtime folder still `~/.claude-warmup` until Plan B renames it.  
**Workspace (clone location varies):** this git repo  
**Live runtime:** `~/.claude-warmup/` (machine-local; not in git)  
**Purpose:** Keep AI coding agents (Claude Code first) warm with reliable pings. Prefer **no silent failure**.  
**Updated:** 2026-08-12 (public rename + path scrub)

---

## Docs index

| Doc | Contents |
|-----|----------|
| [README.md](./README.md) | Install, layout, schedule |
| [MEMORY.md](./MEMORY.md) | This file |
| [docs/PLAN-B.md](./docs/PLAN-B.md) | Plan B phases B0–B5 + paths |
| [docs/research/README.md](./docs/research/README.md) | Research: attach surfaces, stack, features |
| [docs/ARCHITECTURE.md](./docs/ARCHITECTURE.md) | Current design |
| [docs/PERMISSION-PROMPTS.md](./docs/PERMISSION-PROMPTS.md) | TCC / cwd=`/` fix |
| [docs/INDEX.md](./docs/INDEX.md) | Doc index |

---

## Two layers

| Layer | Where | In git? |
|-------|--------|---------|
| Project (source) | this repo | yes |
| Runtime | `~/.claude-warmup/` | **no** |
| Rendered plists | `~/.claude-warmup/generated/` + LaunchAgents | **no** |

Install: `./scripts/install.sh` (optional `sudo ./scripts/install-wakes-daemon.sh`).

---

## Path resolution (no hardcodes)

| Variable / helper | Purpose |
|-------------------|---------|
| `$HOME` / `CLAUDE_WARMUP_HOME` | User home |
| `CLAUDE_WARMUP_DIR` | Runtime dir (default `~/.claude-warmup`) |
| `CLAUDE_WARMUP_USER` | macOS username for chown / agents |
| `scripts/lib.sh` | `resolve_user_home`, `resolve_user_name`, `render_plist_template` |
| Templates | `__HOME__`, `__USER__` placeholders |

Root LaunchDaemon sets `CLAUDE_WARMUP_*` env so `schedule-wakes.sh` does not use `/var/root`.

---

## Schedule

| Clock | Event |
|-------|--------|
| 08:52 / 13:58 / 19:04 / 00:10 | pmset wake (if daemon installed) |
| 08:54 / 14:00 / 19:06 / 00:12 | ping slots |
| 07:00 daily + boot | refresh wakes |
| Login + 30m | catch-up if last success > 8h |

Retries: 5m / 15m / 30m. Alert on final fail. Sandbox cwd: `~/.claude-warmup/workspace`.

---

## Permission prompts (fixed)

Cause: launchd cwd `/` → Claude project `-`.  
Fix: `WorkingDirectory` + `cd` to workspace + `--permission-mode dontAsk`.  
Details: [docs/PERMISSION-PROMPTS.md](./docs/PERMISSION-PROMPTS.md).

---

## Agent guidance

1. Never reintroduce absolute `/Users/<name>/...` into tracked files.  
2. Edit templates + scripts; run `install.sh` to update live machine.  
3. Plan B (product layer) later — install/doctor already partially started via `install.sh` + `lib.sh`.  
4. Git history may still contain old hardcoded paths from before scrub; current tree is clean. Rewrite history only if making repo public and required.

---

## Stack lock (Plan B)

| Layer | Choice |
|-------|--------|
| Host (launchd, pmset, keepalive runner) | Bash |
| CLI + MCP + job core | **Python 3.11+** |
| Skill | SKILL.md |
| Not v1 | TypeScript, Rust, Go |

Details: `docs/research/02-tooling-stack.md`, `docs/PLAN-B.md`.

## Known follow-ups

- [x] Scrub personal paths from current source (Option A)  
- [x] Public rename to agent-pulse + history scrub  
- [x] Plan B research + Python stack lock  
- [ ] B0 contracts then B1 Python CLI  
- [ ] Duplicate pmset wake rows  
- [ ] Alert on SKIP already_running for scheduled slots  
