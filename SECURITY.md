# Security

PropAI is archived software. It is published for reference and self-hosting, not maintained as a product. That does not make security reports unwelcome — if you find something that could hurt someone running it, say so.

## Reporting

Open a private security advisory on this repository (Security → Advisories → Report a vulnerability). Please do not open a public issue for anything exploitable.

There is no bug bounty and no response-time commitment.

## What to know before you deploy it

- **The service role key is a master key.** It bypasses row-level security. Keep it server-side, in the API and worker environment only. Never in a `NEXT_PUBLIC_*` variable, never in a client bundle.
- **Row-level security is the tenant boundary.** The migrations define policies that scope rows to an organisation. If you add tables or write raw SQL that runs as the service role, you are outside those policies and responsible for the scoping yourself.
- **Webhook payloads are untrusted input.** Message text is attacker-controlled. The application fences it as third-party data before it reaches an assistant, but if you build on top, keep that assumption.
- **Rotate everything you did not generate.** The `.env.example` file holds placeholders only. If you copy configuration from anywhere else, replace every token, key and secret with your own.
- **The release contains no live credentials.** The tree was audited for keys, tokens, connection strings, phone numbers and personal names before publication; see `RELEASE-EXCLUSIONS.md`. If you believe something slipped through, report it privately rather than opening an issue with the value in it.

## Known limitations

- The application was written for a small trusted operator set. Admin screens assume the operator is trusted.
- The public site and the broker app share one Supabase project by design; separation is by organisation and role, not by deployment.
- Some optional integrations (Google Drive, Google Places, model providers) receive data you send them. Check their terms before pointing them at real customer data.
