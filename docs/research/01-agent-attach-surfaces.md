# Agent attach surfaces

How coding agents discover and use external capabilities in 2025–2026, and what that means for **agent-pulse**.

---

## Goal of this layer

Agents should be able to:

1. **Schedule** work (when / how often / after wake)  
2. **Ensure wake** (host will be usable at that time)  
3. **Observe health** (last success, failures, next run)  
4. Optionally **fire a keep-alive** (Claude ping or generic job)

Without re-implementing launchd/pmset or owning the host OS.

---

## Surface A — MCP (Model Context Protocol)

### What it is

Open standard for connecting AI agents to tools and data. Agents list tools, pick one, call with JSON args, get structured results. De facto integration bus for agent tooling since late 2024; ecosystem of thousands of servers; Tier-1 SDKs (TypeScript, Python, etc.) track the current spec (including 2026-07-28 updates).

### Why it fits agent-pulse

| Need | MCP fit |
|------|---------|
| Multi-agent (Claude, Grok, Cursor, others) | One server, many clients |
| Structured actions | Tools with schemas (`schedule`, `status`, `wake`) |
| Discoverability | Agent “sees” tools without reading a long README |
| Attach once | User configures MCP server; all sessions inherit |

### Strengths

- Language-agnostic protocol  
- Strong industry adoption (GitHub, AWS, agent frameworks)  
- Clear tool/resource/prompt primitives  
- Works beyond Claude-only  

### Weaknesses / risks

- Tool definitions cost **context tokens** if many tools are always listed  
- Local OS control (pmset/launchd) still needs a **privileged host process**; MCP is only the front door  
- Auth/security: host-level tools can be dangerous if over-permissioned  
- Spec evolution (session model, extensions) — pin SDK versions  

### Anthropic note (2025)

Agents scale better when they **write code that calls tools** rather than stuffing hundreds of tool schemas into every turn. For agent-pulse, keep the tool set **small** (5–8 tools), not dozens.

### Transports relevant to us

| Transport | Use case |
|-----------|----------|
| **stdio** | Local install: Claude Code / Grok spawn `pulse-mcp` |
| **HTTP / SSE** (if needed later) | Remote host control — out of scope for v1 |

**v1 recommendation:** stdio MCP server wrapping local CLI/core.

---

## Surface B — Agent Skills (`SKILL.md`)

### What it is

Filesystem packages: folder + `SKILL.md` (YAML frontmatter + instructions), optional scripts/references. Progressive loading: only name/description until invoked. Open **Agent Skills** pattern used by Claude Code; similar locations exist across tools (e.g. `.claude/skills/`, `.agents/skills/`).

### Claude Code locations

| Path | Scope |
|------|--------|
| `~/.claude/skills/` | Personal, all projects |
| `.claude/skills/` | Project, shareable via git |

### Why it fits agent-pulse

| Need | Skill fit |
|------|-----------|
| Teach *when* to use pulse | Description = routing rule |
| Teach *how* (CLI commands) | Body = playbook |
| Low install friction | Copy folder; no long-running server required |
| Claude-first attach | Matches primary agent today |

### Skills vs MCP (both useful)

| | Skills | MCP |
|--|--------|-----|
| Role | **Behavior** — when/how to act | **Capability** — callable tools |
| Load cost | Progressive | Tool schemas always listed (if server on) |
| Multi-client | Format portable; discovery varies | Protocol-native multi-client |
| OS control | Via Bash → CLI | Via tool handlers → same CLI |

**Community framing:** MCP connects data/tools; Skills teach what to *do* with them. They **compound**.

### Weaknesses

- Agent may forget to invoke skill (mitigate: short `CLAUDE.md` reminder)  
- Not a substitute for structured tools in multi-agent MCP hosts  
- Claude-centric unless mirrored to other skill dirs  

**v1 recommendation:** ship `agent-pulse` skill that routes schedule/wake/status work to the `pulse` CLI (and later MCP).

---

## Surface C — CLI (contract for humans + agents)

### Why still required

- Skills/MCP should not reimplement host logic  
- Agents already have Bash; CLI is universal  
- Debuggable: `pulse doctor` without an LLM  
- Single source of truth for install/uninstall  

### Design rules for agent-usable CLI

| Rule | Reason |
|------|--------|
| **Stable JSON** (`--json`) | Agents parse reliably |
| **Exit codes** 0 success / non-zero fail | Scriptable |
| **Idempotent install** | Safe re-run |
| **No interactive prompts** by default | Agents hang on TTY questions |
| **Small surface** | status, doctor, schedule, wake, ping, uninstall |

Example shape:

```text
pulse status [--json]
pulse doctor [--json]
pulse schedule list|add|remove [--json]
pulse wake ensure [--before 120] [--json]
pulse ping [--json]
pulse install | uninstall
```

**v1 recommendation:** **Python CLI** is the **core API**; MCP (Python) and Skills are adapters. Host runners stay Bash.

---

## Surface D — Hooks / launchd (not agent-facing)

Existing stack (LaunchAgents, LaunchDaemon, pmset) remains the **host adapter**. Agents never edit plists directly; core generates them.

---

## Surface E — Other agent ecosystems (later)

| Ecosystem | Attach path |
|-----------|-------------|
| Grok / MCP clients | Same MCP server |
| OpenAI Codex | Skills dir + CLI; MCP if client supports |
| Cursor | MCP + rules; optional skill mirror |
| Custom swarms | CLI subprocess or MCP |

Do **not** build Cursor-specific code in v1.

---

## Attachment model (target architecture)

```text
  Claude Code          Grok / other MCP host
       │                        │
       │ skill (when/how)       │
       ▼                        ▼
  ┌─────────┐            ┌─────────────┐
  │  skill  │───────────►│  MCP server │  (optional same process)
  └────┬────┘            └──────┬──────┘
       │                        │
       └──────────┬─────────────┘
                  ▼
           ┌────────────┐
           │ pulse CLI  │  ← stable contract
           └─────┬──────┘
                 ▼
           ┌────────────┐
           │ pulse core │  jobs, retries, policy
           └─────┬──────┘
                 ▼
           ┌────────────┐
           │ host macOS │  launchd, pmset, caffeinate
           └────────────┘
```

---

## Ranking for agent-pulse v1

| Priority | Surface | Role |
|----------|---------|------|
| P0 | CLI + JSON | Contract + reliability core wrapper |
| P1 | Claude Skill | Primary agent attach (behavior) |
| P2 | MCP stdio | Multi-agent / Grok attach |
| P3 | Plugin marketplace packaging | Distribution polish |

---

## Sources (indicative)

- Model Context Protocol docs / 2026-07-28 spec announcements  
- Anthropic: Code execution with MCP (tool-scale / context cost)  
- Anthropic Agent Skills / Claude Code skills (`SKILL.md`, progressive loading)  
- agentskills.io-style open skill format notes (cross-tool)  
- Industry MCP server ecosystem (GitHub, AWS, community servers)  
