"""Fail-closed extraction-control checks at real pipeline boundaries."""

import pytest

import extraction
import extraction_worker
from storage.supabase import SupabaseStorage


class _ControlStorage:
    tenant_id = None

    def __init__(self, allowed):
        self.allowed = allowed

    def is_extraction_allowed_for_source(self, _tenant_id, **_source):
        return self.allowed


def _ctx():
    return {"tenant_id": "tenant-a", "msg_text": "2 BHK for rent in Bandra"}


def test_process_boundary_does_not_enter_pipeline_when_paused(monkeypatch):
    provider_calls = []
    monkeypatch.setattr(
        extraction,
        "market_scope_skip_reason",
        lambda *_args, **_kwargs: provider_calls.append("pipeline") or None,
    )

    result = extraction.process_raw_message(41, _ctx(), storage=_ControlStorage(False))

    assert result["extraction_source"] == "extraction_control:not_running"
    assert provider_calls == []


def test_worker_control_lookup_failure_does_not_process_rows(monkeypatch):
    class UnavailableStorage:
        def get_running_extraction_tenant_ids(self):
            raise RuntimeError("control plane unavailable")

    monkeypatch.setattr(
        extraction_worker,
        "process_raw_message",
        lambda *_args, **_kwargs: pytest.fail("provider pipeline must not start"),
    )
    monkeypatch.setattr(extraction_worker, "FAST_LANE_SLOTS", 1)
    monkeypatch.setattr(extraction_worker, "BACKLOG_LANE_SLOTS", 0)

    assert extraction_worker.run_cycle(UnavailableStorage(), {}) == (0, 0, 0, 0, 0)


def test_storage_control_lookup_failure_is_closed_and_tenant_scoped():
    class Query:
        def select(self, *_args): return self
        def eq(self, *_args): return self
        def execute(self): raise RuntimeError("lookup unavailable")

    class Client:
        def table(self, _name): return Query()

    storage = type("Storage", (), {"client": Client()})()
    assert SupabaseStorage.is_extraction_allowed_for_tenant(storage, "tenant-a") is False


def test_storage_control_requires_a_running_active_connection():
    class Query:
        def select(self, *_args): return self
        def eq(self, *_args): return self
        def execute(self):
            return type("Result", (), {"data": [
                {"is_active": True, "extraction_status": "paused"},
                {"is_active": False, "extraction_status": "running"},
            ]})()

    class Client:
        def table(self, _name): return Query()

    storage = type("Storage", (), {"client": Client()})()
    assert SupabaseStorage.is_extraction_allowed_for_tenant(storage, "tenant-a") is False


# ── The source gate itself ────────────────────────────────────────────────
# The gate is the thing that decides whether a raw message may be extracted.
# It allows a tenant whose one matching connection is active and running, and
# refuses everything else. These cases pin the gate, not its caller: the
# self-host ingest bug was a caller passing the wrong instance, and the gate
# was right to refuse.

class _FakeQuery:
    def __init__(self, rows):
        self._rows = rows

    def select(self, *_args, **_kwargs):
        return self

    def eq(self, *_args, **_kwargs):
        return self

    def execute(self):
        from types import SimpleNamespace

        return SimpleNamespace(data=list(self._rows))


class _FakeClient:
    def __init__(self, rows):
        self._rows = rows

    def table(self, name):
        assert name == "org_whatsapp_connections"
        return _FakeQuery(self._rows)


def _gate(rows):
    from types import SimpleNamespace

    return SimpleNamespace(client=_FakeClient(rows))


def _connection(**overrides):
    row = {
        "id": 1,
        "broker_id": "propai-whatsmeow",
        "instance_name": "propai-whatsmeow",
        "is_active": True,
        "extraction_status": "running",
    }
    row.update(overrides)
    return row


def test_gate_allows_a_tenant_with_one_active_running_connection():
    storage = _gate([_connection()])

    assert SupabaseStorage.is_extraction_allowed_for_source(
        storage, "tenant-a", broker_id="propai-whatsmeow", instance="propai-whatsmeow"
    ) is True


def test_gate_refuses_a_connection_that_is_not_running():
    storage = _gate([_connection(extraction_status="paused")])

    assert SupabaseStorage.is_extraction_allowed_for_source(
        storage, "tenant-a", broker_id="propai-whatsmeow", instance="propai-whatsmeow"
    ) is False


def test_gate_refuses_an_inactive_connection():
    storage = _gate([_connection(is_active=False)])

    assert SupabaseStorage.is_extraction_allowed_for_source(
        storage, "tenant-a", broker_id="propai-whatsmeow", instance="propai-whatsmeow"
    ) is False


def test_gate_refuses_a_tenant_with_no_connection():
    storage = _gate([])

    assert SupabaseStorage.is_extraction_allowed_for_source(
        storage, "tenant-a", broker_id="propai-whatsmeow", instance="propai-whatsmeow"
    ) is False


def test_gate_refuses_a_row_that_names_a_different_phone():
    """A row naming another instance is a conflict, not a match."""
    storage = _gate([_connection()])

    assert SupabaseStorage.is_extraction_allowed_for_source(
        storage, "tenant-a", broker_id="propai-whatsmeow", instance="919000000202"
    ) is False


def test_gate_refuses_two_connections_for_one_broker():
    storage = _gate([_connection(), _connection(id=2, instance_name="second-instance")])

    assert SupabaseStorage.is_extraction_allowed_for_source(
        storage, "tenant-a", broker_id="propai-whatsmeow", instance="propai-whatsmeow"
    ) is False


def test_gate_refuses_without_a_tenant_or_a_source():
    storage = _gate([_connection()])

    assert SupabaseStorage.is_extraction_allowed_for_source(storage, "", broker_id="propai-whatsmeow") is False
    assert SupabaseStorage.is_extraction_allowed_for_source(storage, "tenant-a") is False


def test_gate_refuses_when_the_connection_lookup_fails():
    class _BrokenClient:
        def table(self, _name):
            raise RuntimeError("control plane unavailable")

    from types import SimpleNamespace

    assert SupabaseStorage.is_extraction_allowed_for_source(
        SimpleNamespace(client=_BrokenClient()), "tenant-a", broker_id="propai-whatsmeow"
    ) is False
