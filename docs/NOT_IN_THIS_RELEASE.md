# Not in this release

This is the difference between "not finished" and "deliberately not here". One
line per thing, so a reader does not have to guess which they are looking at.

## Removed before publication

- **Sample data.** No messages, no chat exports, no phone numbers, no broker or
  building posts. `selfhost/seed.sql` and `selfhost/examples/` were deleted; the
  database starts empty and you ingest your own export.
- **The seeded WhatsApp connection row.** The phone number is yours, not this
  repository's. The guide gives the two inserts a self-hoster needs.
- **The private schema dump fixture** (`tests/fixtures/live_schema_meta_20261130.txt`).
  The two account-deletion modules that read it skip with that reason.
- **The candidate MCP shared-read check.** `tests/test_independent_raw_mcp.py` drives
  the candidate MCP app over a live Postgres using the private migrations, so it
  skips with that reason.
- **The seeded production dataset.** `tests/test_audit_endpoints.py` asserts over
  named buildings and their occurrence counts; this release ships no data, so the
  module skips with that reason.

## Product surfaces that are not here

- **The hosted multi-tenant app.** No sign-in, no Supabase Auth, no broker web
  app in the self-host profile, no admin screens over usage, no billing.
- **The built-in PropAI assistant.** `POST /api/ai/chat` answers 410: the
  owner retired it (paid provider cost) in favour of an external agent over
  MCP. Its persistence test is gone with it.
- **The retired agent surfaces.** `routers.social_flow._openclaw_agent_config` is
  gone with them; `tests/test_social_flow_openclaw.py` skips with that reason.
- **WhatsApp Business API direct messages as an ingestion source.** The WABA
  webhook answers and records the event, then ignores the message: brokers
  submit listings and requirements through the app or MCP, not as DMs to a
  business number. The storage path below that decision is unreachable.
- **Parts of the Go ingest client.** `services/whatsmeow-ingestor/dm_capture.go`
  is not in the tree, so the three tests that read it skip with that reason.
- **Background workers and embeddings.** No extraction workers, no pgvector data,
  so `raw_message_semantic_search` has nothing to search.

- **The operator backfill scripts.** `scripts/` is not in the tree: the source
  evidence backfill, the replay corpus builder and the repair appliers are
  operator tooling run against the hosted database. The two tests that imported
  them are gone with them; the gate behaviour they described is pinned in
  `tests/test_source_grounded_listing_regressions.py`.

## Deliberately not attempted

- **A model key.** The self-host profile runs with `EXTRACTION_AI_ENABLED=false`.
  Extraction is the deterministic parser; a message it cannot read stays stored
  and produces no card rather than a guessed one.
- **ChatGPT.** It needs a public HTTPS MCP endpoint with authentication; this
  profile has no sign-in, so its HTTP transport refuses tool calls. The README
  says so where it matters.
