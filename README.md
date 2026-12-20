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

- **Ingest.** An HTTP webhook accepts WhatsApp Cloud API payloads, plus an email ingest path and a generic JSON endpoint. Bring your own channel: this release does not include a WhatsApp client, because the unofficial ones get numbers banned and break WhatsApp's terms (see `RELEASE-EXCLUSIONS.md`).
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

## Run it

The fastest way to see it work, with no Supabase account and nothing to configure:

```bash
docker compose up
```

That brings up Postgres, PostgREST, the API and the MCP server, applies a small plain-Postgres schema and seeds 300 synthetic broker messages. Search then answers on `http://localhost:8000`. It is a read-only search profile, not the whole product; [`docs/SELF_HOSTING.md`](docs/SELF_HOSTING.md) says exactly what it does and does not include.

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

## What was verified

- Python: the whole tree compiles (`python3 -m compileall`). The five modules that exercise extraction, titles and storage without a database pass: `test_dm_privacy`, `test_lead_ingestion`, `test_requirement_regressions`, `test_supabase_storage_regression` and `test_typed_extraction_pipeline`, 136 tests in all.
- CI boots the whole compose stack on every push and on every pull request, waits for `/health`, runs a real search through the API, runs a real `raw_message_search` through the MCP server, and fails the job if either returns nothing (`.github/workflows/selfhost.yml`). That badge at the top of this file is that job.
- The wider suite is not green: 128 tests fail across 49 other modules, and 142 more need a live Postgres and cannot run without one. Those are known and unfixed, so read the tests as partial coverage rather than a green build.
- Earlier in the project, on a tree that differs from this one only in sanitised names and placeholders: `pip install -r requirements.txt` on Python 3.11/3.12, the API serving `/health`, `/docs` and OpenAPI with placeholder configuration, and both Next apps building with `next build`.
- The schema is 400+ Supabase migrations and expects a real Supabase project (auth, storage, pgvector, pg_trgm), not a bare Postgres.

Not verified for this release: Docker image builds, a live WhatsApp Cloud API round trip, and an end-to-end run against a fresh Supabase project. Treat the first deployment as the first real test.

## Licence

MIT. See `LICENSE`.
