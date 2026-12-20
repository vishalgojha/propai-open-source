# What is not in this release, and why

This repository is a clean, single-commit copy of a private production repository. Nothing was copied from that repository's git history; the tree was exported at one commit and re-committed fresh.

## Removed entirely

**The WhatsApp capture client.** `services/whatsmeow-ingestor/` and `tools/pairing-proof/` contained an unofficial WhatsApp Web client built on `whatsmeow`, plus the pairing-code tooling around it. It is not published: running it breaks WhatsApp's terms of service and gets the number banned, and shipping a tool whose main effect is to get a stranger's phone number banned is not a useful thing to hand out. Ingest is documented as bring-your-own-channel in `docs/SELF_HOSTING.md`: the official Cloud API webhook, or your own adapter posting the normalised message shape.

**Internal working documents.** Audit reports, incident writeups, deployment and migration notes, ops runbooks, remediation plans, task completion reports, and the contact-disclosure proposal. They describe a specific live deployment, name people and incidents, and are not needed to run the software. Engineering documentation that explains the code (architecture, product, data quality, decisions, the API contract, the design system) is kept.

**Test fixtures and browser QA scripts.** `tests/fixtures/` held captured message text. The `frontend/*verify*.mjs` scripts drove a browser against the live app with a hardcoded session shape and project reference. Both are gone; the tests that depended on them are marked in `docs/SELF_HOSTING.md` as needing a database you supply.

**Agent and editor instruction files.** `AGENTS.md`, `frontend/AGENTS.md`, `frontend/CLAUDE.md` and `.agents/` were scaffolding for the author's own tooling, not part of the product.

**A message corpus document** that pointed at local exports of WhatsApp chat archives, and a generated data-flow audit diagram (`docs/architecture/generated/`) whose title and content described an internal review. The schema and dependency diagrams next to it are kept.

## Sanitised

Everything below was replaced with synthetic values, consistently across the tree so that a value written with and without a country code still maps to the same placeholder:

- **Phone numbers.** Every Indian mobile number in the tree, in every format it was written — plain, `+91`, spaced, dashed, and inside WhatsApp JIDs — now maps to a `90000xxxxx` placeholder. About 110 distinct values were replaced; the sweep was re-run until a scan of all formats returned nothing that was not synthetic.
- **Personal names and firm names.** Broker and family names in tests, seeds and sample payloads were replaced with neutral placeholders, along with the broker firm and WhatsApp group names used as test fixtures (broadcast channels, agency names, a broker signature line).
- **Infrastructure.** The production Supabase project reference, the server IP, internal Coolify resource identifiers, internal email domains and the personal addresses hardcoded in a few defaults.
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
