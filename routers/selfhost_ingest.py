"""Ingest for the self-hosting profile.

The self-host stack has no conversation-state model: no pairing flow, no
whatsapp_conversations, no sync_jobs. The bundled whatsmeow ingestor posts the
same payload it always posts, to this route instead of /webhook, and the route
normalises it here and hands the message straight to extraction.

Nothing else in the product is bypassed: the message lands in raw_messages, and
the deterministic extractor stores cards for it.
"""
from __future__ import annotations

import hashlib
import hmac
import os
from datetime import datetime, timezone

from fastapi import APIRouter, HTTPException, Request

from routers.common import storage
from storage.base import RawMessage

router = APIRouter()


def _message_text(message: dict) -> str:
    if not isinstance(message, dict):
        return ""
    conversation = message.get("conversation")
    if isinstance(conversation, str) and conversation.strip():
        return conversation
    extended = message.get("extendedTextMessage")
    if isinstance(extended, dict):
        text = extended.get("text")
        if isinstance(text, str) and text.strip():
            return text
    image = message.get("imageMessage")
    if isinstance(image, dict):
        caption = image.get("caption")
        if isinstance(caption, str) and caption.strip():
            return caption
    return ""


def _digits(value: str) -> str:
    return "".join(ch for ch in str(value or "") if ch.isdigit())


def _payload_timestamp(data: dict, body: dict) -> str:
    """Read the message's own time from the payload, or return "".

    The live client posts `messageTimestamp` in seconds. An import of a chat
    export has no such field but does have the real time of every message, and a
    card that cannot say when it was posted is the kind of card that gets quoted
    as current when it is stale. Seconds, milliseconds and ISO strings are all
    accepted; anything unreadable returns "" and the caller falls back to now.
    """
    candidate = (
        data.get("messageTimestamp")
        or data.get("message_timestamp")
        or body.get("timestamp")
        or data.get("timestamp")
    )
    if candidate is None or isinstance(candidate, bool):
        return ""
    if isinstance(candidate, (int, float)) or (
        isinstance(candidate, str) and candidate.strip().replace(".", "", 1).isdigit()
    ):
        try:
            seconds = float(candidate)
        except (TypeError, ValueError):
            return ""
        if seconds > 1e12:
            seconds /= 1000.0
        try:
            return datetime.fromtimestamp(seconds, tz=timezone.utc).isoformat()
        except (ValueError, OSError, OverflowError):
            return ""
    if isinstance(candidate, str) and candidate.strip():
        try:
            parsed = datetime.fromisoformat(candidate.strip().replace("Z", "+00:00"))
        except ValueError:
            return ""
        if parsed.tzinfo is None:
            parsed = parsed.replace(tzinfo=timezone.utc)
        return parsed.isoformat()
    return ""


def _phone_from_jid(jid: str) -> str:
    handle = str(jid or "").split("@", 1)[0].split(":", 1)[0]
    digits = _digits(handle)
    if digits.startswith("91") and len(digits) >= 12:
        digits = digits[-10:]
    return digits if len(digits) == 10 else ""


