# Competitors and patterns

Not full market research — patterns agent-pulse should copy or avoid.

---

## Pattern: OS schedulers

| Tool | Role | Gap vs agent-pulse |
|------|------|---------------------|
| cron / launchd | Time triggers | No agent API, no wake policy productized, no keep-alive semantics |
| pmset | Power wake | Manual; not agent-callable as a product |
| launchd calendar | Reliable Mac jobs | Plist editing hostile to LLMs |

**Insight:** Own the **policy + agent API**; keep OS as adapter.

---

## Pattern: MCP servers for devtools

Examples in ecosystem: GitHub MCP, cloud provider MCPs, DB MCPs, browser/scraping MCPs.

| Shared trait | Apply to agent-pulse |
|--------------|----------------------|
| Small tool set, clear names | status / schedule / wake |
| Schema-first inputs | job JSON |
| Local stdio for machine-local tools | yes |
| Dangerous tools gated | shell job allowlist |

agent-pulse is closer to **“local ops MCP”** than “data MCP.”

---

## Pattern: Agent Skills

Reusable playbooks (`SKILL.md`) for Claude Code and increasingly other agents.

| Shared trait | Apply |
|--------------|--------|
| Description = router | “when scheduling host work / wake / keep-alive health” |
| Progressive disclosure | CLI ref in `references/` |
| Complements MCP | skill says *use* pulse; MCP/CLI *is* pulse |

---

## Pattern: Keep-alive / warm pools

Cloud: warm serverless, connection pools.  
Local agents: people reinvent cron + curl to LLM APIs.

| Existing approaches | Problem |
|---------------------|---------|
| GitHub Actions ping | Needs API key; fails for Pro OAuth-only; not host-wake |
| Simple launchd curl | Silent fail; no catch-up; TCC if cwd wrong |
| Always-on GUI app | Heavy; not agent-addressable |

**Differentiation:** agent-addressable + host wake + reliability contract + Mac agent workflow.

---

## Pattern: “Code mode” for tools

Anthropic and community: agents write code to call tools to save context when tool count is large.

**Implication:** Even with MCP, keep tools few; document CLI for scripted batches.

---

## Non-competitors (do not try to beat)

- Full agent frameworks (LangGraph, Crew, etc.) — they *call* MCP  
- Cloud agent hosts — different trust boundary  
- Claude Code itself — we attach *to* it  

---

## Positioning statement

> **agent-pulse** is local scheduling & wake infrastructure for AI coding agents.  
> First plugin: Claude keep-alive. Interface: CLI + Skill + MCP.  
> Not a chat app. Not a cloud runner.
