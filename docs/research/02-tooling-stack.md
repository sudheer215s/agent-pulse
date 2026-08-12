# Tooling stack research — what to build agent-pulse with

---

## Decision frame

agent-pulse has two different code natures:

| Nature | Examples | Best languages |
|--------|----------|----------------|
| **Host automation** | launchd plists, pmset, caffeinate, bash install | Bash (exists) + thin CLI |
| **Agent protocol** | MCP tools, schemas, JSON APIs | TypeScript or Python |
| **Agent behavior** | SKILL.md | Markdown (+ optional shell) |

Do **not** rewrite host automation in Node/Python unless necessary. Wrap it.

---

## Chosen option — Bash host + Python CLI/MCP **(locked for Plan B)**

### Layout

```text
scripts/                 # bash: install-wakes, keepalive runner, plist helpers
src/agent_pulse/         # Python package
  cli.py                 # pulse CLI entry
  mcp_server.py          # stdio MCP server
  core/                  # jobs, status, call bash runners
  __main__.py
pyproject.toml           # package + scripts: pulse, pulse-mcp
skills/agent-pulse/      # SKILL.md
```

### Why Python for CLI + MCP

- Excellent official **MCP Python SDK**  
- Strong for job policy, tests (`pytest`), packaging (`uv` / `pipx`)  
- Agents often generate Python; easy to script against  
- One language for product layer (CLI + MCP + unit tests)  

### Why keep Bash for host

- Already production-hardened for this Mac use case  
- launchd wants shell entrypoints  
- Zero extra runtime for low-level wake/install scripts  

### Tradeoffs

| + | − |
|---|---|
| One high-level language for agent API | Python 3.11+ required on user machine |
| Great testing | Still two “tiers” (bash host + python) |
| Reuse existing scripts | Must keep CLI contract stable |

---

## Alternatives considered (not chosen for v1)

### TypeScript CLI + MCP

- Strong MCP TS SDK / npm story  
- Rejected for v1: product owner chose **Python first**  
- Can revisit later for packaging only if needed  

### Bash only (CLI + skill, no MCP)

- Fastest spike  
- Acceptable only as a temporary B1 shim; target is Python CLI  

### Go / Rust rewrite

- Overkill for plist + subprocess orchestration  
- Revisit only if a single static binary becomes a hard requirement

---

## MCP implementation notes

| Topic | Guidance |
|-------|----------|
| SDK | **Python `mcp`** (official) — locked for v1 |
| Transport | **stdio** local first |
| Tool count | **5–8** tools max (context cost) |
| Descriptions | Write for LLM routing (“Use when agent needs host wake/schedule”) |
| Errors | Structured JSON + non-zero exit from CLI underneath |
| Security | Tools that schedule shell jobs need allowlists / confirm flags |
| Spec | Pin SDK; don’t chase every MCP spec day-one |

### Suggested tool names (stable)

```text
pulse_status
pulse_doctor
pulse_schedule_list
pulse_schedule_upsert
pulse_schedule_remove
pulse_wake_ensure
pulse_ping
```

Map 1:1 to CLI subcommands where possible (agents and humans share mental model).

---

## CLI packaging options (Python-first)

| Method | Pros | Cons |
|--------|------|------|
| `uv tool install` / `pipx install agent-pulse` | Clean Python UX | Python required |
| `pip install -e .` from clone | Dev-friendly | Not end-user ideal |
| Shell installer + venv in `~/.agent-pulse` | Controlled deps | More install logic |
| Homebrew formula | Best Mac UX later | Overhead early |

**v1:** `pyproject.toml` entry points `pulse` and `pulse-mcp`; install via `uv`/`pipx` or project `install.sh` creating a venv.  
**v1.1:** optional Homebrew.

---

## Skill packaging

```text
skills/agent-pulse/
  SKILL.md           # name + description (routing) + instructions
  references/
    cli.md           # command reference (progressive load)
    job-schema.md    # JSON job model
```

Frontmatter essentials:

```yaml
---
name: agent-pulse
description: >-
  Use when scheduling host work, ensuring Mac wake before a run,
  checking keep-alive health, or attaching long-running agent jobs
  to local schedule/wake infrastructure. Prefer pulse CLI over
  hand-written launchd or cron.
---
```

---

## Testing stack

| Layer | Tool |
|-------|------|
| Bash scripts | `bats` or simple `tests/*.sh` |
| CLI JSON contract | golden JSON fixtures |
| MCP tools | SDK test helpers / integration with mock core |
| Policy logic (retries) | unit tests once extracted from bash |

Extract pure policy (retry classification) to testable functions when core grows.

---

## Runtime layout (Plan B)

```text
~/.agent-pulse/
  config.toml          # user config (no secrets in git)
  jobs/                # job definitions (JSON)
  state/               # last-success, locks
  logs/
  generated/           # rendered launchd plists
  workspace/           # sandbox cwd for keepalive agent
```

Migrate from `~/.claude-warmup` with `pulse install --migrate`.

---

## Decision (locked)

**Plan B v1 stack = Python for CLI + MCP; Bash for host adapters.**

| Component | Build with |
|-----------|------------|
| Host adapters | **Bash** (current scripts: launchd, pmset, keepalive runner) |
| CLI (`pulse`) | **Python 3.11+** |
| MCP server | **Python** official `mcp` SDK (stdio) |
| Agent skill | **SKILL.md** markdown package |
| Config | **TOML or JSON** in `~/.agent-pulse` |
| Packaging | `uv` / `pipx` / `pyproject.toml` first; brew later |
| TypeScript / Rust / Go | **Not for v1** |

### Why Python (product decision)

- One high-level language for CLI + MCP + tests  
- Fast iteration on job policy and JSON contracts  
- Strong `mcp` Python SDK  
- Host OS work stays in battle-tested Bash (no rewrite)  

### Why not TypeScript (for now)

- Still valid for MCP, but team chose Python first  
- Can add a thin TS client later if needed — not required  

**Do not** pick a heavy agent framework (LangChain, etc.) for the host engine. Frameworks consume MCP; agent-pulse **is** the MCP/server side.
