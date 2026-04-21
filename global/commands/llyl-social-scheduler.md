# LLYL Social Scheduler — Project Context & Runbook

You are working on the **LLYL Social Scheduler**, a self-hosted replacement for Notion Social. It reads a Notion content calendar and auto-publishes to Facebook, Instagram, LinkedIn, and X (TikTok deferred). It runs as a single n8n workflow on Braydon's Hostinger VPS.

Shipped 2026-04-21. Replaced a $25/mo Notion Social subscription with a $0/mo self-hosted pipeline.

**Use this skill whenever the user mentions:** the scheduler, social auto-posting, the Notion Social replacement, "posts aren't publishing", "something's broken with FB/IG/LI/X branch", or wants to test/fix/extend the LLYL Social Scheduler workflow.

---

## 🔑 IDs, URLs, and locations

| Thing | Value |
|---|---|
| **n8n editor** | https://n8n.barrettco.tech |
| **Workflow ID** | `P8jYZTkINZZAiKjt` |
| **Workflow URL** | https://n8n.barrettco.tech/workflow/P8jYZTkINZZAiKjt |
| **Notion DB ID** | `2f510c79-1065-81f5-87b8-ef87fc1b5a70` |
| **Notion DB URL** | https://www.notion.so/looklikeyoulift/2f510c79106581f587b8ef87fc1b5a70 |
| **Notion token** | `<REDACTED — in credentials/secrets.txt, or fetch from n8n SQLite>` |
| **Notion credential in n8n** | `i97rOS5qSFSxTeiM` (name: "Notion account") |
| **Meta Graph credential in n8n** | `9c7XBBMRqM48uYlx` (name: "LLYL Meta Graph API") |
| **LinkedIn OAuth2 credential in n8n** | `umHWDuNEFZaXJtsh` (name: "LLYL LinkedIn OAuth2") |
| **X OAuth1 credential in n8n** | `jTEYkjDGy3M64usw` (name: "LLYL X OAuth1") |
| **FB Page ID** | `105457687756710` ("Look Like You Lift") |
| **IG Business Account ID** | `17841436353139710` |
| **Local project dir** | `C:/Users/brayd/Coding Stuff/LLYL-Social-Scheduler/` |
| **Credentials file** | `C:/Users/brayd/Coding Stuff/LLYL-Social-Scheduler/credentials/secrets.txt` (gitignored) |
| **VPS** | `root@187.124.148.212` (see `reference_vps.md` memory) |
| **n8n container** | `n8n-5gsf-n8n-1` on port `32768` (localhost) |
| **n8n SQLite** | `/var/lib/docker/volumes/n8n-5gsf_n8n_data/_data/database.sqlite` (host) |
| **n8n API key** | stored in `user_api_keys` table, label `Claude Code` — query via: `sqlite3 /var/lib/.../database.sqlite "SELECT apiKey FROM user_api_keys WHERE label='Claude Code'"` |

---

## 🏗️ Workflow architecture (single canvas, per user constraint)

```
Every 5 Minutes (Schedule Trigger)
    ↓
Notion: Find Ready Posts   — queries DB where Status = "✅ Done"
    ↓
Parse + Filter Due (Code)  — skip rows with Time > now; extract _pageId, _platforms, caption, media, etc.
    ↓
Notion: Claim Row          — sets Status = "🕒 Scheduled" (idempotency; next poll won't re-fire)
    ↓
Expand Platforms (Code)    — emits 1 item per platform using _platforms array
    ↓
Route by Platform (Switch) — routes by _platformCode: FB / IG / LI / TW / TIKTOK
    ├── FB Publisher (Code node)              — Meta Graph API, supports text/image/video/multi-photo
    ├── IG Publisher (Code node)              — Meta Graph API, supports image/video/Reel/Carousel/Story + First Comment
    ├── LI: Get Person URN → LI: Create Post → LI Normalize   — LinkedIn REST /v2/ugcPosts (text-only v1)
    ├── X: Post Tweet → X Normalize           — X API v2 /2/tweets (text-only v1)
    └── TikTok (disabled)                     — awaiting Content Posting API audit
    ↓
Collect Results (Merge, append mode)
    ↓
Aggregate per Post (Code)  — reads from $('FB Publisher').all() etc, waits until ALL expected platforms have reported for a _pageId
    ↓
All Platforms OK? (IF on success bool)
    ├── true  → Notion: Mark Published    (Status = ✅ Published, writes all URLs to Post URL, Notionsocial = "✅ Published via n8n")
    └── false → Notion: Write Error       (Status = ✅ Published, partial URLs to Post URL, Notionsocial = "⚠️ Partial: ..." or "❌ Failed: ...")
```

