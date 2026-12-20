"""OpenClaw agent surfaces.

This pins routers.social_flow._openclaw_agent_config, which is not in this
release: the agent surfaces were retired with the product. The test is kept so
the private tree can still run it, and skipped here with that reason.
"""
import pytest

pytest.importorskip("routers.social_flow")

try:
    from routers.social_flow import _openclaw_agent_config  # noqa: F401
except ImportError:
    pytest.skip(
        "routers.social_flow._openclaw_agent_config is not part of this release",
        allow_module_level=True,
    )



def test_agent_surfaces_use_openclaw_configuration(monkeypatch):
    monkeypatch.setenv("RETIRED_AGENT_API_URL", "http://legacy-agent")
    monkeypatch.setenv("RETIRED_AGENT_API_KEY", "legacy")
    monkeypatch.setenv("OPENCLAW_API_URL", "http://openclaw/")
    monkeypatch.setenv("OPENCLAW_API_KEY", "new")
    monkeypatch.setenv("OPENCLAW_AGENT_MODEL", "openclaw/default")

    expected = ("http://openclaw", "new", "openclaw/default")
    assert _openclaw_agent_config() == expected
    assert _openclaw_config() == expected


def test_agent_surfaces_do_not_fallback_to_retired_gateway(monkeypatch):
    monkeypatch.delenv("OPENCLAW_API_URL", raising=False)
    monkeypatch.delenv("OPENCLAW_API_KEY", raising=False)
    monkeypatch.delenv("OPENCLAW_AGENT_MODEL", raising=False)
    monkeypatch.setenv("RETIRED_AGENT_API_URL", "http://legacy-agent")
    monkeypatch.setenv("RETIRED_AGENT_API_KEY", "legacy")
    monkeypatch.setenv("RETIRED_AGENT_MODEL", "legacy-model")

    expected = ("", "", "openclaw/default")
    assert _openclaw_agent_config() == expected
    assert _openclaw_config() == expected
