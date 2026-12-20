# whatsmeow-ingestor

> **This is an unofficial WhatsApp Web client.** It connects to WhatsApp the way
> the web app does, not through the official Cloud API, which is against
> WhatsApp's terms of service. Reading and ingesting group messages is the
> low-risk use, and it is what this service was built for. The risk sits in
> sending: bulk or cold messages, or a new number that suddenly messages a lot,
> is what gets numbers blocked and reported. This service reads; if you extend
> it to send, that is the part to think about first.

The service the product actually ran on. It pairs a WhatsApp account, captures
messages from the groups that account is in, and posts them to the API's
webhook. It is a Go binary built on [`go.mau.fi/whatsmeow`](https://github.com/tulir/whatsmeow).

## It does not start by itself

The compose file puts this service behind the `ingest` profile, so a plain
`docker compose up` starts the search stack and nothing else:

```bash
docker compose --profile ingest up -d --build ingestor
```

Nothing in CI builds or starts it. If you never ask for the profile, you never
get a WhatsApp client.

## What it needs

| Variable | What it is |
|---|---|
| `DATABASE_URL` | Postgres connection string. The WhatsApp session is stored in this database, not in a file. |
| `SUPABASE_URL`, `SUPABASE_SERVICE_KEY` | Used for media upload and the API's storage layer. The self-host compose file fills these with the local development values. |
| `PROPAI_API_URL` | Where the API lives. Defaults to `http://localhost:8000`. |
| `PROPAI_WEBHOOK_URL` | Where captured messages are posted. Defaults to `http://localhost:8000/webhook`. |
| `PROPAI_INTERNAL_TOKEN` | Shared secret the API checks on ingest. |

Pairing is done from the broker app or by the pairing tooling in
`tools/pairing-proof/`. The session lives in Postgres, so a restarted container
reconnects to the account it already paired.

## Tests

```bash
cd services/whatsmeow-ingestor && go test ./...
```

They use `go-sqlmock` and a fake WhatsApp client; nothing here talks to
WhatsApp or needs a phone number.
