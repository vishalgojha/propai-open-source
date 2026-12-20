"""A route function called directly must see the same values it sees over HTTP.

FastAPI resolves `Query(default=25)` to `25` before the function runs. Called
directly — by a test, or by another route — the function receives the Query
object, and the first comparison or slice against it raises TypeError. That
happened in `external_raw_message_search`, where a direct caller got a TypeError
from a window check, and it is the same defect in every endpoint with a Query or
Header default. `@resolve_param_defaults` unwraps them for both paths.
"""
from __future__ import annotations

import inspect

import pytest
from fastapi import Query

from routers import external_agent, param_defaults
from routers.brokers import list_brokers
from routers.listings import get_parsed


def test_query_defaults_are_unwrapped():
    async def handler(limit: int = Query(25, ge=1, le=100)):
        return limit

    wrapped = param_defaults.resolve_param_defaults(handler)
    assert inspect.iscoroutinefunction(wrapped)
    import asyncio
    assert asyncio.run(wrapped()) == 25


def test_a_value_the_caller_passed_is_left_alone():
    async def handler(limit: int = Query(25)):
        return limit

    wrapped = param_defaults.resolve_param_defaults(handler)
    import asyncio
    assert asyncio.run(wrapped(limit=7)) == 7


def test_header_defaults_are_unwrapped_too():
    from fastapi import Header

    async def handler(initiator: str | None = Header(default=None)):
        return initiator

    wrapped = param_defaults.resolve_param_defaults(handler)
    import asyncio
    assert asyncio.run(wrapped()) is None


@pytest.mark.parametrize(
    "func",
    [
        external_agent.external_raw_message_search,
        external_agent.external_list_submitted_posts,
        external_agent.external_raw_message_conversation,
        external_agent.external_listing_search,
        external_agent.external_requirements,
        external_agent.external_saved_requirements,
        external_agent.external_inventory_search,
        external_agent.external_run_standing_search,
        list_brokers,
        get_parsed,
    ],
)
def test_each_directly_called_endpoint_is_wrapped(func):
    """Every endpoint with a FastAPI default that is called directly is wrapped."""
    assert getattr(func, "__resolves_param_defaults__", False), f"{func.__name__} is not wrapped"
