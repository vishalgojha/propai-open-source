import asyncio

import pytest
from fastapi import HTTPException

import routers.common as _common
from routers import workspace as workspace_mod


def test_workspace_members_filters_by_tenant(monkeypatch):
    seen_org = []

    class FakeStorage:
        def list_team_members(self, org_id=None):
            seen_org.append(org_id)
            return [
                {
                    "id": 1,
                    "name": "vishal",
                    "email": "admin@example.com",
                    "role": "owner",
                    "permissions": 1023,
                    "is_active": True,
                    "organization_id": org_id,
                }
            ]

        def _perm_keys(self, _bitfield):
            return []

    monkeypatch.setattr(workspace_mod, "storage", FakeStorage())

    result = asyncio.run(
        workspace_mod.list_team_members(
            member={"id": 1, "role": "owner", "organization_id": "workspace-real"},
            tenant_id="workspace-real",
        )
    )

    assert seen_org == ["workspace-real"]
    assert result["members"][0]["organization_id"] == "workspace-real"
    assert result["members"][0]["email"] == "admin@example.com"


def test_workspace_members_falls_back_to_request_tenant(monkeypatch):
    seen_org = []

    class FakeStorage:
        def list_team_members(self, org_id=None):
            seen_org.append(org_id)
            return []

        def _perm_keys(self, _bitfield):
            return []

    monkeypatch.setattr(workspace_mod, "storage", FakeStorage())

    asyncio.run(
        workspace_mod.list_team_members(
            member={"id": 0, "permissions": 1023, "name": "System"},
            tenant_id="workspace-real",
        )
    )

    assert seen_org == ["workspace-real"]


def test_workspace_members_member_org_takes_precedence(monkeypatch):
    seen_org = []

    class FakeStorage:
        def list_team_members(self, org_id=None):
            seen_org.append(org_id)
            return []

        def _perm_keys(self, _bitfield):
            return []

    monkeypatch.setattr(workspace_mod, "storage", FakeStorage())

    asyncio.run(
        workspace_mod.list_team_members(
            member={"id": 7, "organization_id": "member-org", "role": "admin", "permissions": 3},
            tenant_id="request-org-different",
        )
    )

    assert seen_org == ["member-org"]


def test_get_current_member_owner_fallback_scoped_to_tenant(monkeypatch):
    seen_org = []

    owner_row = {
        "id": 1,
        "name": "vishal",
        "role": "owner",
        "permissions": 1023,
        "is_active": True,
        "organization_id": "workspace-real",
    }
    other_owner = {
        "id": 2,
        "name": "kapil",
        "role": "owner",
        "permissions": 1023,
        "is_active": True,
        "organization_id": "workspace-other",
    }

    class FakeStorage:
        def list_team_members(self, org_id=None):
            seen_org.append(org_id)
            if org_id == "workspace-real":
                return [owner_row]
            if org_id == "workspace-other":
                return [other_owner]
            return [owner_row, other_owner]

        def _perm_keys(self, _bitfield):
            return []

    monkeypatch.setattr(_common, "storage", FakeStorage())

    member = asyncio.run(
        _common.get_current_member(
            x_team_member_id=None,
            tenant_id="workspace-real",
        )
    )

    assert seen_org == ["workspace-real"]
    assert member["organization_id"] == "workspace-real"
    assert member["name"] == "vishal"


def test_get_current_member_requires_a_tenant(monkeypatch):
    # No tenant context is refused outright: returning the System member with
    # full permissions for a request that named no workspace was a privilege
    # gap, and every caller resolves a tenant before this point.
    class FakeStorage:
        def list_team_members(self, org_id=None):
            raise AssertionError("must not read members without a tenant")

        def _perm_keys(self, _bitfield):
            return []

    monkeypatch.setattr(_common, "storage", FakeStorage())

    with pytest.raises(HTTPException) as error:
        asyncio.run(_common.get_current_member(x_team_member_id=None, tenant_id=None))

    assert error.value.status_code == 403


def test_get_current_member_empty_tenant_falls_back_to_system_object(monkeypatch):
    seen_org = []

    class FakeStorage:
        def list_team_members(self, org_id=None):
            seen_org.append(org_id)
            return []

        def _perm_keys(self, _bitfield):
            return []

    monkeypatch.setattr(_common, "storage", FakeStorage())

    member = asyncio.run(
        _common.get_current_member(x_team_member_id=None, tenant_id="org-1")
    )

    assert seen_org == ["org-1"]
    assert member == {"id": 0, "permissions": 1023, "name": "System", "organization_id": "org-1"}
