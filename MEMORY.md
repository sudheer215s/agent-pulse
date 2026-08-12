# Project Memory — agent-pulse

> **For agents:** Load this file first when working in this repo. Then `docs/PLAN-B.md` and `docs/research/` as needed.

| | |
|--|--|
| **Product** | `agent-pulse` — host scheduling & wake **layer for agents** (not a standalone chat app) |
| **GitHub** | https://github.com/sudheer215s/agent-pulse (**public**) |
| **Local path** | `~/Dev/Products/v2/agent-pulse` (renamed from `claude-warmup`) |
| **Live runtime** | `~/.claude-warmup/` today → migrate to `~/.agent-pulse/` in Plan B |
| **Updated** | 2026-08-12 |

---

## What this product is

**One sentence:** Local scheduling/wake/keep-alive infrastructure that **agents attach to** (CLI + Skill + MCP), with Claude keep-alive as the first built-in job.

| Is | Is not |
|----|--------|
| Attachable host layer | Cloud SaaS / multi-tenant runner |
| Schedule + wake + health API for agents | Replacement for all system cron |
| Claude keepalive as first plugin | Claude-only forever (name is agent-pulse) |
| Reliability: retry, alert, catch-up, sandbox cwd | Silent fire-and-forget ping |

**North star for agents using pulse:** schedule work, ensure host wake, observe health — without writing launchd/pmset by hand.

---

## Session handoff (continue here)

Work done in prior sessions (mostly under `~/Dev` workspace):

1. Built reliable Claude warmup (retries 5/15/30m, catch-up, caffeinate, safe re-sleep, wake daemon).  
2. Fixed TCC prompts: launchd cwd was `/` → sandbox `workspace` + `WorkingDirectory`.  
3. Scrubbed personal paths; templates use `__HOME__` / `__USER__`.  
4. Public repo renamed to **agent-pulse**; history scrubbed of local username.  
5. Plan B researched: attach via CLI → Skill → MCP; **Python stack locked**.  

**Next implementation (in order):**

1. **B0** — freeze contracts: `docs/contracts/job.schema.json`, `docs/contracts/agent-api.md`  
2. **B1** — Python package `src/agent_pulse/`, CLI `pulse`, wrap bash runners, migrate runtime path  
3. **B2** — Claude Skill `skills/agent-pulse/SKILL.md`  
4. **B3** — Python MCP stdio (`pulse-mcp`)  
5. **B4+** — generic job kinds, packaging  

Do **not** start MCP before CLI contract is stable. Do **not** rewrite bash host layer in Python.

---

## Stack lock (v1) — do not reopen without user ask

| Layer | Technology |
|-------|------------|
| Host adapters (launchd, pmset, keepalive runner) | **Bash** (`scripts/`) |
| CLI (`pulse`) + job core | **Python 3.11+** (`src/agent_pulse/` — not scaffolded yet) |
| MCP server | **Python** official `mcp` SDK, stdio |
| Agent skill | **SKILL.md** |
| Packaging | `pyproject.toml` + `uv` / `pipx` |
| **Not for v1** | TypeScript, Rust, Go |

Details: [docs/research/02-tooling-stack.md](./docs/research/02-tooling-stack.md), [docs/PLAN-B.md](./docs/PLAN-B.md).

---

## Architecture (target)

```text
 Skills (when/how)  +  MCP tools  +  Python CLI (contract)
                         │
                    pulse core (jobs, retries, policy)  ← Python
                         │
                    host adapters (launchd, pmset, caffeinate, sandbox)  ← Bash
```

### Two layers today

| Layer | Path | In git? |
|-------|------|---------|
| Project source | this repo | yes |
| Live runtime | `~/.claude-warmup/` | **no** |
| Rendered plists | `~/.claude-warmup/generated/` + LaunchAgents | **no** |

Install live system: `./scripts/install.sh` then optional `sudo ./scripts/install-wakes-daemon.sh`.

---

## Docs map (read order for agents)

| Priority | Doc | Why |
|----------|-----|-----|
| 1 | [MEMORY.md](./MEMORY.md) | This file |
| 2 | [docs/PLAN-B.md](./docs/PLAN-B.md) | Implementation phases B0–B5 + file paths |
| 3 | [docs/research/README.md](./docs/research/README.md) | Research index |
| 4 | [docs/research/05-recommendations.md](./docs/research/05-recommendations.md) | Locked decisions |
| 5 | [docs/ARCHITECTURE.md](./docs/ARCHITECTURE.md) | Current keepalive/launchd design |
| 6 | [docs/PERMISSION-PROMPTS.md](./docs/PERMISSION-PROMPTS.md) | TCC / cwd=`/` fix |
| 7 | [README.md](./README.md) | Install & overview |

