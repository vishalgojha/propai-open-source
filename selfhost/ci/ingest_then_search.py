"""Prove the self-host card path on the running compose stack.

One push, the whole path the README promises:

  1. the bundled ingestor's payload, posted to the self-host ingest route,
     becomes cards with no model key;
  2. the card search through the API returns those cards;
  3. a second workspace, with its own key, returns zero.

Run it against `docker compose up` from the repository root:

    python3 selfhost/ci/ingest_then_search.py

Exit status is 0 only when every assertion holds. It prints what it saw, so a
failure in CI says which step disagreed.
"""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request

API = os.environ.get("PROPAI_SELFHOST_API", "http://localhost:8000")
INTERNAL_TOKEN = os.environ.get("PROPAI_INTERNAL_TOKEN", "selfhost-internal-token")
WORKSPACE_ONE_KEY = os.environ.get(
    "PROPAI_SELFHOST_KEY", "ppai_selfhost_local_dev_token_change_me_000000"
)
WORKSPACE_TWO_KEY = "ppai_second_workspace_ci_token_0123456789abcdef"
WORKSPACE_TWO_ID = "55555555-5555-4555-8555-555555555555"
WORKSPACE_TWO_USER = "44444444-4444-4444-8444-444444444444"
WORKSPACE_TWO_KEY_ID = "66666666-6666-4666-8666-666666666666"
# The repo carries no messages, no phone numbers and no sample payloads, so CI
# builds its own here. Every name and number below is synthetic and exists only
# in this script.
SENDER_PHONE = "919000000001"
BROKER_ID = "propai-ci-broker"
BROADCAST_TEXT = (
    "*Sample Residency Alpha* - Test Nagar 3 BHK - 2880 sq ft - Fully Furnished - 40 Cr\n"
    "*Sample Residency Beta* - 4 BHK - 2600 sq ft - 24.50 Cr\n"
    "*Sample Residency Gamma* - Near Test Colony - 3000 sq ft - 31.50 Cr"
)
REQUIREMENT_TEXT = (
    "Requirement: 3 BHK for rent in Test Nagar, budget 1.5 lakh per month, "
    "immediate possession, client profile ready"
)
EXPECTED_CARDS = (
    ("Sample Residency Alpha", 400000000, 3),
    ("Sample Residency Beta", 245000000, 4),
    ("Sample Residency Gamma", 315000000, None),
)


def payload(text: str, conversation: str) -> bytes:
    """The shape the bundled client posts, with CI's own synthetic sender."""
    body = {
        "event": "messages.upsert",
        "instance": BROKER_ID,
        "data": {
            "broker_id": BROKER_ID,
            "key": {
                "remoteJid": "120363000000000001@g.us",
                "fromMe": False,
                "participant": f"{SENDER_PHONE}@s.whatsapp.net",
            },
            "pushName": "CI Broker",
            "sender": {"name": "CI Broker", "id": f"{SENDER_PHONE}@s.whatsapp.net", "phone": SENDER_PHONE},
            "conversationName": conversation,
            "message": {"conversation": text},
        },
    }
    return json.dumps(body).encode("utf-8")


def fail(message: str) -> None:
    print(f"::error::{message}", file=sys.stderr)
    sys.exit(1)


def request(method: str, path: str, *, token: str | None = None, body: bytes | None = None,
            internal: bool = False) -> dict:
    headers = {"Accept": "application/json"}
    if body is not None:
        headers["Content-Type"] = "application/json"
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if internal:
        headers["X-PropAI-Internal-Token"] = INTERNAL_TOKEN
    req = urllib.request.Request(f"{API}{path}", data=body, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=120) as response:
            return json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", "replace")
        fail(f"{method} {path} answered {exc.code}: {detail[:800]}")


def search(key: str, query: str = "") -> dict:
    suffix = f"?q={urllib.parse.quote(query)}" if query else ""
    return request("GET", f"/api/external/v1/listings/search{suffix}", token=key)


def create_connection_row() -> None:
    """The ingest route needs an active, running connection row and a market scope.

    The schema ships neither, because the phone number and the localities are
    the self-hoster's own. Without the market scope row the route answers
    `market_scope:market_scope_unconfigured` and stores no cards.
    """
    sql = f"""
insert into public.org_whatsapp_connections
  (organization_id, broker_id, phone_number, instance_name, is_active, self_chat_enabled, extraction_status)
values ('11111111-1111-4111-8111-111111111111', '{BROKER_ID}', '{SENDER_PHONE}',
        '{BROKER_ID}', true, false, 'running')
on conflict (broker_id) do nothing;
insert into public.workspace_market_preferences
  (tenant_id, primary_localities, nearby_localities)
values ('11111111-1111-4111-8111-111111111111',
        array['Test Nagar','Test Colony'], array['Test Extension'])
on conflict (tenant_id) do nothing;
"""
    run_psql(sql, "could not create the connection row")
    print("connection row and market scope created")