---

## 🧩 Notion DB schema contract (matches Notionsocial exactly)

| Property | Type | Role |
|---|---|---|
| `Name` | title | Post name (internal) |
| `Caption` | rich_text | Body of the post (all platforms) |
| `Media` | files | Image/video attachments |
| `Post Type` | select | `Image`, `Video`, `Reels`, `Shorts`, `Document`, `Story`, `Carousel`, `Thread` |
| `Platforms` | multi_select | `FB@LookLikeYouLift.net`, `IN@looklikeyoulift`, `LI@braydon-barrett-392262193`, `TW@looklikeyoulift`, `TIKTOK@looklikeyoulift`, `YT@...` |
| `Time` | date | Scheduled publish time (blank = publish immediately) |
| `Status` | select | `✅ Done` → `🕒 Scheduled` → `✅ Published` |
| `First Comment` | rich_text | IG first comment (optional) |
| `Post URL` | rich_text | Workflow writes each platform's URL here after publish |
| `Notionsocial` | rich_text | Workflow writes status/error message here |

The status contract is the user's muscle-memory — do not change it without asking.

---

## 🛠️ Common operations runbook

### 1. Check the latest execution (diagnosis first-line)

```bash
ssh root@187.124.148.212 "curl -s -H 'X-N8N-API-KEY: \$API_KEY' \
  'http://localhost:32768/api/v1/executions?workflowId=P8jYZTkINZZAiKjt&limit=5'"
```

For full execution data (per-node inputs/outputs/errors):

```bash
ssh root@187.124.148.212 "curl -s -H 'X-N8N-API-KEY: \$API_KEY' \
  'http://localhost:32768/api/v1/executions/<ID>?includeData=true' > /tmp/exec.json
  python3 -c 'import json; d=json.load(open(\"/tmp/exec.json\")); run=d[\"data\"][\"resultData\"][\"runData\"]; print(list(run.keys()))'"
```

When a user reports "a post didn't publish", start here. Look for which branches ran, what they emitted, whether write-back succeeded.

### 2. Trigger a manual test run

n8n's public API has no "execute workflow" endpoint. Two options:

- **Option A (fast):** create/reset a test row in Notion with `Status = ✅ Done`, wait for the next 5-min tick. The schedule fires at wall-clock boundaries (`:00`, `:05`, `:10`, ...), not N minutes after activation.
- **Option B (serial debug in UI):** open the workflow editor, click "Execute Workflow" in the top bar — runs against current data.

### 3. Reset the test row

**Always use Python urllib with explicit `utf-8` encoding** — curl on Windows corrupts the `✅` emoji into `?`, which silently creates an invalid `? Done` status option in Notion that nothing will match.

```python
import urllib.request, json, time
unique = str(int(time.time()))[-4:]  # LinkedIn blocks duplicate captions
body = json.dumps({
  'properties': {
    'Status': {'select': {'name': '✅ Done'}},
    'Notionsocial': {'rich_text': []},
    'Post URL': {'rich_text': []},
    'Caption': {'rich_text': [{'text': {'content': f'🧪 n8n test w{unique}. Delete shortly.'}}]}
  }
}, ensure_ascii=False).encode('utf-8')
urllib.request.urlopen(urllib.request.Request(
  'https://api.notion.com/v1/pages/<PAGE_ID>',
  data=body, method='PATCH',
  headers={'Authorization':'Bearer <NOTION_TOKEN>','Notion-Version':'2022-06-28','Content-Type':'application/json; charset=utf-8'}
))
```