Research files:

- `01-agent-attach-surfaces.md` — MCP, Skills, CLI  
- `02-tooling-stack.md` — Python lock, packaging  
- `03-features-and-job-model.md` — features + job JSON draft  
- `04-competitors-and-patterns.md`  
- `05-recommendations.md`  

---

## Current reliability behavior (live)

| Clock | Event |
|-------|--------|
| 08:52 / 13:58 / 19:04 / 00:10 | pmset wake (if root daemon installed) |
| 08:54 / 14:00 / 19:06 / 00:12 | keepalive ping slots |
| 07:00 daily + boot | refresh wake window |
| Login + every 30m | catch-up if last success > 8h |

- Retries: **5 min → 15 min → 30 min**  
- Alert on final failure (notification + sound)  
- Claude sandbox cwd: `~/.claude-warmup/workspace`  
- Flags: `--permission-mode dontAsk`, `--disable-slash-commands`  
- Model default: `claude-haiku-4-5` via `/opt/homebrew/bin/claude`  

### Path resolution (no hardcodes in git)

| Mechanism | Purpose |
|-----------|---------|
| `$HOME` / `CLAUDE_WARMUP_HOME` | User home |
| `CLAUDE_WARMUP_DIR` | Runtime dir |
| `CLAUDE_WARMUP_USER` | Username for chown |
| `scripts/lib.sh` | resolve user/home, render plist templates |
| Templates `__HOME__` / `__USER__` | launchd plists generated at install only |

**Never** commit absolute `/Users/<name>/...` into tracked files.

---

## Agent rules (must follow)

1. **Cwd for work:** this repo (`agent-pulse`). Runtime edits under `~/.claude-warmup` only when installing/debugging live.  
2. **No personal paths** in git (use `$HOME`, templates, env).  
3. **Stack:** Python for new CLI/MCP; Bash for host runners — don’t rewrite host in Python.  
4. **Attach order:** CLI contract → Skill → MCP (not MCP first).  
5. **Product stance:** attachable layer for agents (schedule/wake/health), not a chat product.  
6. **After script/template changes:** `./scripts/install.sh` to refresh live LaunchAgents.  
7. **Wake daemon:** needs `sudo ./scripts/install-wakes-daemon.sh` (or runtime copy).  
8. **Secrets:** never commit tokens, OAuth, or real machine plists.  
9. Prefer updating **MEMORY.md** + **PLAN-B** checkboxes when phases complete.  

---

## Repo layout (source)

```text
agent-pulse/
  MEMORY.md                 ← agent continuity (this file)
  README.md
  scripts/                  ← bash host + install
    install.sh
    install-wakes-daemon.sh
    warmup.sh
    schedule-wakes.sh
    lib.sh
    workspace-template/
  launchd/templates/        ← __HOME__/__USER__ only
  docs/
    PLAN-B.md
    research/
    ARCHITECTURE.md
    PERMISSION-PROMPTS.md
  src/agent_pulse/          ← NOT YET (B1)
  skills/                   ← NOT YET (B2)
  docs/contracts/           ← NOT YET (B0)
```

---

## Status checklist

- [x] Reliable local keepalive + wake + catch-up  
- [x] TCC fix (sandbox workspace)  
- [x] Path scrub + install-time plist generation  
- [x] Public GitHub `agent-pulse`  
- [x] Local folder renamed to `agent-pulse`  
- [x] Plan B research + **Python stack lock**  
- [ ] B0: `docs/contracts/job.schema.json` + `agent-api.md`  
- [ ] B1: Python `pulse` CLI + `~/.agent-pulse`  
- [ ] B2: Claude Skill  
- [ ] B3: Python MCP  
- [ ] B4: generic job kinds  

---

## Quick commands (live system)

```bash
# Health
cat ~/.claude-warmup/last-status
tail -40 ~/.claude-warmup/warmup.log
launchctl list | grep warmup
pmset -g sched

# Manual ping
~/.claude-warmup/warmup.sh manual

# Reinstall from this repo
cd ~/Dev/Products/v2/agent-pulse && ./scripts/install.sh
# optional: sudo ./scripts/install-wakes-daemon.sh
```

---

## Related memory outside repo

Global pointer: `~/.grok/memory/MEMORY.md` → **agent-pulse** project entry.  
For a Grok session **in this project**, start with:

```bash
cd ~/Dev/Products/v2/agent-pulse && grok
```

Then: “Continue Plan B; read MEMORY.md and docs/PLAN-B.md.”
