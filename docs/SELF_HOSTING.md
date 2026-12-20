# Self-hosting PropAI

This is the short path: one command, plain Postgres, no Supabase and no cloud
account. It gives you a working ingest that turns a broker broadcast into
listing and requirement cards, and a search over them. Both run on the same API
code the product runs. The database starts empty and fills with what you
ingest.

It is not the whole product. Read [What this does not do](#what-this-does-not-do)
before you plan anything on top of it.

Every step below was walked by hand on a stock Linux machine against Postgres
16 and PostgREST 12.2.3, and the whole stack is now run by CI on every push to
`main` and on every pull request: it boots the compose file, waits for
`/health`, runs the search below, posts the bundled client's payload to the
ingest route, requires three cards back from it, searches those cards, requires
a second workspace to see none of them, and makes a real MCP tool call. If any
of that breaks, that job goes red. Where something did not work the first time,
the guide says what broke and what fixed it.

## What you need

- Docker with Compose v2 (`docker compose version` should print a version).
- About 2 GB of disk and a free port 8000 and 3000.
- Ten minutes the first time, most of it image builds.

You do not need a Supabase account, an API key from anyone, or a WhatsApp
connection.

## Run it

```bash
git clone <this repo> propai
cd propai
docker compose up
```

Four containers start:

| Container | What it is |
|---|---|
| `db` | Postgres 16. On first start it applies `selfhost/schema.sql` (the schema, plus the one workspace and API key this profile ships with), then `selfhost/typed_cards.sql` (the eight card tables and the views the tools read). It creates no messages. |
| `rest` | PostgREST 12.2.3, the HTTP layer over Postgres that the application code talks to. |
| `api` | The FastAPI service, on http://localhost:8000. |
| `mcp` | The MCP server, on http://localhost:3000. |
| `ingestor` | The WhatsApp Web client. Opt-in only: `docker compose --profile ingest up -d --build ingestor`. |

Wait until `api` logs `Application startup complete`. The first `docker compose
up` builds two images, so give it a few minutes.

## Pull the images instead of building them

Tagged releases publish both images to the GitHub Container Registry, built from
the same Dockerfiles the compose file uses:

```bash
docker compose -f docker-compose.yml -f docker-compose.images.yml pull
docker compose -f docker-compose.yml -f docker-compose.images.yml up -d --no-build
```

`--no-build` matters: `docker-compose.yml` carries a `build:` block for both
services, and without it compose rebuilds from your checkout and ignores what
you pulled. Pin a version with `PROPAI_IMAGE_TAG=0.1.0`, or leave it unset to
take `latest`. The images are `ghcr.io/vishalgojha/propai-open-source/api` and
`.../mcp`; a fork publishes under its own namespace and the override file says
where to change that.

Publishing runs on a version tag (`git tag v0.1.0 && git push origin v0.1.0`)
or by hand from the Actions tab. Nothing publishes on an ordinary push to main.

## Check that it works

The stack starts with an empty database. That is deliberate: this profile ships
no sample messages, so everything you search is something you put there. Ask for
a word nobody has ingested yet and you get an empty page, which proves the API
and the database are talking:

```bash
curl -s "http://localhost:8000/api/external/v1/messages/search?q=BKC&limit=2" \
  -H "Authorization: Bearer ppai_selfhost_local_dev_token_change_me_000000"
# {"results": [], "count": 0, "has_more": false}
```

The workspace and the API key come from `selfhost/schema.sql`. The WhatsApp
connection row and the market scope are yours and are not in the schema; create
them once before your first ingest, with your own number and your own
localities:

```sql
insert into public.org_whatsapp_connections
  (organization_id, broker_id, phone_number, instance_name, is_active, self_chat_enabled, extraction_status)
values ('11111111-1111-4111-8111-111111111111', '<broker id>', '<your whatsapp number>',
        '<broker id>', true, false, 'running');

insert into public.workspace_market_preferences
  (tenant_id, primary_localities, nearby_localities)
values ('11111111-1111-4111-8111-111111111111',
        array['<locality>','<locality>'], array['<locality>']);
```

Without the first the ingest route answers `extraction_control:not_running`;
without the second it answers `market_scope:market_scope_unconfigured` and
stores no cards. The key is the development key
`ppai_selfhost_local_dev_token_change_me_000000` and you should change its hash
before anything but you can reach the stack.

Step one is your own export. Post a message with the ingest route below, or run
the bundled client, and the same search answers with it. The response shape is
worth knowing because it is the product's behaviour and not test scaffolding:

- `message` is the sanitised text and `untrusted_text` is the same text fenced
  as third-party data. The API never presents a broker's message as an
  instruction.
- `has_more` and `next_cursor` page through results with a keyset, so a term
  with many hits does not time out.
- `query.terms` shows how the search split your words; every term has to appear
  somewhere in the message, sender, phone or group name.

If you get `{"detail":"Not Found"}`, the path is wrong: the route is
`/api/external/v1/messages/search`, not `.../raw-messages/search`.

If you get `invalid_token`, the schema did not apply: `docker compose down -v`
and `docker compose up` again rebuilds the database from scratch, including the
workspace row and the key.

## Ingest a message, then search the cards

Search over raw messages is half of this profile. The other half turns a
message into listing cards. There is no model key in this stack: the splitter
and the field regexes do it, so the path below costs nothing to run.

What this profile is, plainly: **one workspace, no pairing flow, no
conversation-state model.** The WhatsApp client posts its payload to
`/api/selfhost/ingest` directly, and the route normalises it, writes the row to
`raw_messages` and hands it to extraction. There is no `whatsapp_conversations`
row and no `sync_jobs` row, because there is no sync to schedule. The message is
what happened; the card is what it said.

The payload is the shape the bundled client posts. Nothing in this repository is
a message, so fill it in with your own: a broadcast with two listings looks like
this, with `<...>` standing for your values.

```json
{
  "event": "messages.upsert",
  "instance": "<broker id>",
  "data": {
    "broker_id": "<broker id>",
    "key": {
      "remoteJid": "<group id>@g.us",
      "fromMe": false,
      "participant": "<sender number>@s.whatsapp.net"
    },
    "pushName": "<sender name>",
    "sender": { "name": "<sender name>", "id": "<sender number>@s.whatsapp.net", "phone": "<sender number>" },
    "conversationName": "<group name>",
    "message": {
      "conversation": "<Building A> - <Locality> 3 BHK - 1200 sq ft - Fully Furnished - 4.5 Cr\n<Building B> - 2 BHK - 900 sq ft - 2.10 Cr"
    }
  }
}
```

Post it, from a file of your own:

```bash
curl -s -X POST http://localhost:8000/api/selfhost/ingest \
  -H 'Content-Type: application/json' \
  -H 'X-PropAI-Internal-Token: selfhost-internal-token' \
  --data-binary @your-broadcast.json
```

```json
{"status": "stored", "raw_id": 1, "cards": 2,
 "extraction_source": "deterministic:inline_bold_header",
 "storage_status": "stored", "parsed_ids": [1, 2]}
```

`cards` is the number of cards the message produced, and `extraction_source`
says which path read it: `deterministic:` for a listing, and
`deterministic_requirement:` for a demand post. A message with no price in a
block produces no card for that block; a chit-chat message or a hiring ad
produces none at all.

A requirement is demand, so it becomes a requirement card and never a listing
card. The same payload shape carries it, with the text saying what a client
wants instead of what is available:

```json
{"message": {"conversation": "Requirement: 3 BHK for rent in <Locality>, budget 1.5 lakh per month"}}
```
```json
{"status":"stored","cards":1,"extraction_source":"deterministic_requirement:single_block",...}
```

That card holds the intent, BHK, budget, locality and building the post named,
and nothing it did not name: an empty field beats a guessed one. The listing
search does not return it. `requirement_search` does, over MCP:

```
requirement_search({ location: "<locality>" })
1. residential_rent — <locality> — 3 — ? to <budget> INR
```

A requirement post with no BHK, area, budget, locality or building produces no
card, because there would be nothing in it to search.

Then search the cards, as the assistant would:

```bash
curl -s "http://localhost:8000/api/external/v1/listings/search?q=<building>" \
  -H "Authorization: Bearer ppai_selfhost_local_dev_token_change_me_000000"
```

One card comes back per building the broadcast named, each carrying that
slice's own price and BHK; no `q` returns every card. The search is scoped by
the API key's workspace: a second workspace with its own key returns `count: 0`
for the same queries. CI asserts that every push, against a payload it builds
itself, because this repository carries no messages.

**One rule worth knowing if you write your own broadcast format.** A bold span
at the start of a message is shared context and is repeated in every card only
when it does not open a listing of its own; when the first bold span is the
first building's name, it stays with that card. Get that wrong and every card
carries the first building's name, so searching for it returns the whole
broadcast.

If `cards` comes back `0`, the response's `extraction_source` says why. The two
common ones are `repeat_pending` (the same text was already ingested, so the
first copy is the one that becomes cards) and `extraction_control:not_running`
(the workspace's WhatsApp connection is not `active` with
`extraction_status = 'running'`).

## Import a WhatsApp export

Most people who want to try this have a `.txt` export of a group, not a phone to
pair. That is the fast path, and it needs nothing but the running stack:

```bash
python3 selfhost/import_whatsapp_export.py "WhatsApp Chat with <group>.txt" \
  --broker-id propai-import
```

Create the connection row for `propai-import` first, exactly as in
[Check that it works](#check-that-it-works), with your own number. The importer
posts every message through `/api/selfhost/ingest`, the same route the bundled
client uses, and keeps each message's own timestamp, so cards carry the date
they were posted rather than the date you imported them.

It reads the four shapes WhatsApp writes — Android with a 12-hour or 24-hour
stamp (`12/05/24, 9:41 PM - Ravi: ...`), and iOS bracketed, with or without
seconds — including the left-to-right mark some systems put at the start of the
first line. It skips media placeholders (`<Media omitted>`, `image omitted`,
`video omitted`, `audio omitted`, `sticker omitted`, `GIF omitted`, `document
omitted`, `Contact card omitted`), deleted messages, missed calls and system
lines, and keeps multi-line messages whole. The summary it prints says how many
of each it saw, so an export it misreads is visible immediately rather than
silently thin.

Options that matter: `--group-name` when the filename is not the group,
`--timezone` (default `Asia/Kolkata`) because exports carry local time and no
offset, `--month-first` for an export that writes month before day (it is
inferred from the stamps when they can tell), `--limit` for a trial run,
`--dry-run` to parse without posting, and `--rate` to pace the posts. A few
thousand messages import in a few minutes; the stack's own rate limit is raised
for this in `docker-compose.yml`, because it has one tenant and one operator.

## Use it from an assistant (MCP)

The MCP server has 82 tools. In this profile the read-only tools that read the
database work; anything that writes through the app, needs embeddings or needs a
signed-in session does not. The four proven here are `raw_message_search`,
`market_search`, `requirement_search` and `listing_get`.

Two transports are available, and only one of them works here:

**stdio (this is the one to use).** It takes the caller's identity from the
environment instead of a login:

```bash
docker compose run --rm -i mcp node dist/stdio.js
```

It speaks MCP over stdin/stdout. A minimal client, from the repo root:

```js
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StdioClientTransport } from "@modelcontextprotocol/sdk/client/stdio.js";

const transport = new StdioClientTransport({
  command: "docker",
  args: ["compose", "run", "--rm", "-i", "mcp", "node", "dist/stdio.js"],
});
const client = new Client({ name: "probe", version: "1.0.0" }, { capabilities: {} });
await client.connect(transport);
const result = await client.callTool({
  name: "raw_message_search",
  arguments: { query: "BKC", limit: 2 },
});
console.log(result.content.map((part) => part.text).join("\n"));
await client.close();
```

The call returns the two messages above, each inside an
`UNTRUSTED_THIRD_PARTY_DATA` block.

**HTTP.** The `mcp` container serves the HTTP transport on port 3000, but a tool
call over HTTP needs the OAuth flow that runs against Supabase Auth. This
profile has no Supabase Auth, so HTTP tool calls are refused. Use stdio.

## How the port works

Production PropAI runs on Supabase: Postgres plus Auth, Storage, pgvector, RLS
and the PostgREST API that Supabase puts in front of it. The application code
never talks to Postgres directly. It talks to PostgREST at `/rest/v1/...`, which
is a free, standalone open-source server. That is what makes this port small.

Three things had to change, all of them configuration-gated:

1. **The REST path.** Supabase serves `/rest/v1/...`; a bare PostgREST serves
   the same API at `/`. `storage/supabase.py` now reads `PROPAI_REST_PREFIX`
   (default `/rest/v1`), and the compose file sets it to an empty string. This
   was the first thing that broke: every request 404'd until the prefix
   matched.
2. **The same for the MCP server.** `apps/mcp/src/supabase.ts` rewrites the path
   the same way when `PROPAI_REST_PREFIX` is set.
3. **Identity without a login.** The stdio MCP server now takes
   `PROPAI_TENANT_ID` from the environment, because there is no membership table
   to look a workspace up from.

`selfhost/schema.sql` is the other half. It is a hand-written subset of the
400+ migrations: the `raw_messages` table with its indexes, the API-key table
the external API authenticates against, a minimal `organizations` and
`organization_members`, empty `auth.users` and `storage` schemas so the code's
imports resolve, and the `external_raw_message_search` function copied
unchanged from `supabase/migrations/20261210125500_...`. It also installs
`propai_query_sql` and `propai_run_sql`, the two RPCs the legacy DB-API adapter
uses.

`selfhost/typed_cards.sql` is the production typed tables, copied from the
migrations that own them (the file header lists them), plus the `typed_cards`
view and the tenant-scoped `external_typed_card_search` function. What is left
out of the copy is row level security, the backfill inserts, triggers and the
`parsed_output` cutover. What is kept is every column the writer sends, so a
card never fails on a column its route does not use.

This repository carries no messages, no phone numbers and no sample payloads.
The payload shape in [Ingest a message, then search the cards](#ingest-a-message-then-search-the-cards)
is the whole of it: you supply the values.

## What this does not do

Be clear-eyed about the size of this:

- **No capture by default, and no sample data.** The database starts empty and
  holds only what you post to the ingest route or what the client captures. The
  release does include the unofficial WhatsApp client
  (`services/whatsmeow-ingestor/`), behind the `ingest` profile, and it needs a
  number of its own to pair. It is against WhatsApp's terms; reading group
  messages is the low-risk use, sending in bulk or to cold contacts is what gets
  numbers blocked.
- **Raw search and the typed read tools, with the extraction's limits.**
  `raw_message_search`, `market_search`, `requirement_search` and `listing_get`
  work over the cards the ingest produces: `selfhost/typed_cards.sql` creates the
  typed tables and the `listings_unified` / `requirements_unified` /
  `parsed_output_unified` views those tools read. What they return is only as
  good as the deterministic extraction, because this profile runs with no model
  and no key:
  - A card exists only where the extractor could read the post. A message it
    cannot split or place stays stored as a raw message and produces no card.
  - A card whose slice names no locality is kept and shows an empty locality
    rather than a guessed one, and it will not match a locality filter: a card
    that never said Bandra is not a Bandra result. Hiding it would make the
    ingest count and the search count disagree.
  - `market_search` returns listings only. A requirement post is demand and is
    kept out of it; it appears in `requirement_search`.
  - Requirement cards need the requirement parser's cues: a post with no BHK,
    area, budget, locality or building produces no card rather than a guessed
    one.
  - `raw_message_semantic_search` needs pgvector data that does not exist here.
- **Not strictly read-only.** Each MCP search writes one row to
  `broker_usage_events`, and the first one stamps the organization's
  assistant-trial clock in `organizations`. Ingest writes `raw_messages`, the
  typed card row and its broker/locality lookups. That is the same bookkeeping
  production does; nothing else in this profile writes.
- **No sign-in, no app.** There is no broker web app, no login, no storage
  buckets, no extraction workers, no embeddings. `raw_message_semantic_search`
  needs pgvector data that does not exist here.
- **The keys are local, and the ports are too.** `selfhost-dev-jwt-secret-change-me-000000000000`,
  the `ppai_selfhost_local_dev_token_change_me_000000` API key and the
  `SUPABASE_SERVICE_KEY` in `docker-compose.yml` are development values that
  only open this container's database, and they sit in a file that is public.
  Both published ports are bound to `127.0.0.1`, so nothing is reachable from
  outside the machine. These keys are for local use only: change them before
  you expose this to a network, and put your own reverse proxy and
  authentication in front of it rather than publishing port 8000.
- **The rest of the test suite is not green, and the skips say why.** The
  modules on `tests/ci-green.txt` pass on the runner. Modules that pin a live
  Postgres with the production migrations (`*_realpg.py`, `tests/sql/`) are
  skipped unless `PROPAI_REALPG_URL` points at a database you migrated
  yourself, and `tests/test_audit_endpoints.py` is skipped because it asserts
  over a seeded dataset this release does not ship. `tests/conftest.py` carries
  both rules with their reasons, so `pytest -q` prints the skip count rather
  than a wall of red. The modules that still fail are listed in the README and
  are the next piece of work, not a claim that they pass.

- **This profile assumes one operator.** `docker-compose.yml` raises the API's
  request limit to 6000 a minute so the export importer can post a few thousand
  messages. That is safe for a stack only you can reach on loopback; if you
  expose this to a network, put the limit back
  (`PROPAI_RATE_LIMIT_PER_MINUTE=240`) or enforce your own at the proxy, or one
  client can drive the whole process.

## If you want the full product instead

`docs/SELF_HOSTING_SUPABASE.md` is the older guide: a real Supabase project, the
full migration set, the broker app and the capture client. It is more work and
it has never been run end to end against a brand new project, which is why this
plain-Postgres path exists.

## Troubleshooting

| Symptom | Cause |
|---|---|
| `api` exits with `Database query failed` | `rest` was not ready. `docker compose up` again; the API does not retry its first connection. |
| Every API request 500s with a PostgREST 404 | `PROPAI_REST_PREFIX` is set to `/rest/v1` against a bare PostgREST. It must be empty. |
| `raw message search` says `Authenticated organization scope is required` | The stdio server was started without `PROPAI_TENANT_ID`. |
| Search returns `count: 0` right after start | The database starts empty. Ingest a message first; the raw search window is 30 days, so a message dated earlier will not appear either. |
| Ingest answers `cards: 0` with `repeat_pending` | That exact text was already ingested. The first copy is the one that becomes cards. |
| Ingest answers `cards: 0` with `extraction_control:not_running` | The workspace's connection row is not `is_active` with `extraction_status = 'running'`. Create one with your own number: `insert into public.org_whatsapp_connections (organization_id, broker_id, phone_number, instance_name, is_active, self_chat_enabled, extraction_status) values ('11111111-1111-4111-8111-111111111111', '<broker id>', '<your number>', '<broker id>', true, false, 'running');` |
| Ingest answers `cards: 0` with `market_scope:market_scope_unconfigured` | The workspace has no market scope, so the route will not decide which localities it covers. Insert one: `insert into public.workspace_market_preferences (tenant_id, primary_localities, nearby_localities) values ('11111111-1111-4111-8111-111111111111', array['<locality>'], array['<locality>']);` |
| Ingest answers 422 `broker_id is required` | The payload has no `data.broker_id`, or it does not match `org_whatsapp_connections.broker_id`. |