### 4. Patch a Code node's JS — the only safe way

Shell interprets `$(...)` inside any quoted string it touches. This silently destroys `$('NodeName').item.json` and `$input.all()` expressions before they reach n8n. Don't embed JS inline in a Python heredoc over SSH.

**Instead:** write the new JS to a local file, scp it to `/tmp/`, then load it server-side:

```bash
scp path/to/new_code.js root@187.124.148.212:/tmp/new_code.js
ssh root@187.124.148.212 "python3 << 'PYEOF'
import json, urllib.request
APIKEY='<from sqlite>'
WF='P8jYZTkINZZAiKjt'
with open('/tmp/new_code.js') as f:
    new_js = f.read()
req = urllib.request.Request(f'http://localhost:32768/api/v1/workflows/{WF}', headers={'X-N8N-API-KEY':APIKEY})
wf = json.loads(urllib.request.urlopen(req).read())
for n in wf['nodes']:
    if n['name'] == '<target node name>':
        n['parameters']['jsCode'] = new_js
# Only these settings are accepted by PUT — drop the rest
allowed = ('executionOrder','saveManualExecutions','saveExecutionProgress','saveDataSuccessExecution','saveDataErrorExecution','timezone','callerPolicy')
settings = {k:v for k,v in wf.get('settings',{}).items() if k in allowed}
payload = {'name':wf['name'],'nodes':wf['nodes'],'connections':wf['connections'],'settings':settings}
body = json.dumps(payload).encode()
req = urllib.request.Request(f'http://localhost:32768/api/v1/workflows/{WF}', data=body, method='PUT',
    headers={'X-N8N-API-KEY':APIKEY,'Content-Type':'application/json'})
urllib.request.urlopen(req)
print('Patched')
PYEOF"
```

After patching, **always** read the node's jsCode back from the workflow to verify `$(...)` wasn't substituted to empty strings. Look for `const x = .item.json` (dot with nothing before it) as the tell-tale corruption pattern.

### 5. Update a credential

n8n's public API doesn't allow PUT/PATCH on credentials — you must **DELETE + POST**.

```bash
ssh root@187.124.148.212 "curl -s -X DELETE -H 'X-N8N-API-KEY: \$API_KEY' \
  'http://localhost:32768/api/v1/credentials/<OLD_ID>' && \
  curl -s -X POST -H 'X-N8N-API-KEY: \$API_KEY' -H 'Content-Type: application/json' \
  'http://localhost:32768/api/v1/credentials' -d '<new JSON>'"
```

**After creating the new credential**, grab the new ID from the response and patch every workflow node that referenced the old ID:

```python
for n in wf['nodes']:
    if n.get('credentials',{}).get('<type>',{}).get('id') == '<OLD_ID>':
        n['credentials']['<type>'] = {'id':'<NEW_ID>', 'name':'<new name>'}
```

**LinkedIn OAuth2** is different: it needs an interactive browser flow to populate `oauthTokenData`. Create the credential shell via API, then tell the user to open `https://n8n.barrettco.tech/home/credentials`, click the credential, and hit "Connect my account". The redirect URI on the LinkedIn developer app must match `https://n8n.barrettco.tech/rest/oauth2-credential/callback` exactly.

### 6. Quick-diagnose common bug patterns

Before anything else, scan recent changes for these known footguns. They've all bitten this project once already.

---

## 🐛 Known gotchas (the hard-won list)

### Notion node "simple mode" flattens properties
The n8n Notion node defaults to `simple: true` and returns **flattened** `property_*` fields (snake_case), not the raw `properties.Name.title[]...` nested shape.

