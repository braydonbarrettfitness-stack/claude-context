# n8n Gamma Node — Configuration & Workflow Guide

You are an expert in building n8n workflows using the official **Gamma community node** (`@gammatech/n8n-nodes-gamma`). Use this knowledge every time the user asks to build a Gamma workflow or configure a Gamma node.

---

## Installation

The node is a **community node** (unverified) — only works on self-hosted n8n.

**Install via n8n Settings → Community Nodes → Install:**
```
@gammatech/n8n-nodes-gamma
```

Or manually:
```bash
npm install @gammatech/n8n-nodes-gamma
```

---

## Credential Configuration

**Credential type:** `gammaApi`
**Auth method:** API key injected as `X-API-KEY` header automatically
**Test endpoint:** `GET /v1.0/me`

In n8n credential JSON:
```json
{
  "credentials": {
    "gammaApi": {
      "id": "CREDENTIAL_ID",
      "name": "Gamma account"
    }
  }
}
```

API key format: `sk-gamma-xxxxx`

---

## Node Type

```
n8n-nodes-gamma.gamma
```

**typeVersion:** `1`
**Base URL (internal):** `https://public-api.gamma.app`

---

## Resources & Operations

### Resource: `generation`

| Operation | Description | Endpoint |
|-----------|-------------|----------|
| `create` | Generate new content (async — returns generationId) | `POST /v1.0/generations` |
| `createFromTemplate` | Remix a single-page template with new prompts | `POST /v1.0/generations/from-template` |
| `getStatus` | Poll status of an in-progress generation | `GET /v1.0/generations/{id}` |

### Resource: `theme`

| Operation | Description |
|-----------|-------------|
| `list` | List workspace themes |

### Resource: `folder`

| Operation | Description |
|-----------|-------------|
| `list` | List workspace folders/channels |

### Resource: `user`

| Operation | Description |
|-----------|-------------|
| `getMe` | Get authenticated user + workspace info |

---

## Generation: Create — All 23 Parameters

### Required
| Parameter | Type | Notes |
|-----------|------|-------|
| `inputText` | string | Up to 400,000 chars. Combine title + body for best results. |

### Content Mode
| Parameter | Options | Notes |
|-----------|---------|-------|
| `textMode` | `generate` / `condense` / `preserve` | `preserve` keeps your exact text; `generate` expands it |

### Format & Layout
| Parameter | Options | Notes |
|-----------|---------|-------|
| `format` | `presentation` / `document` / `social` / `webpage` | Use `social` for carousels |
| `cardCount` | 1–75 | Pro max: 60, Ultra max: 75 |
| `cardSplit` | number | Cards per row |
| `cardDimensions` | `4x5` / `9x16` / `1x1` / etc. | `4x5` = Instagram/LinkedIn carousel; `9x16` = Stories |
| `themeId` | string | Retrieve via `theme → list` |

### Text Customization
| Parameter | Options | Notes |
|-----------|---------|-------|
| `textAmount` | `brief` / `medium` / `detailed` / `extensive` | Amount of text per card |
| `tone` | string | e.g. `"professional, upbeat"` |
| `audience` | string | e.g. `"fitness coaches"` |
| `language` | string | 18 supported languages |
| `additionalInstructions` | string | Up to 5,000 chars of extra guidance |

### Images
| Parameter | Options | Notes |
|-----------|---------|-------|
| `imageSource` | `aiGenerated` / `pexels` / `unsplash` / `giphy` / `noImages` / `web` | |
| `imageModel` | `flux` (2cr) / `dalle3` (15cr) / `imagen3` (20cr) / others | Only relevant when `imageSource = aiGenerated` |
| `imageStyle` | string | Artistic direction |

### Sharing
| Parameter | Options |
|-----------|---------|
| `workspaceAccess` | `none` / `view` / `edit` |
| `externalAccess` | `none` / `view` / `edit` |
| `emailSharing` | string (email list) |
| `emailAccess` | `view` / `edit` |

### Export
| Parameter | Type | Notes |
|-----------|------|-------|
| `includeExportUrl` | boolean | Include PDF export URL in response |
| `includePowerPointExport` | boolean | Include PPTX export URL in response |
| `searchEngineIndexing` | boolean | Enable SEO indexing |

---

## Generation Response

`create` returns immediately with a `generationId`. You **must poll** `getStatus` until `status === "completed"`.

**Typical generation time:** 30–90 seconds.

**Completed response fields:**
```json
{
  "generationId": "abc123",
  "status": "completed",
  "gammaUrl": "https://gamma.app/docs/abc123",
  "exportUrl": "https://gamma.app/export/abc123.pdf",
  "credits": {
    "deducted": 15,
    "remaining": 485
  }
}
```

**Status values:** `pending` → `processing` → `completed` / `failed`

---

## Recommended Polling Pattern

```
[Gamma: create] → [Set: store page_id + generationId + attempts=0]
  → [Wait 30s]
  → [Gamma: getStatus]
  → [Set: merge status + increment attempts]
  → [IF: status == "completed"]
      ✓ → next step
      ✗ → [IF: attempts < 10 AND status != "failed"]
              ✓ → loop back to Wait
              ✗ → error handler
```

**Key:** After `getStatus` replaces `$json`, use `$('Wait Xsec').item.json.field` in the Set node to recover `page_id`, `generationId`, and `attempts` from the pre-poll item.

---

## Carousel Workflow — Recommended Node Config

For a Notion → Gamma carousel workflow:

```json
{
  "resource": "generation",
  "operation": "create",
  "inputText": "={{ $json['Page Name'] + '\\n\\n' + $json['Page text'] }}",
  "textMode": "preserve",
  "format": "social",
  "cardDimensions": "4x5",
  "cardCount": 10,
  "imageSource": "pexels"
}
```

---

## Credit Costs

| Operation | Credits |
|-----------|---------|
| Per card generated | 3–4 |
| Flux image | 2 |
| DALL-E 3 image | 15 |
| Imagen 3 image | 20 |

---

## Rate Limits

- Hundreds of requests per hour
- Thousands per day
- Rolling time windows with burst protection

---

## Common Mistakes

1. **Using HTTP Request nodes** instead of the community node — install `@gammatech/n8n-nodes-gamma` instead
2. **Not polling** — `create` is async; always follow up with `getStatus`
3. **`$helpers` / `fetch` in Code nodes** — not available in n8n 2.12+ task runner. Use `getStatus` operation on the Gamma node directly instead
4. **Losing context in polling loops** — use `$('Wait Xsec').item.json` to recover upstream data after `getStatus` replaces `$json`
5. **Wrong `cardDimensions` for carousels** — use `4x5` for Instagram/LinkedIn, `9x16` for Stories
6. **Template remixing requires exactly one source page** — multi-page templates will error on `createFromTemplate`
7. **`imageSource: "noImages"` must be top-level** — placing it inside `additionalOptions` silently does nothing; it must sit alongside `inputText`, `textMode`, `format` at the root of parameters

---

## Sources

- GitHub: https://github.com/gamma-app/n8n-nodes-gamma
- API Docs: https://developers.gamma.app
- npm: https://www.npmjs.com/package/@gammatech/n8n-nodes-gamma
