# AGENTS.md

PropAI is an archived, MIT-licensed search engine for WhatsApp real-estate broker groups: messages in, structured listings and requirements out, searchable through an API and an MCP server. No support, no roadmap.

## Read in this order

1. `README.md`
2. `architecture.md` and `docs/ARCHITECTURE.md`
3. `docs/DECISIONS.md`
4. `docs/GLOSSARY.md`
5. `docs/PROPERTY_IDENTITY_DESIGN.md` and `docs/DATA_QUALITY.md`
6. `docs/EXTERNAL_AGENT_API.md` and `docs/EXTERNAL_AGENT_CONTRACT.md`

## Layout

- `routers/` — FastAPI routes.
- `storage/` — persistence layer.
- `agents/` — Python enrichment modules (building detection, aliases, location). Not instructions for AI agents.
- `services/` — shared service modules (drive sync, lead ingestion, agent runtime).
- `apps/mcp/` — MCP server, TypeScript.
- `frontend/` — web apps and the public site.
- `supabase/migrations/` — production schema.
- `selfhost/` — plain-Postgres schema, synthetic seed and Dockerfiles.
- `prompts/` — LLM prompts used by the pipeline.
- `docs/buildings/` — Mumbai building profiles from public sources.
- `tests/` — pytest.
- Root modules — `extraction*.py`, `price_*.py`, `embedding.py`, `preflight_classifier.py`, `semantic_embeddings.py`: the embedder, classifier and extraction engine.

## Run it locally

Use the one-command self-host path in `README.md` and `docs/SELF_HOSTING.md`: `docker compose up`, then the API answers at `http://127.0.0.1:8000` (`/health`, `/docs`) over 300 seeded synthetic messages.

## Rules

- Never commit real broker data: no messages, phone numbers, WhatsApp IDs or chat exports. Fixtures use fake `9000000xxx` numbers and invented names.
- Never commit real secrets. The keys in `docker-compose.yml` are local development keys that open nothing but that local database.
- The WhatsApp client is intentionally not in this release; `RELEASE-EXCLUSIONS.md` says why.
- The wider test suite is not green: 128 tests in other modules fail and 142 need a live Postgres, so read the tests as partial coverage rather than a green build. The five modules named in `README.md` pass without a database.
- Do not edit applied migrations. Add a new one.