def run_psql(sql: str, failure: str) -> None:
    if shutil.which("docker"):
        command = ["docker", "compose", "exec", "-T", "db", "psql", "-U", "propai", "-d", "propai",
                   "-v", "ON_ERROR_STOP=1"]
    else:
        # Local rig without Docker: the same database, reached directly.
        command = ["psql", "-h", os.environ.get("PGHOST", "127.0.0.1"),
                   "-p", os.environ.get("PGPORT", "55432"), "-U", os.environ.get("PGUSER", "postgres"),
                   "-d", os.environ.get("PGDATABASE", "propai"), "-v", "ON_ERROR_STOP=1"]
    result = subprocess.run(command, input=sql, text=True, capture_output=True)
    if result.returncode != 0:
        fail(f"{failure}: {result.stderr.strip()[:800]}")


def create_second_workspace() -> None:
    """A second organization with its own key, so scoping is checked, not assumed."""
    key_hash = hashlib.sha256(WORKSPACE_TWO_KEY.encode("utf-8")).hexdigest()
    sql = f"""
insert into auth.users (id, email) values ('{WORKSPACE_TWO_USER}', 'second@example.invalid')
  on conflict (id) do nothing;
insert into public.organizations (id, name) values ('{WORKSPACE_TWO_ID}', 'Second workspace')
  on conflict (id) do nothing;
insert into public.organization_members (organization_id, user_id, role, is_active)
  values ('{WORKSPACE_TWO_ID}', '{WORKSPACE_TWO_USER}', 'owner', true) on conflict do nothing;
insert into public.external_agent_api_keys
  (id, tenant_id, created_by, label, key_prefix, key_hash, scopes)
  values ('{WORKSPACE_TWO_KEY_ID}', '{WORKSPACE_TWO_ID}', '{WORKSPACE_TWO_USER}', 'Second key',
          'ppai_', '{key_hash}',
          array['raw_messages:read','inventory:read','requirements:read','matches:read'])
  on conflict (id) do nothing;
"""
    run_psql(sql, "could not create the second workspace")
    print("second workspace created")


def main() -> None:
    create_connection_row()

    ingested = request("POST", "/api/selfhost/ingest",
                       body=payload(BROADCAST_TEXT, "CI Sample Broadcast"), internal=True)
    print(f"ingest: {json.dumps(ingested)}")
    if ingested.get("cards") != 3:
        fail(f"expected 3 cards from the sample broadcast, got {ingested.get('cards')!r} ({json.dumps(ingested)})")
    if ingested.get("storage_status") != "stored":
        fail(f"cards were not stored: {ingested.get('storage_status')!r}")
    source = str(ingested.get("extraction_source") or "")
    if not source.startswith("deterministic:"):
        fail(f"the sample broadcast should extract with no model key, got {source!r}")

    requirement = request("POST", "/api/selfhost/ingest",
                          body=payload(REQUIREMENT_TEXT, "CI Sample Requirements"), internal=True)
    print(f"requirement ingest: {json.dumps(requirement)}")
    if requirement.get("cards") != 1:
        fail(f"expected 1 requirement card, got {requirement.get('cards')!r} ({json.dumps(requirement)})")
    source = str(requirement.get("extraction_source") or "")
    if not source.startswith("deterministic_requirement:"):
        fail(f"the requirement broadcast should parse with no model key, got {source!r}")

    # The tuple, not a count of a mixture: each card must carry its own slice's
    # name, price and BHK, in the order the broadcast wrote them.
    for expected_building, expected_price, expected_bhk in EXPECTED_CARDS:
        query = expected_building.replace("Sample Residency ", "")
        page = search(WORKSPACE_ONE_KEY, query)
        results = page.get("results") or []
        match = next((card for card in results if card.get("building_name") == expected_building), None)
        if match is None:
            fail(f"search for {query!r} did not return {expected_building!r}: {json.dumps(page)[:800]}")
        if match.get("price") != expected_price:
            fail(f"{expected_building} came back at {match.get('price')!r}, expected {expected_price}")
        if expected_bhk is not None and match.get("bhk") != expected_bhk:
            fail(f"{expected_building} came back as {match.get('bhk')!r} BHK, expected {expected_bhk}")
        print(f"search {query!r}: {expected_building}, {expected_price}, {match.get('bhk')} BHK")

    everything = search(WORKSPACE_ONE_KEY)
    if everything.get("count") != 3:
        fail(f"the workspace should see all three listing cards, saw {everything.get('count')!r}")
    print("search with no term: 3 cards")

    # A demand post must not appear in the listing search.
    demand = search(WORKSPACE_ONE_KEY, "Requirement")
    if demand.get("count"):
        fail(f"a requirement post leaked into the listing search: {json.dumps(demand)[:500]}")
    print("listing search for the requirement text: 0 cards")

    create_second_workspace()
    for query in ("Alpha", ""):
        page = search(WORKSPACE_TWO_KEY, query)
        if page.get("count") != 0:
            fail(f"a second workspace must see zero cards for query {query!r}, saw {page.get('count')!r}")
        print(f"second workspace, query {query!r}: 0 cards")

    print("self-host card path: ingest -> cards -> search -> scoped to one workspace")


if __name__ == "__main__":
    main()
