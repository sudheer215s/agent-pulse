# Recommendations (research → build)

---

## Product stance

Build **agent-pulse** as an **attachable host layer**, not a standalone lifestyle product.

- **Primary users of the API:** agents  
- **Primary users of install/doctor:** humans (once)  
- **First workload:** Claude keep-alive (current system)  
- **Public name:** agent-pulse  
- **Runtime (Plan B):** migrate toward `~/.agent-pulse`

---

## Attach order

| Order | Deliverable | Why |
|-------|-------------|-----|
| 1 | **Python CLI + JSON** | Universal agent interface |
| 2 | **Claude Skill** | Behavior attach for main agent |
| 3 | **Python MCP stdio server** | Multi-client (Grok, etc.) |
| 4 | Generic jobs beyond keepalive | Real “schedule anything” layer |

---

## Stack **(locked)**

| Piece | Choice |
|-------|--------|
| Host automation | **Bash** (evolve current scripts) |
| CLI | **Python 3.11+** `pulse` |
| MCP | **Python** official `mcp` SDK (stdio) |
| Skill | `SKILL.md` package in repo |
| Config | TOML/JSON under `~/.agent-pulse` |
| Job store | JSON files v1 |
| Packaging | `pyproject.toml` + `uv` / `pipx` |
| TypeScript / Rust / Go | **Not for v1** |

**Avoid:** rewriting host layer in a framework; large tool menus; cloud-first; second high-level language.

---

## Implementation path (summary)

See full plan: [../PLAN-B.md](../PLAN-B.md)

```text
B0  Contract freeze (schema + tools)          ← docs only
B1  Python CLI + runtime rename + job wrapper ← code
B2  Claude Skill attach                       ← code
B3  Python MCP server (stdio)                 ← code
B4  Generic schedule kinds                    ← code
B5  Multi-agent polish / brew / uv publish    ← later
```

---

## Tooling checklist for B1–B3

- [ ] `pulse` on PATH  
- [ ] `--json` on all read commands  
- [ ] Job file for default keepalive  
- [ ] Skill installed to `~/.claude/skills/agent-pulse`  
- [ ] MCP config snippet in README for Claude/Grok  
- [ ] Doctor checks: claude binary, launchd loaded, last success age, workspace cwd  

---

## Risks

| Risk | Mitigation |
|------|------------|
| Context bloat from MCP tools | ≤ 8 tools, sharp descriptions |
| Agents edit plists directly | Skill forbids it; only pulse CLI |
| Privilege (pmset) | Separate install; doctor explains sudo |
| Scope creep to SaaS | Explicit non-goals in PLAN-B |

---

## Success for “attachable”

An agent can say (or tool-call):

> Ensure the host will wake and run keep-alive; if unhealthy, run doctor and report.

…and complete that **without** writing launchd XML or knowing pmset.
