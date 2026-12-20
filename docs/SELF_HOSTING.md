# Self-hosting PropAI

This is the short path: one command, plain Postgres, no Supabase and no cloud
account. It gives you a working search over a seeded set of WhatsApp broker
messages, served by the same API and MCP code the product runs.

It is not the whole product. Read [What this does not do](#what-this-does-not-do)
before you plan anything on top of it.

Every step below was walked by hand on a stock Linux machine against Postgres
16 and PostgREST 12.2.3, and the whole stack is now run by CI on every push to
`main` and on every pull request: it boots the compose file, waits for
`/health`, runs the search below, and makes a real MCP tool call. If the
compose file breaks, that job goes red. Where something did not work the first
time, the guide says what broke and what fixed it.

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
| `db` | Postgres 16. On first start it applies `selfhost/schema.sql` and then `selfhost/seed.sql`. |
| `rest` | PostgREST 12.2.3, the HTTP layer over Postgres that the application code talks to. |
| `api` | The FastAPI service, on http://localhost:8000. |
| `mcp` | The MCP server, on http://localhost:3000. |

Wait until `api` logs `Application startup complete`. The first `docker compose
up` builds two images, so give it a few minutes.

## Check that it works

The seed creates one workspace, one API key and 300 synthetic broker messages
spread over the last 20 days. Ask for messages mentioning BKC:

```bash
curl -s "http://localhost:8000/api/external/v1/messages/search?q=BKC&limit=2" \
  -H "Authorization: Bearer ppai_selfhost_local_dev_token_change_me_000000"
```

You should get JSON back that starts like this:

```json
{
  "results": [
    {
      "id": 299,
      "group_name": "Khar Santacruz Deals",
      "sender": "Priya Nair",
      "sender_phone": "9000000016",
      "message": "1 BHK available on rent in Ten BKC, BKC. 1620 sqft, fully furnished. Rent ₹0.59 Lakh/month. Brokerage applicable.",
      "timestamp": "2026-12-20T14:30:33+05:30",
      "is_group": true,
      "untrusted_text": "<<<UNTRUSTED_THIRD_PARTY_DATA ... >>>"
    }
  ],
  "count": 2,
  "has_more": true
}
```

A few things worth noticing in that response, because they are the product's
actual behaviour and not test scaffolding:

- `message` is the sanitised text and `untrusted_text` is the same text fenced
  as third-party data. The API never presents a broker's message as an
  instruction.
- `has_more` and `next_cursor` page through results with a keyset, so a term
  with many hits does not time out.
- `query.terms` shows how the search split your words; every term has to appear
  somewhere in the message, sender, phone or group name.

If you get `{"detail":"Not Found"}`, the path is wrong: the route is
`/api/external/v1/messages/search`, not `.../raw-messages/search`.

If you get `invalid_token`, the database was not seeded, or it was seeded
before `selfhost/seed.sql` existed. `docker compose down -v` and `docker compose
up` again rebuilds it from scratch.

## Use it from an assistant (MCP)

The MCP server has 82 tools. In this profile only the read-only ones work,
because there is no sign-in and no capture pipeline.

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

`selfhost/seed.sql` is generated by `selfhost/generate_seed.py`. The messages
are synthetic, the phone numbers are in the `9000000xxx` range the tests already
use, and the content is ordinary Mumbai broker shorthand so that search has
something realistic to match. Regenerate with:

```bash
python3 selfhost/generate_seed.py > selfhost/seed.sql
```

## What this does not do

Be clear-eyed about the size of this:

- **No capture by default.** The compose stack serves the 300 seeded messages
  and nothing else. To use your own history you have to get it into
  `raw_messages` yourself. The release does include the unofficial WhatsApp
  client (`services/whatsmeow-ingestor/`), but it is behind the `ingest`
  profile and needs a number of its own to pair. It is against WhatsApp's
  terms; reading group messages is the low-risk use, sending in bulk or to
  cold contacts is what gets numbers blocked.
- **Raw search only.** `raw_message_search` works. `market_search`,
  `requirement_search`, `listing_get` and the rest read the typed listing tables
  and the unified views, which this schema does not create. They will return
  empty or error.
- **Not strictly read-only.** Each MCP search writes one row to
  `broker_usage_events`, and the first one stamps the organization's
  assistant-trial clock in `organizations`. That is the same bookkeeping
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
- **The rest of the test suite still fails.** The five modules listed in the
  README pass; 130 tests in other modules do not, and 145 need a live Postgres.
  This profile does not change that.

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
| Search returns `count: 0` for a word you know is in the seed | The default window is 30 days; the seed is dated relative to when it was generated. Regenerate the seed to move it to today. |
