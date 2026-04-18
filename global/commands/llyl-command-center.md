# LLYL Command Center — Project Context

You are working on the **LLYL Command Center**, a private internal web app for Braydon's online physique coaching business (Look Like You Lift). It is a personal ops dashboard — not customer-facing.

**Live URL:** https://command.barrettco.tech  
**VPS:** 187.124.148.212 — user: `claude`, password: `<REDACTED — see local .env or password manager>`  
**Project directory (local):** `C:/Users/brayd/Coding Stuff/llyl-command-center/`  
**Project directory (VPS):** `/var/www/llyl-command-center/`

---

## Tech Stack

| Layer | Choice |
|---|---|
| Runtime | Node.js + Express |
| Templating | EJS + express-ejs-layouts (layout: `views/layout.ejs`, body injected via `<%- body %>`) |
| Interactivity | HTMX (CDN, no build step) — partial page swaps, no React/Vue |
| CSS | Tailwind v3, compiled to `public/css/output.css` — built locally, uploaded via deploy script |
| Database | Notion (REST API via axios — NOT @notionhq/client SDK methods for DB operations due to v5 SDK limitations) |
| Process manager | PM2 (`ecosystem.config.js`) |
| Reverse proxy | Nginx + Let's Encrypt (Certbot) |
| Auth | express-session + session-file-store + bcryptjs, single admin user |

---

## Critical Config Rules

- `app.set('trust proxy', 1)` — required for secure cookies behind Nginx
- `req.session.save(cb)` — required before any redirect when using session-file-store
- Auth routes (`/login`, `/logout`) use `res.render(..., { layout: false })` — no layout wrapper
- Do NOT use `<% layout(false) %>` in EJS — not supported by express-ejs-layouts
- `@notionhq/client` v5 dropped `properties` from `databases.create()` — use axios REST API directly for all Notion DB operations
- Tailwind is a devDependency — never install devDeps on VPS; always pre-build CSS locally and upload separately

---

## Project File Map

```
server.js                     — Express entry point
ecosystem.config.js           — PM2 config
.env                          — All secrets (never commit)
routes/
  auth.js                     — GET/POST /login, /logout
  dashboard.js                — GET /, KPI partials, POST /focus /bank
  projects.js                 — Full project + task CRUD
  ideas.js                    — Idea inbox CRUD + status
  chat.js                     — Phase 4: Claude agent chat (SSE streaming)
  commands.js                 — Phase 5: N8N webhook buttons
middleware/
  auth.js                     — requireAuth middleware
services/
  notion.js                   — All Notion CRUD (focus, bank, projects, tasks, ideas)
  cache.js                    — In-memory TTL cache (60s default)
  stripe.js                   — Combined revenue from 2 Stripe accounts
  ghl.js                      — Active conversations + calls booked this week
  facebook.js                 — Ad spend yesterday + campaign health
views/
  layout.ejs                  — Base shell (nav, HTMX script, Tailwind)
  login.ejs                   — Standalone login (layout: false)
  dashboard.ejs               — Main dashboard
  projects.ejs                — Projects + tasks
  ideas.ejs                   — Idea inbox with filters
  chat.ejs                    — Phase 4: agent chat UI
  partials/
    kpi-month.ejs             — MTD pace bars (Stripe)
    kpi-revenue.ejs           — Yesterday revenue (Stripe)
    kpi-pipeline.ejs          — Active convos + calls booked (GHL)
    kpi-ads.ejs               — Ad spend + campaign status (Facebook)
    kpi-bank.ejs              — Bank balance (Notion, manual)
    projects-list.ejs         — Dashboard project widget
    projects-full-list.ejs    — Projects page list
    tasks-list.ejs            — Tasks per project
    ideas-list.ejs            — Dashboard idea widget
    ideas-full-list.ejs       — Ideas page list with status dropdowns
scripts/
  deploy.py                   — Full VPS deploy via paramiko (Python)
  setup.js                    — One-time Notion DB creation
```

---

## Environment Variables (.env)

