# Plan B — Implementation path (agent-attachable layer)

**Product:** [agent-pulse](https://github.com/sudheer215s/agent-pulse)  
**Stance:** Host scheduling & wake **layer for agents**, not a standalone chat product.  
**Research base:** [docs/research/](./research/README.md)

---

## North star

Agents attach to agent-pulse to:

1. **Schedule** jobs on the host  
2. **Ensure wake** before those jobs  
3. **Observe** health / last success  
4. Run **keep-alive** (Claude first) under a reliability contract  

Humans run `install` / `doctor` once. Day-to-day is agent-driven.

## Stack lock (v1)

| Layer | Technology |
|-------|------------|
| Host adapters (launchd, pmset, keepalive runner) | **Bash** |
| CLI (`pulse`) + job core | **Python 3.11+** |
| MCP server | **Python** (`mcp` SDK, stdio) |
| Agent skill | **SKILL.md** |
| Packaging | `pyproject.toml`, `uv` / `pipx` |

**Not for v1:** TypeScript, Rust, Go. See [research/02-tooling-stack.md](./research/02-tooling-stack.md).

---

## Architecture (target)

```text
 Skills (when/how)  +  MCP tools (callable)  +  CLI (contract)
                         │
                    pulse core (jobs, retries, policy)
                         │
                    host adapters (launchd, pmset, caffeinate, sandbox)
```

---

## Implementation phases

### B0 — Contract freeze *(docs — first)*

**Path in repo**

| Artifact | Path |
|----------|------|
| Research | `docs/research/*` |
| This plan | `docs/PLAN-B.md` |
| Job schema draft | `docs/research/03-features-and-job-model.md` |
| Tool list | same + `docs/contracts/` *(create in B0 completion)* |

**Deliverables**

- [x] Research on attach surfaces & stack (`docs/research/`)  
- [ ] Freeze v1 job JSON schema file: `docs/contracts/job.schema.json`  
- [ ] Freeze v1 CLI/MCP command list: `docs/contracts/agent-api.md`  

**Exit:** schema + API list reviewed; no more renaming tools casually.

---

### B1 — Python CLI + runtime rename

**Path in repo**

| Artifact | Path |
|----------|------|
| Package | `src/agent_pulse/` (Python) |
| CLI entry | `src/agent_pulse/cli.py` → console script `pulse` |
| pyproject | `pyproject.toml` |
| Bash host | `scripts/` (runners, wakes, plist helpers) |
| Lib (bash) | `scripts/lib.sh` |
| Install | `scripts/install.sh` + `pipx`/`uv` install of package |
| Jobs default | `jobs/claude-keepalive.json` (template) |
| Runtime | `~/.agent-pulse/` (migrate from `~/.claude-warmup`) |

**Deliverables**

- [ ] Python package `agent-pulse` with `pulse status|doctor|ping|install|uninstall` + `--json`  
- [ ] CLI orchestrates existing bash runners (no full bash rewrite)  
- [ ] Default job = current Claude keepalive behavior  
- [ ] Migrate state from `~/.claude-warmup` if present  
- [ ] Render launchd from templates into `~/.agent-pulse/generated/`  
- [ ] Keep sandbox workspace for Claude cwd  
- [ ] `pytest` smoke for status JSON shape  

**Exit:** human or agent can `pulse doctor` and `pulse ping` without knowing old script names.

---

### B2 — Claude Skill attach

**Path in repo**

| Artifact | Path |
|----------|------|
| Skill | `skills/agent-pulse/SKILL.md` |
| CLI reference | `skills/agent-pulse/references/cli.md` |
| Install hook | `pulse install` copies skill → `~/.claude/skills/agent-pulse` |

**Deliverables**

- [ ] Skill description routes schedule/wake/health intents to `pulse`  
- [ ] Forbids hand-written launchd/pmset  
- [ ] Document in README “Agent attach (Claude)”  

**Exit:** Claude Code uses pulse for keep-alive/schedule questions without re-deriving cron.

---

### B3 — Python MCP server attach

**Path in repo**

| Artifact | Path |
|----------|------|
| MCP module | `src/agent_pulse/mcp_server.py` |
| SDK | Python official `mcp` |
| Bin | console script `pulse-mcp` (stdio) |
| Config example | `docs/examples/mcp-claude.json`, `mcp-grok.json` |

**Tools (stable names)**

```text
pulse_status
pulse_doctor
pulse_schedule_list
pulse_schedule_upsert
pulse_schedule_remove
pulse_wake_ensure
pulse_ping
```

Each tool calls the **same Python core** as the CLI (not a second implementation).

**Exit:** Grok/Claude MCP client can list tools and call `pulse_status`.

---

### B4 — Generic schedule kinds

**Path in repo**

| Artifact | Path |
|----------|------|
| Job runners | `scripts/runners/keepalive.sh`, `shell.sh`, … |
| Schema | `docs/contracts/job.schema.json` extended |

**Kinds**

- `keepalive` (existing)  
- `shell` (allowlisted)  
- `webhook` (optional)  

**Exit:** agent can upsert a non-Claude daily job safely.

---

### B5 — Distribution polish *(later)*

- Publish to PyPI / `uv tool install agent-pulse`  
- Optional Homebrew formula  
- `pulse` manpage / `--help` polish  
- CI: schema validate + shellcheck + `pytest` + MCP smoke  
- Optional: rename LaunchAgent labels from `com.claude.warmup.*` → `com.agentpulse.*`

---

## Dependency order

```text
B0 ──► B1 ──► B2
         └──► B3 (can parallelize after B1)
                └──► B4 ──► B5
```

B2 and B3 both require B1 CLI/core. B2 is thinner; ship B2 before B3 if time-constrained.

---

## Non-goals (until explicit revisit)

- Cloud multi-tenant control plane  
- Windows/Linux host adapters (document Mac-first)  
- Unrestricted remote shell API  
- Replacing system-wide cron for non-agent workloads  

---

## Mapping research → build

| Research doc | Feeds phase |
|--------------|-------------|
| `01-agent-attach-surfaces.md` | B2, B3 |
| `02-tooling-stack.md` | B1, B3 stack choices |
| `03-features-and-job-model.md` | B0 schema, B1–B4 features |
| `04-competitors-and-patterns.md` | positioning, non-goals |
| `05-recommendations.md` | priority order |

---

## Immediate next coding step (after research)

1. Add `docs/contracts/job.schema.json` + `docs/contracts/agent-api.md` (finish B0).  
2. Start B1: scaffold `pyproject.toml` + `src/agent_pulse/` Python CLI wrapping existing bash runners with `--json` status/doctor/ping.  

Do **not** start MCP until CLI contract is stable.