- Expected: `j.property_status` → `"✅ Done"`
- Expected: `j.property_platforms` → `["FB@...", "IN@..."]` (array of strings, not `[{name:...}]`)
- Expected: `j.property_media` → array of URL strings (not `[{file:{url:...}}]`)
- `property_time` → `{start, end, time_zone}` or null
- `Name` title is at `j.name` (top-level), not under `property_name`

Code that walks `item.json.properties` won't work with the Notion node's default output.

### Notion update `pageId` needs Resource Locator format
```json
"pageId": {"__rl": true, "value": "={{ $json._pageId }}", "mode": "id"}
```
A bare string expression throws `Could not extract page ID from URL: undefined`.

### Code node uses `this.helpers`, not `$helpers`
In this n8n version (2.12.2), Code nodes expose `await this.helpers.httpRequest(...)`. `$helpers.httpRequest` is documented in the n8n-code-javascript skill but throws `$helpers is not defined` at runtime here.

### Merge node "append" mode still emits per-input
n8n Merge v3 with `mode: 'append'` doesn't wait for all inputs and concatenate — each input triggers a separate downstream run. If you need true "wait for all branches" behavior, the Aggregate Code node must read from upstream publisher nodes directly via `$('FB Publisher').all()` etc and check whether all expected platforms have reported before emitting. See `Aggregate per Post` in the workflow for the pattern.

### Shell eats `$(...)` inside SSH heredocs
When calling `ssh "python3 << 'PYEOF' ... PYEOF"` from Windows git-bash, the OUTER double-quoted string is processed by local bash BEFORE being sent to SSH, even though the inner `<<'PYEOF'` is single-quoted. Any `$(...)` in the body (e.g., `$('Expand Platforms').item.json`) is treated as command substitution and silently replaced with empty strings. **Always** write JS to a local file and scp it over, or escape every `$` as `\$`.

### LinkedIn blocks duplicate content
LinkedIn returns `com.linkedin.content.common.exception.BadRequestResponseException: Content is a duplicate of urn:li:share:XXX` when you repost the same caption within some time window. `LI Normalize` detects this and treats it as success (extracts the URN from the error description). For test runs, always append a unique counter/timestamp to the caption — e.g., `🧪 test w1234`.

### Notion select fields silently accept invalid options
Passing a select value that doesn't exist in the DB's options list creates a new option. Combined with the Windows curl emoji corruption issue, this is how we ended up with a `? Done` status that nothing matched. If a row is "stuck" in an unexpected status, query its raw bytes: `status.encode('utf-8').hex()`.

### n8n public API PUT /workflows rejects certain settings keys
Only this allowlist is accepted:
```
executionOrder, saveManualExecutions, saveExecutionProgress,
saveDataSuccessExecution, saveDataErrorExecution, timezone, callerPolicy
```
Strip everything else or PUT returns 400.

### Docker port pinning
`docker-compose.override.yml` must pin `"32768:5678"` — otherwise `docker compose up --force-recreate` assigns a random host port and nginx's upstream breaks. The override also sets `WEBHOOK_URL=https://n8n.barrettco.tech/` and `N8N_EDITOR_BASE_URL=https://n8n.barrettco.tech/` (important for OAuth callback URLs).

### X is on pay-per-use
X dropped their Free tier for this account. Every tweet costs a fraction of a cent, deducted from a credit balance at https://developer.x.com/en/portal/products. If posting suddenly fails with "Payment required - perhaps check your payment details?" — top up credits.

---

## 📡 Platform-specific implementation notes

### FB Publisher
- Access token is the **permanent Page Access Token** (never expires) embedded in the Code node
- Text-only → `POST /<page_id>/feed` with `{message, access_token}`
- Single image → `POST /<page_id>/photos` with `{url, caption, access_token}`
- Single video → `POST /<page_id>/videos` with `{file_url, description, access_token}`
- Multi-photo → upload each to `/photos` with `published: false`, then POST to `/feed` with `attached_media=[{media_fbid},...]`
- **Reels + Stories** not yet supported (need resumable upload protocol) — flagged in-node

