# Self-hosting PropAI on Supabase

This is the full-product route: a real Supabase project, the whole migration set, the broker app and the capture client. For the one-command local path, see `docs/SELF_HOSTING.md`.

This is for someone who has never seen this codebase. It tells you what to install, in what order, and what will not work out of the box.

Read the status line first: this guide has been exercised on a laptop (API, migrations against a real Supabase project, both web builds) but not end to end against a brand new Supabase project, and the Docker images have not been built. Treat your first deploy as the first real test. Everything below that was not run is marked.

## What you need

- A Linux machine or Mac with Python 3.11 or newer, Node 20 or newer, git.
- A Supabase project. PropAI is built on Supabase specifically, not just Postgres: it uses `auth.users`, storage buckets, `pgvector` and `pg_trgm`, and row-level security policies that reference `auth.uid()`. A bare Postgres will not run the migrations.
- About 30 minutes.

## 1. Get the code

```bash
git clone <this repo> propai
cd propai
```

## 2. Create the database

Create a project at supabase.com. Note the project ref (the subdomain of your project URL).

```bash
npm install -g supabase        # or use the standalone binary
supabase link --project-ref <your-project-ref>
supabase db push
```

`supabase/migrations/` holds 400+ migration files. They are ordered and idempotent enough to run in sequence; `db push` applies them in filename order. Expect this to take several minutes.

Two things to check afterwards in the Supabase dashboard:

- **Extensions.** `vector`, `pg_trgm` and `pgcrypto` must be enabled (Database → Extensions). Most migrations assume them; a few will fail without them.
- **Storage buckets.** The app reads and writes `whatsapp-media` (message media) and `private-crm` (broker CRM uploads). Create both as private buckets if the migrations did not.

The migrations seed a `roles` table including an `owner` role. The first account created through the app in a new organisation gets that role; the admin screens under `/admin` check it.

## 3. Configure

```bash
cp .env.example .env
```

Fill in at least:

| Variable | Where it comes from |
|---|---|
| `SUPABASE_URL` | Supabase → Project settings → API |
| `SUPABASE_SERVICE_KEY` | same page, `service_role` key. Server-side only |
| `SUPABASE_JWT_SECRET` | Project settings → API → JWT settings |
| `NEXT_PUBLIC_SUPABASE_URL` | same as `SUPABASE_URL` |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | the `anon` key |
| `FRONTEND_URL` | where the broker app will be served |
| `PROPAI_INTERNAL_TOKEN` | any long random string you generate |

`openssl rand -hex 32` is fine for the internal tokens. The API reads its configuration from the process environment; the Next.js apps read `NEXT_PUBLIC_*` at build time, so set them before building.

Everything else in `.env.example` is optional. The deterministic parser and search work without any model keys; LLM extraction and semantic search only switch on when you give them a key and set `EXTRACTION_MODE` accordingly.

## 4. Run the API

```bash
python3.11 -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
uvicorn app:app --host 127.0.0.1 --port 8000
```

Check it:

```bash
curl -s localhost:8000/health
curl -s localhost:8000/openapi.json | head -c 200
```

`/docs` gives you the interactive API browser. This part was verified: the API imports and serves about 500 routes with placeholder configuration.

## 5. Run the workers

Workers do the extraction, matching and enrichment. Each is a plain Python process started from the repository root with the same environment as the API:

```bash
python3 extraction_worker.py --poll 5        # parses new messages into typed records
python3 worker.py                            # general background jobs
python3 scheduler.py                         # scheduled jobs: freshness, reminders
python3 matching/worker.py                   # requirement ↔ listing matching
python3 semantic_embedding_worker.py         # optional, needs an embedding key
python3 building_enrichment_worker.py        # optional, needs a Places key
```

Run them under systemd, supervisor or a container orchestrator. They are safe to restart; they poll the database rather than holding queue state.

Not verified: running these against a fresh database with live traffic.

## 6. Run the broker app

```bash
cd frontend
npm ci
export NEXT_PUBLIC_SUPABASE_URL=... NEXT_PUBLIC_SUPABASE_ANON_KEY=...
export LAB_API_BASE_URL=http://127.0.0.1:8000
npm run build
node .next/standalone/server.js
```

