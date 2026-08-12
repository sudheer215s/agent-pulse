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

## Option 1 — Bash core + TypeScript MCP (recommended)

### Layout

```text
scripts/          # bash: install, schedule-wakes, keepalive job (current)
src/cli/          # TypeScript: pulse CLI (or keep bash CLI v1)
src/mcp/          # TypeScript: @modelcontextprotocol/sdk stdio server
skills/           # SKILL.md packages
```

### Why TypeScript for MCP

- Official **Tier-1** MCP SDK, largest ecosystem, strong types for tool schemas  
- Easy packaging: `npx`, npm bin `pulse-mcp`  
- Same language if later adding a small local HTTP health endpoint  
- Aligns with many example MCP servers in the wild  

### Why keep Bash for host

- Already production-hardened for this Mac use case  
- launchd wants shell entrypoints  
- Zero runtime dependency for install/doctor on a clean Mac  

### Tradeoffs

| + | − |
|---|---|
| Best MCP DX | Need Node for MCP path |
| Clear split | Two languages to maintain |
| Reuse existing scripts | Must keep CLI contract stable |

---

## Option 2 — Python core + MCP

### Why consider

- Excellent MCP Python SDK  
- Strong for later “job runner” logic, tests, packaging (`pipx` / `uv`)  
- Good for agents that generate Python to call tools  

### Tradeoffs

| + | − |
|---|---|
| One high-level language for core+MCP | Still need bash/plists for launchd |
| Great testing (pytest) | Python version management on user Macs |
| | Slightly less “default” for Claude Code users than bash+npm |

**Use if:** team prefers Python and wants heavy core logic in one place.

---

## Option 3 — Bash only (CLI + skill, no MCP yet)

### Why

- Fastest path to “agent attach” via skill + Bash  
- No Node/Python required for v1  

### Tradeoffs

| + | − |
|---|---|
| Minimal deps | Weak multi-agent story until MCP |
| Simple | JSON APIs hand-rolled |

**Acceptable for B1–B2;** add MCP in B3 without blocking skill attach.

---

## Option 4 — Full rewrite in Go/Rust

### Why not for now

- Overkill for plist generation + subprocess orchestration  
- Slower iteration; no strong need for a single static binary yet  

Revisit only if distribution demands a single binary and bash becomes unmaintainable.

---

## MCP implementation notes

| Topic | Guidance |
|-------|----------|
| SDK | TypeScript `@modelcontextprotocol/sdk` **or** Python `mcp` — pick one for v1 |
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

## CLI packaging options

| Method | Pros | Cons |
|--------|------|------|
| Shell installer copies to `~/.agent-pulse` + symlink `~/bin/pulse` | Simple, matches current install.sh | PATH management |
| npm global `agent-pulse` bin | Familiar for JS users | Node required |
| Homebrew formula | Best Mac UX later | Overhead early |
| `uv`/`pipx` if Python | Clean Python UX | Python required |

**v1:** installer puts binaries/scripts on PATH via `~/.local/bin` or documented symlink.  
**v1.1:** optional npm or brew.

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

## Recommendation summary

| Component | Build with |
|-----------|------------|
| Host adapters | **Bash** (current scripts, cleaned) |
| CLI | **Bash v1** → optional TS later |
| MCP server | **TypeScript** + official SDK (stdio) |
| Agent skill | **SKILL.md** markdown package |
| Config | **TOML or JSON** in `~/.agent-pulse` |
| Package manager | Installer script first; brew/npm later |

**Do not** pick a heavy agent framework (LangChain, etc.) for the host engine. Frameworks consume MCP; agent-pulse **is** the MCP/server side.
