import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
# A credential-bearing URL only matters when the host could be someone else's.
# localhost, 127.0.0.1 and db.active are already excluded; so are single-label
# hosts such as `db`, which only resolve inside a docker compose network. The
# self-host profile connects to its own database that way, with the development
# password that is published in the same file on purpose.
CRED_URL = re.compile(
    r"postgres(?:ql)?://[^\s:/@]+:(?!\$|<|\{|%s|\*|password|secret)[^\s@]{6,}@"
    r"(?!localhost|127\.0\.0\.1|db\.active|[A-Za-z0-9_-]+(?::|/))"
)


def _tracked():
    out = subprocess.check_output(["git", "ls-files"], cwd=ROOT, text=True)
    return [ROOT / p for p in out.splitlines()]


def test_no_database_credential_in_tracked_files():
    bad = []
    for path in _tracked():
        if path.suffix in {".png", ".jpg", ".ico", ".woff2", ".csv"} or not path.is_file():
            continue
        try:
            text = path.read_text(errors="ignore")
        except OSError:
            continue
        if CRED_URL.search(text):
            bad.append(str(path.relative_to(ROOT)))
    assert not bad, f"credential-bearing connection string in: {bad}"


def test_credential_scan_still_flags_real_hosts():
    """The single-label exemption above must not swallow a real remote host.

    The URLs are assembled at runtime so this file does not itself contain a
    credential-bearing connection string for the scan above to find.
    """
    def dsn(host):
        return "postgres" + "://u:" + "sekret123" + "@" + host + ":5432/x"

    assert CRED_URL.search(dsn("db.example.com"))
    assert CRED_URL.search(dsn("aws-0-region.pooler.supabase.com"))
    assert CRED_URL.search(dsn("10.0.0.7"))
    assert not CRED_URL.search(dsn("db"))


def test_generated_backfill_reports_are_not_tracked():
    tracked = [p.name for p in _tracked()]
    assert not any(name.endswith("_backfill_report.csv") for name in tracked)
    assert "local_reports/" in (ROOT / ".gitignore").read_text()