```
NODE_ENV=production
PORT=3000
SESSION_SECRET=<REDACTED>

ADMIN_USER=admin
ADMIN_HASH=<REDACTED>

# Notion
NOTION_TOKEN=<REDACTED>
NOTION_KPI_DB_ID=3c7161e9-88d9-47b3-99a5-bb5d0a5e7a8c
NOTION_PROJECTS_DB_ID=2ab82752-93f1-4bde-9984-e0bfee08e9cf
NOTION_TASKS_DB_ID=a39f7f3c-81bc-4e66-afcc-bdc21c6c5afe
NOTION_IDEAS_DB_ID=7f537d18-d9eb-49e8-a346-ec3d0fe46f0a

# Stripe (2 accounts, combined)
STRIPE_SECRET_KEY_1=<REDACTED>
STRIPE_SECRET_KEY_2=<REDACTED>

# GoHighLevel (v2 API, Private Integration Token)
GHL_API_KEY=<REDACTED>
GHL_LOCATION_ID=B44FrBmJTwhhQer74ZKQ
GHL_CALENDAR_ID_CC=w3HOpu6EjAfH7rj1lrC8
GHL_CALENDAR_ID_SALES=aKcUAgV7r5WSn5vqYwF0

# Facebook Ads
FB_ACCESS_TOKEN=<REDACTED>
FB_AD_ACCOUNT_ID=190480061838591

# Anthropic (Phase 4)
ANTHROPIC_API_KEY=<REDACTED>

# N8N (Phase 5)
N8N_WEBHOOK_URL=
N8N_WEBHOOK_SECRET=

# Business config
MONTHLY_FLOOR=15000
MONTHLY_STRETCH=40000
MONTHLY_CLOSE_TARGET=6
```

---

## Build Phases

| Phase | Status | What |
|---|---|---|
| 1 | ✅ Done | Express foundation, auth, Nginx, SSL, deploy pipeline |
| 2 | ✅ Done | Notion CRUD — projects, tasks, ideas, focus, bank balance |
| 3 | ✅ Done | Live KPI data — Stripe (2 accounts), GHL, Facebook Ads, 60s cache |
| 4 | ⏳ Next | Claude agent chat with SSE streaming (`routes/chat.js`, `views/chat.ejs`) |
| 5 | ⏳ Pending | N8N webhook command buttons (`routes/commands.js`) |
| 6 | ⏳ Pending | Polish, mobile responsiveness, error hardening, final smoke test |

---

## How to Deploy

Run the deploy script from local:
```bash
cd "C:/Users/brayd/Coding Stuff/llyl-command-center"
python scripts/deploy.py
```

The script (paramiko-based, no sshpass):
1. Tarballs the app (excludes `node_modules`, `.env`, `sessions`, `logs`, `output.css`)
2. Uploads and extracts on VPS
3. Uploads `.env` and pre-built `output.css` separately
4. Runs `npm install --omit=dev`
5. Restarts PM2 with `ecosystem.config.js --env production`
6. Health-checks port 3000

Always build CSS before deploying if Tailwind classes changed:
```bash
npm run build:css
```

---

## Notion Service Notes

`services/notion.js` uses axios directly (not SDK) for all calls. Key helpers:
- `richText(str)` / `getRichText(prop)` — rich text property
- `getTitle(page)` / `getSelect(page, key)` / `getDate(page, key)` / `getNumber(page, key)`
- Archive (soft delete): `api.patch('/pages/{id}', { archived: true })`
- Ideas sorted by `created_time` descending
- Tasks filtered by Project relation, sorted by Due Date ascending

---

## KPI Services Notes

**Stripe (`services/stripe.js`):**
- Queries both accounts in parallel via Promise.all
- Uses `paymentIntents.list()` with `created` filter, `status === 'succeeded'`
- Pace calculation: `(mtdRevenue / expectedFloor) * 100` — color green/amber/red

**GHL (`services/ghl.js`):**
- Base URL: `https://services.leadconnectorhq.com`
- Headers: `Authorization: Bearer {pit-token}`, `Version: 2021-04-15`
- Conversations: `/conversations/search?locationId=...&status=open`
- Calendar events: `/calendars/events?locationId=...&calendarId=...&startTime={ms}&endTime={ms}`
- Both calendars (CC + Sales) fetched in parallel, counts summed

**Facebook (`services/facebook.js`):**
- Graph API v19.0
- Insights: `GET /act_{accountId}/insights?fields=spend&date_preset=yesterday`
- Campaigns: `GET /act_{accountId}/campaigns?fields=name,effective_status`
- Ad account ID stored without `act_` prefix — code prepends it

**Cache (`services/cache.js`):**
- Simple `Map`-based in-memory store
- Keys: `stripe:summary`, `ghl:pipeline`, `fb:ads`
- TTL: 60s default, resets on PM2 restart

---

## Phase 4 Plan (Agent Chat)

When building Phase 4:
- `routes/chat.js` — POST /chat/message returns SSE stream
- Anthropic SDK already in package.json (`@anthropic-ai/sdk`)
- System prompts loaded from `/agents/*.md` files
- Frontend `public/js/chat.js` — EventSource to consume SSE
- `views/chat.ejs` — chat UI already stubbed in nav
- Nginx already configured with `proxy_buffering off` and `X-Accel-Buffering no` for SSE

## Phase 5 Plan (N8N Commands)

When building Phase 5:
- `routes/commands.js` — POST handlers that hit N8N webhook URLs
- Buttons defined in config or hardcoded in `views/commands.ejs`
- Each button: label, webhook URL, optional confirmation dialog
- `N8N_WEBHOOK_URL` and `N8N_WEBHOOK_SECRET` in .env (not yet filled)
