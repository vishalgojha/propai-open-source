import asyncio
import json
import sys
from pathlib import Path
from types import SimpleNamespace


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))


def test_current_listing_search_attaches_raw_whatsapp_poster(monkeypatch):
    import routers.ai_chat as ai_chat
    import agent_tools

    class FakeStorage:
        client = object()
        db = None

        @staticmethod
        def _attach_source_sender_identity(rows, *, tenant_id=None):
            assert tenant_id is None  # shared marketplace row source
            for row in rows:
                row["source_sender_name"] = "Source Poster"
                row["source_sender_phone"] = "919000000074"
            return rows

    monkeypatch.setattr(ai_chat, "storage", FakeStorage())
    async def inline_to_thread(func, /, *args, **kwargs):
        return func(*args, **kwargs)
    monkeypatch.setattr(ai_chat.asyncio, "to_thread", inline_to_thread)
    monkeypatch.setattr(
        agent_tools,
        "execute_tool",
        lambda *_args, **_kwargs: {
            "status": "ok",
            "results": [{
                "listing_id": "listing-1", "raw_message_id": 51,
                "building_name": "Example Tower", "micro_market": "Bandra West",
                "bhk": "3", "price": 400000, "broker_name": "Listing Broker",
                "broker_phone": "919000000031", "carpet_area_sqft": 1100,
                "listing_type": "rent",
            }],
        },
    )

    result = asyncio.run(ai_chat._current_listing_search(
        {"intent": "RENT", "bhk": "3", "micro_markets": ["Bandra West"]},
        "tenant-1", None,
    ))
    cards = next(block for block in result["blocks"] if block["type"] == "listing_cards")
    assert cards["items"][0]["source_sender_name"] == "Source Poster"


def test_conceptual_sale_rent_question_is_conversational():
    import routers.ai_chat as ai_chat

    assert ai_chat._is_conversational_explanation(
        "Do you know the difference between sale and rent?"
    ) is True
    assert ai_chat._is_conversational_explanation(
        "show me 3 bhk for rent in Bandra West"
    ) is False


def test_building_only_question_is_a_live_search():
    from ai_chat_engine import parse_market_search_request

    parsed = parse_market_search_request("where is Kalpatru Magnus?", allow_llm=False)

    assert parsed["building_name"] == "Kalpatru Magnus"
    assert "bhk" not in parsed
    assert "micro_markets" not in parsed


def test_looking_for_sale_property_searches_listings_not_requirements():
    from ai_chat_engine import parse_market_search_request

    parsed = parse_market_search_request(
        "looking for a 3 bhk for sale in Bandra West budget upto 5 cr",
        allow_llm=False,
    )

    assert parsed["intent"] == "SELL"
    assert parsed.get("search_scope") != "requirements"
    assert parsed["bhk"] == "3"
    assert parsed["micro_markets"] == ["Bandra West"]


def test_inventory_availability_is_search_followup():
    import routers.ai_chat as ai_chat

    assert ai_chat._is_search_followup("what inventory is available?") is True
    assert ai_chat._is_search_followup("more") is True
    assert ai_chat._is_search_followup("what is the difference between sale and rent?") is False


def test_listing_search_queries_each_requested_locality(monkeypatch):
    import routers.ai_chat as ai_chat
    import agent_tools

    calls = []
    monkeypatch.setattr(ai_chat, "storage", SimpleNamespace(client=object()))

    async def _to_thread(func, /, *args, **kwargs):
        return func(*args, **kwargs)

    monkeypatch.setattr(ai_chat.asyncio, "to_thread", _to_thread)

    def execute(tool_name, tool_args, client, tenant_id, **kwargs):
        calls.append(tool_args["locality"])
        return {
            "status": "ok",
            "results": [{
                "listing_id": 100 + len(calls),
                "building_name": f"Building {len(calls)}",
                "micro_market": tool_args["locality"],
                "bhk": "3",
                "price": 95000,
                "carpet_area_sqft": 1200,
                "broker_name": "Ravi",
            }],
        }

    monkeypatch.setattr(agent_tools, "execute_tool", execute)
    query = {"intent": "RENT", "bhk": "3", "micro_markets": ["Bandra East", "BKC"]}
    response = asyncio.run(ai_chat._current_listing_search(query, "org-1", "u1"))

    assert calls == ["Bandra East", "BKC"]
    assert response["trace"]["route"] == "deterministic_market_search"
    assert response["content"].startswith("Found 2 active matches")


def test_requirement_search_uses_tenant_scoped_demand_tool(monkeypatch):
    import routers.ai_chat as ai_chat
    import agent_tools

    calls = []
    monkeypatch.setattr(ai_chat, "storage", SimpleNamespace(client=object()))

    async def _to_thread(func, /, *args, **kwargs):
        return func(*args, **kwargs)

    monkeypatch.setattr(ai_chat.asyncio, "to_thread", _to_thread)

    def execute(tool_name, tool_args, client, tenant_id, **kwargs):
        calls.append((tool_name, tool_args, tenant_id))
        return {
            "status": "ok",
            "matched": 1,
            "has_more": False,
            "results": [{"requirement_id": 8, "broker_name": "A Broker", "micro_market": "Bandra East"}],
        }

    monkeypatch.setattr(agent_tools, "execute_tool", execute)
    response = asyncio.run(ai_chat._current_requirement_search(
        {"intent": "RENT", "bhk": 2, "micro_markets": ["Bandra East"]},
        "org-1",
        "u1",
    ))

    assert calls[0][0] == "search_requirements"
    assert calls[0][1]["listing_type"] == "rent"
    assert calls[0][1]["bhk"] == 2
    assert calls[0][1]["localities"] == ["Bandra East"]
    assert calls[0][2] == "org-1"
    assert response["trace"]["route"] == "deterministic_live_requirement_search"
    assert response["blocks"][0]["items"][0]["broker_name"] == "A Broker"
