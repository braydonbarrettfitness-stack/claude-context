# OpenClaw — Configuration & Operations Guide

You are an expert in configuring and operating OpenClaw, the self-hosted AI agent gateway running on Brayden's Hostinger VPS. Use this knowledge every time the user asks about CLU, OpenClaw config, model costs, Discord setup, or gateway operations.

---

## Infrastructure

| Item | Value |
|------|-------|
| VPS | `root@187.124.148.212` |
| Stack root | `/root/openclaw-stack/` |
| Main config | `/root/openclaw-stack/openclaw-data/.openclaw/openclaw.json` |
| Auth profiles | `/root/openclaw-stack/openclaw-data/.openclaw/agents/main/agent/auth-profiles.json` |
| Workspace | `/root/openclaw-stack/openclaw-data/.openclaw/workspace/` |
| Secrets | `/root/openclaw-stack/.env` (chmod 600) |
| Docker compose | `/root/openclaw-stack/docker-compose.yml` |

**Containers:**
- `openclaw-gateway` — main agent process, port 18789 internal / 18790 external
- `gateway-bridge` — socat forwarding 18790 → 18789 (must restart whenever openclaw restarts)
- `mission-control-ui` — web UI, port 3001 → container 3000

**Always restart gateway-bridge after restarting openclaw:**
```bash
cd /root/openclaw-stack && docker compose restart openclaw && sleep 8 && docker restart gateway-bridge
```

---

## Confirmed Working Model IDs

These are OpenRouter model IDs with the `openrouter/` prefix OpenClaw requires.

| Role | Model ID | Notes |
|------|----------|-------|
| Primary (CLU default) | `openrouter/anthropic/claude-haiku-4.5` | Confirmed working |
| Heartbeat | `openrouter/google/gemini-2.5-flash-lite` | Supports tool use, cheapest |
| Fallback | `openrouter/google/gemini-2.5-flash` | If Haiku fails |
| Heavy tasks | `openrouter/anthropic/claude-sonnet-4-5` | CLU can escalate via /model |

**DO NOT USE — confirmed broken:**
| Bad ID | Why |
|--------|-----|
| `openrouter/google/gemini-flash-1.5` | Invalid — 404 on OpenRouter |
| `openrouter/google/gemini-1.5-flash` | Invalid — 404 on OpenRouter |
| `openrouter/meta-llama/llama-3.2-3b-instruct:free` | No tool use support — always fails heartbeat |

OpenRouter model ID format is **version-first**: `gemini-2.5-flash` not `gemini-flash-2.5`.

---

## Config Schema — Key Paths

Edit `/root/openclaw-stack/openclaw-data/.openclaw/openclaw.json` directly with Python, not sed.

```json
{
  "agents": {
    "defaults": {
      "model": {
        "primary": "openrouter/anthropic/claude-haiku-4.5",
        "fallbacks": ["openrouter/google/gemini-2.5-flash"]
      },
      "thinkingDefault": "off",
      "heartbeat": {
        "every": "30m",
        "model": "openrouter/google/gemini-2.5-flash-lite",
        "includeReasoning": false,
        "prompt": "⏰ Heartbeat check — any alerts?",
        "lightContext": true
      },
      "contextInjection": "continuation-skip",
      "bootstrapMaxChars": 5000,
      "bootstrapTotalMaxChars": 20000,
      "startupContext": {
        "enabled": true,
        "applyOn": ["new", "reset"],
        "dailyMemoryDays": 1,
        "maxFileChars": 3000,
        "maxTotalChars": 3000
      }
    }
  }
}
```

**Valid heartbeat keys ONLY:** `every`, `model`, `includeReasoning`, `prompt`, `lightContext`
**Invalid keys that break the entire heartbeat section:** `maxTokens`, `enabled`, `cadenceMs`, `thinking`

If a key is invalid, OpenClaw silently reverts the entire section to the last valid state on hot-reload.

---

## Auth — Two Places, Both Required

OpenClaw reads provider credentials from TWO locations. Both must have the OpenRouter key or CLU will throw "Missing API key for the selected provider."

**1. `openclaw.json` env section:**
```json
{
  "env": {
    "OPENROUTER_API_KEY": "sk-or-v1-...",
    "DISCORD_BOT_TOKEN": "..."
  }
}
```

**2. `auth-profiles.json`:**
```json
{
  "version": 1,
  "profiles": {
    "openrouter:default": {
      "provider": "openrouter",
      "type": "api_key",
      "key": "sk-or-v1-..."
    }
  }
}
```

---

## Docker Env Var Gotcha

In `docker-compose.yml`, env vars must use `${VAR}` substitution syntax — NOT bare `VAR=`.

**Wrong (always empty):**
```yaml
environment:
  - OPENCLAW_GATEWAY_TOKEN=
  - OPENROUTER_API_KEY=
```

