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
EXAMPLES = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "examples")
PAYLOAD = os.path.join(EXAMPLES, "broadcast.json")
REQUIREMENT_PAYLOAD = os.path.join(EXAMPLES, "requirement.json")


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
        fail(f"could not create the second workspace: {result.stderr.strip()[:800]}")
    print("second workspace created")


def main() -> None:
    with open(PAYLOAD, "rb") as handle:
        payload = handle.read()

    ingested = request("POST", "/api/selfhost/ingest", body=payload, internal=True)
    print(f"ingest: {json.dumps(ingested)}")
    if ingested.get("cards") != 3:
        fail(f"expected 3 cards from the sample broadcast, got {ingested.get('cards')!r} ({json.dumps(ingested)})")
    if ingested.get("storage_status") != "stored":
        fail(f"cards were not stored: {ingested.get('storage_status')!r}")
    source = str(ingested.get("extraction_source") or "")
    if not source.startswith("deterministic:"):
        fail(f"the sample broadcast should extract with no model key, got {source!r}")

    with open(REQUIREMENT_PAYLOAD, "rb") as handle:
        requirement_payload = handle.read()
    requirement = request("POST", "/api/selfhost/ingest", body=requirement_payload, internal=True)
    print(f"requirement ingest: {json.dumps(requirement)}")
    if requirement.get("cards") != 1:
        fail(f"expected 1 requirement card, got {requirement.get('cards')!r} ({json.dumps(requirement)})")
    source = str(requirement.get("extraction_source") or "")
    if not source.startswith("deterministic_requirement:"):
        fail(f"the requirement broadcast should parse with no model key, got {source!r}")

    for query, expected_building, expected_price in (
        ("NCPA", "NCPA", 400000000),
        ("Waterfront", "Waterfront towers", 315000000),
    ):
        page = search(WORKSPACE_ONE_KEY, query)
        results = page.get("results") or []
        if page.get("count") != 1 or len(results) != 1:
            fail(f"search for {query!r} should return exactly one card, got {json.dumps(page)[:800]}")
        card = results[0]
        if card.get("building_name") != expected_building:
            fail(f"search for {query!r} returned {card.get('building_name')!r}, expected {expected_building!r}")
        if card.get("price") != expected_price:
            fail(f"search for {query!r} returned price {card.get('price')!r}, expected {expected_price}")
        print(f"search {query!r}: 1 card, {expected_building}, {expected_price}")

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
    for query in ("NCPA", ""):
        page = search(WORKSPACE_TWO_KEY, query)
        if page.get("count") != 0:
            fail(f"a second workspace must see zero cards for query {query!r}, saw {page.get('count')!r}")
        print(f"second workspace, query {query!r}: 0 cards")

    print("self-host card path: ingest -> cards -> search -> scoped to one workspace")


if __name__ == "__main__":
    main()
