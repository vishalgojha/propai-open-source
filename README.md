# PropAI

[![Self-host stack](https://github.com/vishalgojha/propai-open-source/actions/workflows/selfhost.yml/badge.svg)](https://github.com/vishalgojha/propai-open-source/actions/workflows/selfhost.yml)

PropAI is a search engine for WhatsApp broker groups. It captures property messages from real-estate groups, parses them into structured listings and requirements, and makes the whole pool searchable — by locality, BHK, budget, furnishing, building — through a web app and an API that an AI assistant can call.

It was built for the Mumbai resale and rental market, where brokers post inventory and requirements into dozens of WhatsApp groups a day and everything is lost in scroll.

## Status: archived product, working code

PropAI ran from July 2026 to December 2026. It works. What it never had was distribution: a handful of brokers connected, most never captured a message, and the selling sat on one person who was also the one building it. There were real conversations: a few replies, one call the same night with actual requirements, just not enough of them to matter. It was wound down in December rather than kept running at a loss. Shortlisted among the top 25 at India PropTech Demo Day 2026, Bengaluru.

It is published now because the code is more useful in the open than sitting idle: the ingestion → extraction → search pipeline, the WhatsApp message parser, the tenant model and the assistant-facing API are all real and tested against real traffic. If you run a broker group, a different vertical with the same shape (car dealers, builders, recruitment), or you just want a worked example of turning chat messages into a searchable index, this is a starting point.

No support is offered and no roadmap exists. Issues and pull requests may go unanswered.

## What it does

```
your WhatsApp channel ──> API webhook ──> raw messages (Postgres)
                                              │
                                     extraction workers
                                              │
                             typed listings / requirements
                                              │
                        search API + MCP ──> assistant or web app
```

- **Ingest.** An HTTP webhook accepts WhatsApp Cloud API payloads, plus an email ingest path and a generic JSON endpoint. The release also includes the unofficial WhatsApp Web client the product ran on, in `services/whatsmeow-ingestor/`, behind a compose profile so it never starts by accident: `docker compose --profile ingest up -d --build ingestor`. It is an unofficial client, which is against WhatsApp's terms of service. Reading and ingesting group messages is the low-risk use, and what it was built for; the risk is in sending, where bulk or cold messages, or a new number that messages a lot, is what gets numbers blocked. If you would rather not run an unofficial client at all, use the webhook with your own channel instead.
- **Extract.** Messages are parsed into structured records — building, locality, BHK, carpet area, price, furnishing, transaction type, contact — with a deterministic parser first and an LLM only for what the parser cannot place. Rules for price plausibility, duplicate reposts, job ads and locality normalisation live in `extraction*.py`, `price_*.py` and `registry/`.
- **Search.** Full-text and structured search over the pool, scoped per tenant, exposed at `/api/external/v1/...` with a written contract the calling assistant reads first, and over MCP for Claude, ChatGPT and similar.
- **App.** A Next.js broker workspace: search, saved requirements, client matching, inventory, a public listings site, and admin screens for users and usage.

## Stack

| Part | What | Where |
|---|---|---|
| API | FastAPI (Python 3.11+) | `app.py`, `routers/`, `storage/`, `services/` |
| Database | Postgres (built against Supabase) | `supabase/migrations/` |
| Broker app | Next.js 16 | `frontend/` |
| Public site | Next.js 16 | `apps/www/` |
| MCP server | Node + TypeScript | `apps/mcp/` |
| Workers | Python | `extraction_worker.py`, `worker.py`, `scheduler.py`, `matching/`, `semantic_embedding_worker.py`, `building_enrichment_worker.py` |

## Quickstart: clone to first search

Ten minutes, no accounts, no API keys, no model. You need Docker and git. Every
command below was run against a fresh clone and an empty database before it was
written down.

```bash
git clone https://github.com/vishalgojha/propai-open-source
cd propai-open-source
docker compose up -d --build          # first build takes a few minutes
curl -s http://localhost:8000/health  # {"status":"ok"}
```

If you would rather pull than build, tagged releases publish both images:

```bash
docker compose -f docker-compose.yml -f docker-compose.images.yml pull
docker compose -f docker-compose.yml -f docker-compose.images.yml up -d --no-build
```

The database starts empty, so two rows are yours to create: the WhatsApp
connection the ingest route checks, and the market scope it uses to decide which
localities the workspace covers. Use your own number and your own localities.

```bash
docker compose exec -T db psql -U propai -d propai <<'SQL'
insert into public.org_whatsapp_connections
  (organization_id, broker_id, phone_number, instance_name, is_active, self_chat_enabled, extraction_status)
values ('11111111-1111-4111-8111-111111111111', 'propai-local', '9000000000',
        'propai-local', true, false, 'running');
insert into public.workspace_market_preferences
  (tenant_id, primary_localities, nearby_localities)
values ('11111111-1111-4111-8111-111111111111',
        array['Bandra West','Khar West'], array['Bandra East']);
SQL
```

Post one message and search it. This is a synthetic broadcast; use your own text.

```bash
curl -s -X POST http://localhost:8000/api/selfhost/ingest \
  -H 'Content-Type: application/json' \
  -H 'X-PropAI-Internal-Token: selfhost-internal-token' \
  -d '{"event":"messages.upsert","instance":"propai-local","data":{"broker_id":"propai-local","key":{"remoteJid":"120363000000000001@g.us","fromMe":false,"participant":"919000000001@s.whatsapp.net"},"pushName":"Local","sender":{"name":"Local","id":"919000000001@s.whatsapp.net","phone":"919000000001"},"conversationName":"Local Test Group","message":{"conversation":"*Sample Residency Alpha* - Bandra West 3 BHK - 1200 sq ft - Fully Furnished - 4.5 Cr"}}}'
# {"status":"stored","cards":1,"extraction_source":"deterministic:single_block",...}

curl -s "http://localhost:8000/api/external/v1/listings/search?q=Sample" \
  -H "Authorization: Bearer ppai_selfhost_local_dev_token_change_me_000000"
# {"results":[{"building_name":"Sample Residency Alpha","price":45000000,...}],"count":1}
```

### Import a group export instead of pairing

If you already have a WhatsApp chat export (`.txt`), skip the client entirely:

```bash
python3 selfhost/import_whatsapp_export.py "WhatsApp Chat with <group>.txt" --broker-id propai-import
```

Create the `propai-import` connection row first, as above. Each message keeps its
original timestamp, media placeholders are skipped, and a few thousand messages
land in a few minutes. [`docs/SELF_HOSTING.md`](docs/SELF_HOSTING.md#import-a-whatsapp-export)
covers the four export shapes it reads.

### Connect Claude Desktop

Claude Desktop starts a local server from a JSON file and talks MCP over stdio.
The file is `~/Library/Application Support/Claude/claude_desktop_config.json` on
macOS, `%APPDATA%\Claude\claude_desktop_config.json` on Windows, and
`~/.config/Claude/claude_desktop_config.json` on Linux. Add this, with the
absolute path to your clone, then quit and reopen the app:

```json
{
  "mcpServers": {
    "propai": {
      "command": "docker",
      "args": [
        "compose",
        "-f", "/absolute/path/to/propai-open-source/docker-compose.yml",
        "run", "--rm", "-i", "mcp", "node", "dist/stdio.js"
      ]
    }
  }
}
```

Ask it: "search PropAI for Sample Residency". It calls `market_search` and
answers from the card you just ingested. The stdio server takes its identity
from the environment, which `docker-compose.yml` already sets for the `mcp`
service; that is why the command goes through compose rather than `node`
directly.

Two things worth knowing, both from the current client documentation rather than
from memory: Claude Desktop launches stdio servers only, so a remote server has
to be bridged (the community `mcp-remote` does that) or added as a connector; and
the app reads this file at startup, so quit it fully before editing.

### ChatGPT

ChatGPT does not start a local server. It connects to a public HTTPS MCP
endpoint (`/mcp`, streaming HTTP or SSE) or to a private one through Secure MCP
Tunnel, added from Plugins → **+** → **Add custom MCP server**, with OAuth, no
authentication, or mixed. This profile has no sign-in, so its HTTP transport
refuses tool calls and there is nothing for ChatGPT to connect to yet: use
Claude Desktop, or any other stdio client, against the command above. Making the
HTTP transport work behind your own proxy and auth is the piece to add if you
need ChatGPT.

## Run it

The fastest way to see it work, with no Supabase account and nothing to configure:

```bash
docker compose up
```

That brings up Postgres, PostgREST, the API and the MCP server, applies a small plain-Postgres schema. The database starts empty: nothing is captured until you post a message to the ingest route or run the client. The same stack ingests: post the bundled client's payload to `/api/selfhost/ingest` and a broadcast becomes listing cards you can search, with no model key. It is one workspace with no pairing flow and no conversation-state model, not the whole product; [`docs/SELF_HOSTING.md`](docs/SELF_HOSTING.md) says exactly what it does and does not include.

The full product needs Supabase. That path is [`docs/SELF_HOSTING_SUPABASE.md`](docs/SELF_HOSTING_SUPABASE.md), and the short version is:

```bash
python3.11 -m venv .venv && . .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env          # fill in Supabase URL, service key, JWT secret
supabase link --project-ref <ref> && supabase db push
uvicorn app:app --reload --port 8000
```

The API is then at `http://127.0.0.1:8000` with `/health` and `/docs`. The broker app and the public site are separate Node builds; `docs/SELF_HOSTING_SUPABASE.md` covers them, including the `output: "standalone"` detail that makes `next start` the wrong command here.

To deploy on a fresh server instead, see [`docs/DEPLOY_HETZNER.md`](docs/DEPLOY_HETZNER.md) — a Hetzner VM with systemd and Caddy. That guide has not been run end to end.

## Connect an assistant

Two ways in, both against the instance you just started.

**MCP over stdio.** The `mcp` container carries the MCP server and speaks MCP over stdin/stdout, taking the caller's identity from the environment instead of a login:

```bash
docker compose run --rm -i mcp node dist/stdio.js
```

Point a client at that command. A minimal SDK client is in [`docs/SELF_HOSTING.md`](docs/SELF_HOSTING.md#use-it-from-an-assistant-mcp), along with the tools that do and do not work here. CI runs this path on every push: it ingests the sample broadcasts, then starts the stdio server and calls `raw_message_search`, `market_search`, `requirement_search` and `listing_get`, failing the job if a listing, a requirement or a card's id does not come back — and again under a second workspace, which must see none of them.

**HTTP API with a key.** `selfhost/schema.sql` creates one workspace and one API key, `ppai_selfhost_local_dev_token_change_me_000000`. The API answers at `http://localhost:8000`:

```bash
curl -s "http://localhost:8000/api/external/v1/messages/search?q=BKC&limit=2" \
  -H "Authorization: Bearer ppai_selfhost_local_dev_token_change_me_000000"
```

Cards work the same way. Post a broadcast in the shape the bundled client sends (`docs/SELF_HOSTING.md` shows it field by field; the repository carries no messages), then search what it produced:

```bash
curl -s -X POST http://localhost:8000/api/selfhost/ingest \
  -H 'Content-Type: application/json' \
  -H 'X-PropAI-Internal-Token: selfhost-internal-token' \
  --data-binary @your-broadcast.json
# {"status":"stored","cards":3,"extraction_source":"deterministic:inline_bold_header",...}

curl -s "http://localhost:8000/api/external/v1/listings/search?q=<building>" \
  -H "Authorization: Bearer ppai_selfhost_local_dev_token_change_me_000000"
```

If you write your own broadcast format, one rule decides whether the cards are right: a bold span at the start of a message is shared context, repeated in every card, only when it does not open a listing of its own.

What the calling assistant should read before it calls anything is [`docs/EXTERNAL_AGENT_API.md`](docs/EXTERNAL_AGENT_API.md) and [`docs/EXTERNAL_AGENT_CONTRACT.md`](docs/EXTERNAL_AGENT_CONTRACT.md).

PropAI was built for Instinct, an assistant that brokers talk to; the API contract and the MCP tool surface are shaped around how it calls. The hosted sign-in-and-approve connection flow belongs to `app.propai.live` and is not part of this self-host profile: there is no Supabase Auth here, so the HTTP transport on port 3000 refuses tool calls. A self-hoster connects by API key or over stdio instead.

## What was verified

- Python: the whole tree compiles (`python3 -m compileall`). The modules on `tests/ci-green.txt` pass on the runner: `test_dm_privacy`, `test_lead_ingestion`, `test_requirement_regressions`, `test_supabase_storage_regression`, `test_typed_extraction_pipeline`, `test_repo_data_hygiene`, `test_deterministic_splitters` and `test_extraction_controls`.
- CI boots the whole compose stack on every push and on every pull request, waits for `/health`, runs a real search through the API, posts the bundled client's payload to the ingest route, requires three cards from it, searches those cards by building name, requires a second workspace to see none of them, runs a real `raw_message_search` through the MCP server, and fails the job if any of that returns nothing (`.github/workflows/selfhost.yml`). That badge at the top of this file is that job.
- The wider suite is not green: 106 tests fail across the other modules, and 145 more need a live Postgres and cannot run without one. Those are known and unfixed, so read the tests as partial coverage rather than a green build.
- Earlier in the project, on a tree that differs from this one only in sanitised names and placeholders: `pip install -r requirements.txt` on Python 3.11/3.12, the API serving `/health`, `/docs` and OpenAPI with placeholder configuration, and both Next apps building with `next build`.
- The schema is 400+ Supabase migrations and expects a real Supabase project (auth, storage, pgvector, pg_trgm), not a bare Postgres.

Not verified for this release: a live WhatsApp Cloud API round trip and an end-to-end run against a fresh Supabase project. Treat the first deployment as the first real test.

## Licence

MIT. See `LICENSE`.

Contributions: [`CONTRIBUTING.md`](CONTRIBUTING.md). Security reports: [`SECURITY.md`](SECURITY.md). What is deliberately not in this release: [`docs/NOT_IN_THIS_RELEASE.md`](docs/NOT_IN_THIS_RELEASE.md).