One detail that costs people an hour: `next.config.ts` sets `output: "standalone"`, so `npm run start` (`next start`) refuses to serve with an error. Either run the standalone server as above — it needs `.next/static` and `public` copied into `.next/standalone` for assets to resolve — or change `output` to remove standalone and use `next start`. The standalone server was verified to answer on `/`.

The app expects to talk to the API at `LAB_API_BASE_URL` and to Supabase directly for auth.

## 7. Run the public site (optional)

`apps/www` is the public listings site: anonymous search, listing pages, SEO routes.

```bash
cd apps/www
npm install          # this app ships no lockfile, so npm ci will refuse
npm run build
npm start
```

It needs `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_ANON_KEY` at build time, and `NEXT_PUBLIC_SITE_URL` for canonical URLs. Both Next apps were verified to build.

## 8. MCP server (optional)

`apps/mcp` is the Model Context Protocol server that lets Claude, ChatGPT and similar assistants search the pool.

```bash
cd apps/mcp
npm install
npm run build
npm start            # node dist/server.js
```

It authenticates against the same API and Supabase project. The OAuth flow expects `NEXT_PUBLIC_MCP_URL` and `NEXT_PUBLIC_MCP_AUTHORIZE_URL` to be reachable from the client.

## 9. Connect an ingest source

PropAI does not ship a WhatsApp client. You supply the channel and post messages to the API.

**Official WhatsApp Cloud API.** Point your Meta app's webhook at:

```
GET  /api/whatsapp/cloud/webhook    (verification handshake)
POST /api/whatsapp/cloud/webhook    (message events)
```

There is a per-tenant variant at `/api/whatsapp/cloud/webhook/{org_id}` and a business-API variant at `/api/business-api/webhook`. The verify token is read from the business-API config (`WABA_VERIFY_TOKEN`) or the corresponding environment value, and the payload signature is checked against `META_APP_SECRET`.

**Anything else.** The generic endpoints (`POST /webhook` for internal ingestion, the email ingest route, and the business API JSON shape) accept a normalised message: sender, group, timestamp, text. If your channel is Telegram, a scraper, or a different vendor, write a small adapter that posts that shape. That is the intended extension point.

**Not verified:** a live Cloud API round trip. The routes and the signature check exist; nobody has run them against a real Meta app in this release.

## 10. First run

1. Open the broker app, sign up, and confirm you land in a workspace.
2. In the app, connect your channel or post a test message to the webhook.
3. Watch the extraction worker log; a parsed message should appear as a typed listing or requirement.
4. Search for it from the app.

For a quick synthetic check without a channel, the repository includes `seed.py`, which writes a handful of invented broker messages with expected parse results:

```bash
python3 -m seed      # or: python3 seed.py
```

## What was and was not verified

| Item | Status |
|---|---|
| `pip install -r requirements.txt` on Python 3.11/3.12 | Verified earlier in the project |
| API imports, `/health`, `/docs`, OpenAPI | Verified earlier in the project |
| Broker app `next build` | Verified earlier in the project; not re-run on this exact tree |
| Public site `next build` | Verified earlier in the project; not re-run on this exact tree |
| Standalone server serving `/` | Verified earlier in the project |
| Migrations against a real Supabase project | Not re-run for this release. The schema was built by applying them to a live project during development |
| Docker images (`Dockerfile.api`, `Dockerfile.worker`, compose) | Not built for this release |
| WhatsApp Cloud API round trip | Not verified |
| Workers with live traffic | Not verified |
| Full test suite | Not run on this tree; part of it needs a live database and fixtures that are not shipped. The modules that need no database pass |

## Troubleshooting

- **401 on every API call from the app.** `SUPABASE_JWT_SECRET` in the API environment does not match the project's JWT secret.
- **Migrations fail on `vector` or `gin_trgm_ops`.** Enable the extensions first.
- **`next start` errors immediately.** Expected: `output: "standalone"`. See step 6.
- **Search returns nothing.** Check that the extraction worker is running and that the message landed in `raw_messages`; the typed tables are written by the worker, not the webhook.
- **Storage errors on media.** The `whatsapp-media` bucket is missing or not private.