### IG Publisher
- Same Meta token. Uses IG Business Account ID (`17841436353139710`)
- 2-step: `POST /<ig_user_id>/media` (container) → `POST /<ig_user_id>/media_publish` (publish)
- Must poll container status until `FINISHED` before publish (`waitReady` helper with 3s backoff)
- Carousel: create child containers with `is_carousel_item:true` → wait for each → create parent with `media_type:CAROUSEL, children:<ids.join(",")>` → wait → publish
- Story: `media_type: STORIES`
- Reel: `media_type: REELS`
- First Comment: `POST /<media_id>/comments` after publish (not for stories)
- Notion file URLs are signed/public for ~1h, Meta fetches them server-side within seconds so this works

### LI (LinkedIn)
- Uses `linkedInOAuth2Api` credential with scopes `openid profile w_member_social email`
- Flow: `GET /v2/userinfo` to get `sub` (person URN) → `POST /v2/ugcPosts` with `author: "urn:li:person:{sub}"`
- Headers required: `X-Restli-Protocol-Version: 2.0.0`
- Response: post URN is in the `x-restli-id` response header OR `body.id` (response format varies — Normalize handles both)
- HTTP Request node must have `onError: continueRegularOutput` so errors flow into Normalize instead of crashing the whole workflow
- **v1 is text-only**. Image posts require a 3-step asset registration + binary upload + post-with-asset-URN flow, not yet implemented
- Duplicate detection: see gotcha above

### X (Twitter)
- Uses `twitterOAuth1Api` credential. The `oauthTokenData` must be populated with `oauth_token` + `oauth_token_secret` from the developer portal's "Access Token and Secret" → Generate button (on the target app, not the old one)
- The app's Consumer Key/Secret and the Access Token must be from the **SAME app** — mixing keys from different apps causes the API to reject with "enrolled account does not have credits" (it's citing the app's project, not your plan)
- `onError: continueRegularOutput` so error responses flow to X Normalize
- Rate limited by pay-per-use credit balance (see gotcha)
- **v1 is text-only**. Media posts require v1.1 `/media/upload` then v2 `/tweets` with `media.media_ids` — not yet implemented

### TikTok (disabled)
- Credentials already stored in `credentials/secrets.txt`: `TIKTOK_CLIENT_KEY` and `TIKTOK_CLIENT_SECRET`
- App is registered but awaiting Content Posting API audit (~2-4 weeks, requires demo video + ToS/Privacy URLs hosted somewhere — plan is GitHub Pages when we resume)
- The TikTok Set node in the workflow is `disabled: true` — re-enable when audit passes
- Don't submit the audit until LLYL has weeks of live posting data from the other 4 platforms; a demo video of the real pipeline is dramatically stronger than a sandbox mock

---

## 🎯 Starting posture when this skill is invoked

The user is reporting something is broken, or wants to extend/test the system. Your default approach:

1. **Read the latest execution first** (command 1 above) — don't speculate, check what happened.
2. **Ask one clarifying question if the error is ambiguous** — otherwise, fix it directly per the patterns above.
3. **Never run the workflow against live data while debugging** — deactivate it first (`POST /api/v1/workflows/<id>/deactivate`), fix, re-activate.
4. **Always round-trip-verify Code node patches** — read the jsCode back from the workflow after any update to confirm shell didn't corrupt it.
5. **Reset the test row before re-testing** — the Claim step flipped Status to Scheduled; it must go back to ✅ Done with a unique caption before the next tick.
6. **Respect the status contract** — the user's workflow into the DB depends on `✅ Done` as the trigger signal. Don't change semantics.

The goal is that a future Claude session can pick up a bug report and be making changes within 30 seconds, not re-deriving the architecture.
