# Features and job model

What agent-pulse should expose so agents can schedule and wake without owning the OS.

---

## Product one-liner

**Host-side pulse engine + agent API:** schedule work, ensure wake, observe health, run keep-alive — attachable by any agent that can call CLI or MCP.

---

## Feature groups

### F1 — Health & observability (must)

| Feature | Agent value |
|---------|-------------|
| Last success / fail + reason | Decide whether to retry or alert user |
| Next scheduled fire | Plan work around slots |
| Doctor (install, binary, permissions, daemon) | Self-heal setup |
| Logs tail (bounded) | Debug without reading launchd |

### F2 — Keep-alive (v1 built-in job)

| Feature | Notes |
|---------|--------|
| Claude CLI ping | Current warmup behavior |
| Sandbox cwd | Avoid TCC / root project |
| Retries 5m/15m/30m | Configurable |
| Alert on final fail | Notification |
| Model selection | Default haiku-class |

This is **one job kind**, not the whole product.

### F3 — Schedule (core attach surface)

| Feature | Notes |
|---------|--------|
| List jobs | Agent inventory |
| Upsert job | id + schedule + kind + payload |
| Remove job | By id |
| Calendar times and/or interval | Match launchd capabilities v1 |
| Catch-up policy | If host was asleep / success too old |

### F4 — Wake (core attach surface)

| Feature | Notes |
|---------|--------|
| Ensure wake before slot (T−N sec) | pmset adapter |
| Refresh wake window (N days) | Current schedule-wakes |
| Safe re-sleep after job | Optional, policy-gated |

### F5 — Generic jobs (v1.5+)

| Kind | Payload |
|------|---------|
| `keepalive` | `{ "agent": "claude", "model": "..." }` |
| `shell` | `{ "command": "...", "cwd": "..." }` (allowlisted) |
| `webhook` | `{ "url": "...", "method": "POST" }` |

Agents schedule **jobs**; host runs them under policy.

### F6 — Explicit non-goals (v1)

- Cloud multi-tenant SaaS  
- Mobile push  
- Windows/Linux parity (document Mac-first)  
- Replacing system cron for all user tasks  
- Unrestricted remote code execution API without allowlist  

---

## Job schema (draft contract)

Stable JSON agents and MCP tools share:

```json
{
  "id": "claude-keepalive",
  "kind": "keepalive",
  "enabled": true,
  "agent": "claude",
  "schedule": {
    "type": "daily_times",
    "times": ["08:54", "14:00", "19:06", "00:12"],
    "timezone": "local"
  },
  "wake": {
    "enabled": true,
    "before_sec": 120
  },
  "retry": {
    "backoff_sec": [300, 900, 1800]
  },
  "catchup": {
    "max_success_age_sec": 28800,
    "check_interval_sec": 1800
  },
  "payload": {
    "model": "claude-haiku-4-5",
    "permission_mode": "dontAsk"
  },
  "notify": {
    "on_final_failure": true
  }
}
```

### Schedule types (evolution)

| type | v1 | Later |
|------|----|--------|
| `daily_times` | yes | — |
| `interval_sec` | yes (catch-up style) | — |
| `cron` | no | optional if portable parser added |

---

## MCP / CLI tool surface (draft)

| Tool / command | Input | Output |
|----------------|-------|--------|
| `status` | — | last run, next, jobs summary |
| `doctor` | — | checks + fix hints |
| `schedule_list` | — | jobs[] |
| `schedule_upsert` | job object | job id + ok |
| `schedule_remove` | id | ok |
| `wake_ensure` | before_sec?, job_id? | scheduled wakes summary |
| `ping` | job_id? | success/fail attempt result |

All support `--json` on CLI.

---

## Mapping from current implementation

| Today | Plan B job feature |
|-------|---------------------|
| `warmup.sh scheduled` | job `claude-keepalive` fire |
| `warmup.sh catchup` | catchup policy on same job |
| `schedule-wakes.sh` | `wake.enabled` + `wake_ensure` |
| LaunchAgents calendar | rendered from job schedule |
| LaunchDaemon 07:00 | wake window refresh job or system task |
| `last-status` / `last-success` | state/ |
| workspace sandbox | per-job or global workspace |

---

## Security features (required if agents schedule shell)

| Control | Purpose |
|---------|---------|
| Allowlist of binaries/paths for `shell` kind | Prevent arbitrary RCE via agent |
| No network bind by default | Local-only |
| Explicit `pulse install` for privilege | User consent for launchd/pmset |
| Secrets never in job JSON | Use env / keychain on host |

Keep-alive kind only needs Claude CLI + existing user auth.

---

## Success metrics (product)

| Metric | Target |
|--------|--------|
| Agent can schedule without writing plists | yes |
| Silent failure rate | ~0 (alert or FAILED status) |
| Install time | < 2 minutes |
| Tool count | ≤ 8 |
| Mac-only documented | honest |

---

## Open questions (research → product)

1. Should default job stay named `claude-keepalive` under product `agent-pulse`? **Yes.**  
2. Multi-user Mac? **v1 single console user.**  
3. Should MCP server auto-start via launchd? **Optional; usually client-spawned stdio.**  
4. Job store: files vs sqlite? **Files/JSON v1; sqlite if concurrent writers appear.**  