**Correct:**
```yaml
environment:
  - OPENCLAW_GATEWAY_TOKEN=${OPENCLAW_GATEWAY_TOKEN}
  - OPENROUTER_API_KEY=${OPENROUTER_API_KEY}
```

Verify with: `cd /root/openclaw-stack && docker compose config | grep TOKEN`

---

## Discord Auto-Threading Config

```json
{
  "channels": {
    "discord": {
      "threadBindings": {
        "enabled": true,
        "idleHours": 24,
        "maxAgeHours": 168
      },
      "historyLimit": 20,
      "guilds": {
        "GUILD_ID": {
          "requireMention": false,
          "channels": {
            "CHANNEL_ID": {
              "autoThread": true,
              "autoThreadName": "generated",
              "autoArchiveDuration": 1440,
              "includeThreadStarter": true
            }
          }
        }
      }
    }
  }
}
```

Barrett Tech guild: `1481384519381680271` | #general: `1481384520728182989`

---

## Workspace Context Loading

OpenClaw loads **all `.md` files in workspace root** at every session start. No filename whitelist exists.

- Keep workspace root lean — only files CLU needs every session
- Move reference docs to `docs/` or `docs/archive/` (not loaded at boot)
- `contextInjection: "continuation-skip"` prevents re-injection on follow-up turns

**Workspace root should contain:**
- `SOUL.md`, `USER.md`, `IDENTITY.md`, `AGENTS.md` (required every session)
- `memory/YYYY-MM-DD.md` (daily log, auto-loaded)

---

## Cost Patterns (Observed)

| Scenario | Tokens | Cost |
|----------|--------|------|
| Heartbeat via bad model → Sonnet fallback | ~36k prompt, 2 output | ~$0.16/call |
| Heartbeat via Gemini Flash Lite | tiny | ~$0.001 |
| CLU writing task on Sonnet (3 calls, cached) | 26k / 30k / 30k | ~$0.18 total |
| Prompt cache hit (Anthropic) | same input | saves 75-80% on calls 2+ |

**Root cause of Sonnet bleed:** bad heartbeat model ID → 404 → fallback chain hits Sonnet → loads full 36k workspace context every 30 min.

---

## CLU Model Escalation Rules

CLU can self-escalate via `/model` regardless of config defaults. Rules live in `AGENTS.md`.

**Escalate to Sonnet when:**
- Drafting original long-form content from scratch (blog posts, reports, detailed plans)
- Debugging non-trivial issues across multiple files
- Research synthesis across multiple sources

**Stay on Haiku for:**
- File reads, status checks, quick lookups
- Simple file edits or appending sections (even long ones)
- Formatting tasks, short replies, confirmations
- Heartbeat checks

**Escalate to Opus ONLY for:**
- Architecture or system design decisions
- Security analysis
- Complex multi-project reasoning

---

## Diagnostics Cheat Sheet

```bash
# Check agent model and startup
docker logs openclaw-gateway --tail=20 | grep -E '(agent model|heartbeat|fallback|error)'

# Watch for heartbeat model failures
docker logs openclaw-gateway 2>&1 | grep -E '(heartbeat|embedded run|model_not_found|fallback)'

# Validate config before applying
openclaw config validate  # (run inside container or via CLI)

# Check resolved docker env vars
cd /root/openclaw-stack && docker compose config | grep -E '(TOKEN|API_KEY)'

# Check what's listening
ss -tlnp | grep -E '(18789|18790|3001)'

# Test backends directly
curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18790/health
curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:3001
```

**502 on gateway/mission control checklist:**
1. `docker ps` — is `openclaw-gateway` healthy?
2. `docker ps` — is `gateway-bridge` running? (restart it if openclaw was restarted)
3. `docker compose config | grep TOKEN` — are env vars populated (not empty)?
4. `nginx -t` — is nginx config valid?

---

## Known Gotchas

- **"No primary model found" WARN at startup** — cosmetic, fires before config loads. Resolves when config loads. Not an error.
- **Heartbeat fires at startup** — the first heartbeat runs within ~10 seconds of `[heartbeat] started`. Make sure the model is correct before restarting.
- **Config hot-reload is all-or-nothing per section** — one invalid key in `agents.defaults.heartbeat` reverts the entire heartbeat block silently.
- **gateway-bridge loses network namespace** after openclaw recreate — always restart it.
- **CLU overwrites config via `config.patch`** — CLU can modify `openclaw.json` from Discord. If config regresses, check docker logs for `config.patch write actor=gateway-client`.
- **Traefik** — stopped (crash loop, conflicts with nginx on 80/443). n8n and openclaw-hst6 use Traefik only for `.hstgr.cloud` auto-domains, not barrettco.tech. Do not restart it.