@router.post("/api/selfhost/ingest")
async def selfhost_ingest(request: Request):
    """Accept the payload the bundled ingestor posts and store one message."""
    expected = (
        os.getenv("PROPAI_INTERNAL_TOKEN", "").strip()
        or os.getenv("SUPABASE_SERVICE_KEY", "").strip()
    )
    supplied = request.headers.get("X-PropAI-Internal-Token", "").strip()
    if not expected:
        raise HTTPException(503, "Ingest token is not configured")
    if not supplied or not hmac.compare_digest(supplied, expected):
        raise HTTPException(401, "Invalid ingest token")

    try:
        body = await request.json()
    except Exception:
        raise HTTPException(400, "Invalid JSON")
    data = body.get("data", body) if isinstance(body, dict) else {}
    if not isinstance(data, dict):
        raise HTTPException(400, "Invalid payload")

    key = data.get("key", {}) if isinstance(data.get("key"), dict) else {}
    if bool(key.get("fromMe") or key.get("from_me")):
        return {"status": "ignored", "reason": "own_message"}

    text = _message_text(data.get("message", {}))
    if not text.strip():
        return {"status": "ignored", "reason": "empty_message"}

    group_jid = str(key.get("remoteJid") or data.get("from") or "")
    if not group_jid.endswith("@g.us"):
        raise HTTPException(422, "Only group messages are ingested")

    # The ingestor puts `instance` at the top level of the payload, next to
    # `event` and `data`; the webhook reads it from there too. Reading it only
    # from `data` left the extraction consent gate with the wrong instance and
    # the row was refused as an unknown source.
    instance_name = str(body.get("instance") or data.get("instance") or "selfhost")

    broker_id = str(data.get("broker_id") or "")
    if not broker_id:
        raise HTTPException(422, "broker_id is required")
    connection = storage.get_org_whatsapp_connection_by_broker_id(broker_id)
    if not connection or not connection.get("organization_id"):
        raise HTTPException(422, "No workspace is registered for this broker_id")
    tenant_id = str(connection["organization_id"])

    participant = str(key.get("participant") or "")
    sender_data = data.get("sender", {}) if isinstance(data.get("sender"), dict) else {}
    push_name = str(data.get("pushName") or sender_data.get("pushName") or "")
    sender_name = str(sender_data.get("name") or push_name or "unknown")
    sender_phone = _phone_from_jid(participant or str(sender_data.get("id") or ""))
    group_name = str(
        data.get("conversationName") or data.get("chatName") or data.get("conversation_name") or ""
    ).strip() or group_jid.split("@", 1)[0]

    message_uid = str(key.get("id") or f"{group_jid}:{hashlib.sha256(text.encode()).hexdigest()[:16]}")
    raw = RawMessage(
        group_name=group_name,
        sender=sender_name,
        sender_jid=participant or None,
        sender_phone=sender_phone or None,
        message=text,
        message_hash=hashlib.sha256(text.encode()).hexdigest(),
        timestamp=_payload_timestamp(data, body) or datetime.now(timezone.utc).isoformat(),
        source="WHATSAPP",
        is_group=True,
        raw_payload=body,
        message_uid=message_uid,
        tenant_id=tenant_id,
    )
    try:
        raw_id = storage.save_raw_message(raw)
    except Exception as exc:
        raise HTTPException(503, f"Message could not be stored: {exc}")

    cards = 0
    try:
        from extraction import process_raw_message

        result = process_raw_message(raw_id, {
            "sender_name": sender_name,
            "push_name": push_name,
            "sender_jid": participant,
            "sender_phone": sender_phone,
            "group": group_jid,
            "group_name": group_name,
            "msg_text": text,
            "instance": instance_name,
            "is_dm": False,
            "message_uid": message_uid,
            "message_id": message_uid,
            "tenant_id": tenant_id,
            # The extraction consent gate reads the source identity from the
            # context and refuses a row it cannot attribute. The webhook path
            # carries broker_id the same way; a self-host row that omitted it
            # was denied as "no source", not because consent was missing.
            "broker_id": broker_id,
            "raw_payload": body,
            "msg": data.get("message", {}),
        }, storage=storage)
        cards = len(result.get("parsed_ids") or [])
    except Exception as exc:
        return {"status": "stored", "raw_id": raw_id, "cards": 0, "extraction_error": str(exc)}

    # The extraction verdict belongs in the response: on a profile with no
    # model and no workers, "stored but nothing extracted" has to be visible
    # to whoever posted the message, not buried in a log.
    return {
        "status": "stored",
        "raw_id": raw_id,
        "cards": cards,
        "extraction_source": result.get("extraction_source"),
        "storage_status": result.get("storage_status"),
        "parsed_ids": result.get("parsed_ids") or [],
    }
