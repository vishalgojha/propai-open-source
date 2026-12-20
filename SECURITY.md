# Security

## Reporting a vulnerability

Report privately through GitHub's security advisory flow on this repository
("Security" → "Report a vulnerability"). Please do not open a public issue for
anything that could be exploited.

There is no support commitment and no bounty. A clear report with reproduction
steps is the most useful thing you can send.

## What this repository is, and what that means for you

This is a wound-down product published as source. It is not a hosted service and
nobody is operating it for you.

- **The development keys in `docker-compose.yml` are public and open this
  stack's own database only.** They are in the file, so they are not secrets. The
  published ports bind to `127.0.0.1`. If you expose this stack to a network,
  replace the JWT secret, the service key and the API key first, and put your own
  authentication in front of it.
- **The WhatsApp client is unofficial and against WhatsApp's terms.** It sits
  behind the `ingest` compose profile so it never starts by accident. Reading and
  ingesting group messages is the low-risk use; sending in bulk or to cold
  contacts is what gets numbers blocked.
- **Ingested messages are untrusted third-party content.** The API returns them
  fenced as `UNTRUSTED_THIRD_PARTY_DATA`, and the extraction path treats them as
  data, never as instructions. If you build on this, keep that boundary: a
  message that tells your agent to do something is a message, not a request.
- **The rate limit in the compose profile is raised for one operator.** A public
  deployment should put it back (`PROPAI_RATE_LIMIT_PER_MINUTE`) or enforce its
  own at the proxy.
