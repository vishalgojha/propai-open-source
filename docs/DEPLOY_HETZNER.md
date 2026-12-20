# Deploying on a fresh Hetzner VM

**Status: a checklist that has not been run end to end.** It is assembled from the Dockerfiles, the code, and the parts of `SELF_HOSTING.md` that were exercised on a laptop. Expect to correct it as you go. No cost figures are given because none were verified against Hetzner's current pricing.

Target shape: one VM running the API, the workers, the broker app and the public site under systemd, Caddy in front for TLS, and a Supabase project for the database.

## 1. Server

In the Hetzner console, create an Ubuntu 24.04 VM. A shared-vCPU instance (CPX or CX line) with 4 GB RAM is a sane start for a test; the workers are the memory-hungry part. Add your SSH key and do not enable password login.

Then firewall twice:

**Hetzner Cloud Firewall** (outside the box): allow 22/tcp from your IP only, 80/tcp and 443/tcp from anywhere. Deny the rest.

**ufw** (on the box):

```bash
ufw default deny incoming
ufw default allow outgoing
ufw allow from <your-ip> to any port 22 proto tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw enable
```

Nothing else is exposed. The API binds to 127.0.0.1; only Caddy listens publicly.

## 2. Two accounts, kept separate

Provisioning runs as `root`. The application runs as an unprivileged user with no sudo.

```bash
# as root
adduser --disabled-password --gecos "" propai
passwd -l propai
mkdir -p /srv/propai /etc/propai
chown propai:propai /srv/propai
```

## 3. Packages

```bash
# as root
apt update && apt install -y git curl ufw debian-keyring debian-archive-keyring apt-transport-https
apt install -y python3.12 python3.12-venv python3-pip
curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
apt install -y nodejs
node --version    # expect v20.x
```

Caddy:

```bash
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | tee /etc/apt/sources.list.d/caddy-stable.list
apt update && apt install -y caddy
```

## 4. Supabase project

Create the project in the Supabase dashboard. From a workstation with the Supabase CLI:

```bash
supabase link --project-ref <ref>
supabase db push
```

Enable `vector`, `pg_trgm`, `pgcrypto`. Create private storage buckets `whatsapp-media` and `private-crm`.

## 5. Code

```bash
# as root: the directory must exist and be owned before the clone
cd /srv/propai && sudo -u propai git clone <this repo> .
```

Do not clone as root into a directory the app user cannot write.

## 6. Secrets

```bash
# as root
install -m 640 -o root -g propai /dev/null /etc/propai/propai.env
```

Fill it from `.env.example`. Generate the internal tokens on the box:

```bash
openssl rand -hex 32
```

Rules that matter:

- The file is `640 root:propai`; only root and the app group can read it.
- `SUPABASE_SERVICE_KEY` never leaves the server. It must not appear in any `NEXT_PUBLIC_*` variable.
- `NEXT_PUBLIC_*` values are baked into the browser bundle at build time. Set them in the build environment, not at runtime, and never put a service key in one.

## 7. API under systemd

```bash
# as propai
cd /srv/propai
python3.12 -m venv .venv
.venv/bin/pip install -r requirements.txt
```

`/etc/systemd/system/propai-api.service`:

```ini
[Unit]
Description=PropAI API
After=network.target

[Service]
User=propai
Group=propai
WorkingDirectory=/srv/propai
EnvironmentFile=/etc/propai/propai.env
ExecStart=/srv/propai/.venv/bin/uvicorn app:app --host 127.0.0.1 --port 8000 --workers 2
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
```

Workers follow the same shape with `ExecStart=/srv/propai/.venv/bin/python extraction_worker.py --poll 5`, and one unit each for `worker.py`, `scheduler.py`, `matching/worker.py`, plus the optional `semantic_embedding_worker.py` and `building_enrichment_worker.py`.

```bash
systemctl daemon-reload
systemctl enable --now propai-api propai-extraction propai-worker propai-scheduler propai-matching
systemctl status propai-api --no-pager
curl -s localhost:8000/health
```

## 8. Broker app

```bash
# as propai
cd /srv/propai/frontend
npm ci
NEXT_PUBLIC_SUPABASE_URL=... NEXT_PUBLIC_SUPABASE_ANON_KEY=... LAB_API_BASE_URL=http://127.0.0.1:8000 npm run build
cp -r .next/static .next/standalone/.next/static
cp -r public .next/standalone/public
```

`/etc/systemd/system/propai-app.service`:

```ini
[Unit]
Description=PropAI broker app
After=network.target propai-api.service

[Service]
User=propai
Group=propai
WorkingDirectory=/srv/propai/frontend
EnvironmentFile=/etc/propai/propai.env
Environment=PORT=3000
Environment=HOSTNAME=127.0.0.1
ExecStart=/usr/bin/node .next/standalone/server.js
Restart=always

[Install]
WantedBy=multi-user.target
```

`next start` will not work here: the config sets `output: "standalone"`. Run the standalone server.

The public site (`apps/www`) is the same pattern on port 3001, built with `npm install` (no lockfile) and started with `npm start`.

## 9. HTTPS

`/etc/caddy/Caddyfile`:

```
app.example.com {
    reverse_proxy 127.0.0.1:3000
}

api.example.com {
    reverse_proxy 127.0.0.1:8000
}
```

Point both DNS records at the VM before starting Caddy; it provisions certificates on first request. `systemctl reload caddy` after edits.

If you serve the public site too, add its hostname on 3001.

## 10. Health checks from outside

```bash
curl -sS https://api.example.com/health
curl -sSI https://app.example.com | head -1
```

Watch the worker units for restart loops in the first hour: `journalctl -u propai-extraction -f`.

## 11. Ingest

Point your WhatsApp Cloud API webhook at `https://api.example.com/api/whatsapp/cloud/webhook` and set the verify token and `META_APP_SECRET` in the environment. If you use your own adapter, post the normalised message shape to `/webhook`.

## 12. Backups

Supabase's paid plans include backups; the free tier does not. At minimum, schedule a nightly `pg_dump` of the database to storage you control, and treat the storage buckets as data you would miss. A dump of the database without the buckets gives you messages with dead media links.

## 13. Updating

```bash
sudo -u propai git -C /srv/propai pull
sudo -u propai /srv/propai/.venv/bin/pip install -r /srv/propai/requirements.txt
supabase db push
systemctl restart propai-api propai-extraction propai-worker propai-scheduler propai-matching
cd /srv/propai/frontend && sudo -u propai npm ci && npm run build
systemctl restart propai-app
```

## 14. What is untested here

Every step. In particular: the systemd units, the Caddy config, the standalone asset copy, and the Supabase link/push on a fresh project. If something in this guide is wrong, the code is the source of truth — `Dockerfile.api` and `Dockerfile.worker` show the exact commands and paths the application expects.
