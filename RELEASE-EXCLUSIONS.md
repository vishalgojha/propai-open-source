# What is not in this release, and why

This repository is a clean, single-commit copy of a private production repository. Nothing was copied from that repository's git history; the tree was exported at one commit and re-committed fresh.

## Removed entirely

**Nothing about capture.** The WhatsApp client is in the release, not out of it. See [the section below](#the-whatsapp-client-is-included) for what changed and why.

**Internal working documents.** Audit reports, incident writeups, deployment and migration notes, ops runbooks, remediation plans, task completion reports, and the contact-disclosure proposal. They describe a specific live deployment, name people and incidents, and are not needed to run the software. Engineering documentation that explains the code (architecture, product, data quality, decisions, the API contract, the design system) is kept.

**Test fixtures and browser QA scripts.** `tests/fixtures/` held captured message text. The `frontend/*verify*.mjs` scripts drove a browser against the live app with a hardcoded session shape and project reference. Both are gone; the tests that depended on them are marked in `docs/SELF_HOSTING.md` as needing a database you supply.

**Agent and editor instruction files.** `frontend/AGENTS.md`, `frontend/CLAUDE.md` and `.agents/` were scaffolding for the author's own tooling, not part of the product. The release does carry an `AGENTS.md` at the root, but it was written for this repository: layout, how to run it, and the rules below.

**A message corpus document** that pointed at local exports of WhatsApp chat archives, and a generated data-flow audit diagram (`docs/architecture/generated/`) whose title and content described an internal review. The schema and dependency diagrams next to it are kept.

## The WhatsApp client is included

An earlier draft of this release cut `services/whatsmeow-ingestor/` and `tools/pairing-proof/`. It should not have. The capture client is the product: without it the repository is a search engine over messages someone else has to deliver, and the ingestion half of the pipeline, the part that actually turns a broker group into rows, would be missing from a release that claims to show how the thing worked.

It is back, and it is opt-in. The compose file puts the ingestor behind the `ingest` profile, so `docker compose up` still starts only the search stack; nothing starts a WhatsApp client unless you ask for one by name. Nothing in CI builds or runs it.

What it is: an unofficial WhatsApp Web client built on [`go.mau.fi/whatsmeow`](https://github.com/tulir/whatsmeow), the same open-source library anyone can install. Using it is against WhatsApp's terms of service. Reading and ingesting group messages, which is what it does, is the low-risk use. The risk is in sending: bulk or cold messages, or a new number that suddenly messages a lot, is what gets numbers blocked and reported. This service reads. If you extend it to send, that is your call and your number.

## Sanitised

Everything below was replaced with synthetic values, consistently across the tree so that a value written with and without a country code still maps to the same placeholder:

- **Phone numbers.** Every Indian mobile number in the tree, in every format it was written — plain, `+91`, spaced, dashed, and inside WhatsApp JIDs — now maps to a `90000xxxxx` placeholder. About 110 distinct values were replaced; the sweep was re-run until a scan of all formats returned nothing that was not synthetic.
- **Personal names and firm names.** Broker and family names in tests, seeds and sample payloads were replaced with neutral placeholders, along with the broker firm and WhatsApp group names used as test fixtures (broadcast channels, agency names, a broker signature line).
- **Infrastructure.** The production Supabase project reference, the server IP, internal Coolify resource identifiers, internal email domains and the personal addresses hardcoded in a few defaults.
- **The restored WhatsApp client.** `services/whatsmeow-ingestor/` and `tools/pairing-proof/` were swept the same way. Two real mobile numbers in the tests, one of them the operator's own, became the `9000000093` and `9000000094` placeholders; a test caption naming a broker became a neutral one; the hosted-service defaults in `main.go` became `http://localhost:8000`; the Supabase pooler example lost its region. The Go module paths name this repository instead of the private one. No session state, `creds.json`, device data or pairing proof carrying a number is in the tree: the session lives in Postgres.
- **Tenant identifiers.** Organisation ids quoted in test comments and the local CRM export header were replaced.
- **Real message samples.** Three test modules used verbatim broker posts from live groups as fixtures, including one broker's name, email and mobile in the message body. Those are now neutral messages that exercise the same parse patterns; the parser contract the tests pin is unchanged.

## Domains in the code

Product copy and templates still mention the original hosted domains (`app.propai.live`, `www.propai.live`, `api.propai.live`) — in onboarding text, outreach templates, the privacy page and the MCP setup screen. Those are strings a self-hoster will want to replace with their own hostnames.

The functional defaults that decide where the application actually sends traffic are environment-driven: `FRONTEND_URL`, `PUBLIC_WWW_URL`, `NEXT_PUBLIC_SITE_URL`, `NEXT_PUBLIC_API_URL`. Their fallbacks point at `localhost`, not at the original deployment.

## Deliberately kept

- **Founder attribution.** The public pages name the author and link his profile. That is how the live site already reads and it is accurate.
- **Mumbai locality and building reference data.** Public information, used by the locality resolver.
- **The broker outreach copy** in `frontend/src/app/brokers/outreach/`. It is the author's own template, published as part of the product.

## What was never in scope

No production database dump, no captured messages, no media, no credentials, no customer list. If you find any of those in this repository, treat it as a bug and open a security advisory (see `SECURITY.md`).
