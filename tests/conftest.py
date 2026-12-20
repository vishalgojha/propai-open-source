"""Collection rules for a release that ships without its private fixtures.

Some modules pin the production database: they read `*_realpg.py` fixtures that
apply the full migration set to a live Postgres and assert against it. That
database is not part of this release, and neither is the seeded dataset the
audit and audit-insight tests read. Those modules are skipped here with the
reason attached, so the count of skipped tests is a fact a reader can see
instead of a wall of red that says nothing about the code.

To run them, point the suite at a database you have migrated yourself:

    PROPAI_REALPG_URL=postgresql://user:pass@host:5432/db python3 -m pytest tests
"""
from __future__ import annotations

import os
from pathlib import Path

import pytest

REPO = Path(__file__).resolve().parents[1]

# Modules that need a live Postgres with the production migrations applied.
LIVE_DB_SUFFIX = "_realpg.py"
LIVE_DB_DIRS = (REPO / "tests" / "sql",)

# Modules that need the seeded production dataset rather than a live database.
NEEDS_SEEDED_DATA = {
    "test_audit_endpoints.py": (
        "needs the seeded production dataset the audit endpoints assert over "
        "(named buildings with known occurrence counts); this release ships no data"
    ),
}


def _opens_a_postgres_connection(path: Path) -> bool:
    """True when the module talks to a real Postgres server.

    Some modules do not carry the `_realpg` suffix but still open their own
    connection (they start a server, or connect to one they expect to be
    running). Reading the source is how they are found without renaming thirty
    files: a module that imports psycopg and calls connect() needs a server, and
    this release does not ship one.
    """
    try:
        source = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return False
    # Any module that imports a Postgres driver is a database test: they either
    # open a connection directly or go through a shared helper that does.
    return "import psycopg" in source or "from psycopg" in source


def _needs_live_db(path: Path) -> bool:
    if path.name.endswith(LIVE_DB_SUFFIX):
        return True
    if any(path.parent == directory for directory in LIVE_DB_DIRS):
        return True
    return _opens_a_postgres_connection(path)


def pytest_collection_modifyitems(config, items):
    if os.getenv("PROPAI_REALPG_URL"):
        return
    skip_live = pytest.mark.skip(
        reason="needs a live Postgres with the production migrations; "
               "set PROPAI_REALPG_URL to run it"
    )
    for item in items:
        path = Path(str(item.fspath))
        if _needs_live_db(path):
            item.add_marker(skip_live)
        elif path.name in NEEDS_SEEDED_DATA:
            item.add_marker(pytest.mark.skip(reason=NEEDS_SEEDED_DATA[path.name]))
