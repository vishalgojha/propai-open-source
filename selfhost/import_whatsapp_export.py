#!/usr/bin/env python3
"""Import a WhatsApp chat export into PropAI without pairing a number.

Most people who want to try this have a `.txt` export of a group, not a phone
free to pair. This reads that export, splits it on the date/sender line, and
posts each message to the running stack's `/api/selfhost/ingest` route, which is
the same route the bundled client uses. Every message keeps the time it was
posted.

    python3 selfhost/import_whatsapp_export.py "WhatsApp Chat with Bandra Brokers.txt"

Then search what it produced, as the guide shows. Standard library only, so it
runs with the same Python the API runs on.

The four export shapes it reads, all of which are what WhatsApp itself writes:

    Android, 12-hour         12/05/24, 9:41 PM - Ravi: 3 BHK Bandra West 4.5 Cr
    Android, 24-hour         12/05/2024, 21:41 - Ravi: 3 BHK Bandra West 4.5 Cr
    iOS, bracketed           [12/05/24, 9:41:23 PM] Ravi: 3 BHK Bandra West 4.5 Cr
    iOS, bracketed 24-hour   [12/05/2024, 21:41:23] Ravi: 3 BHK Bandra West 4.5 Cr

Any of them may begin with a left-to-right mark or a zero-width no-break space,
which WhatsApp writes on some systems and which would otherwise hide the date
line. Those are stripped before parsing.

What is skipped, and counted in the summary: system lines ("Messages and calls
are end-to-end encrypted", "Ravi added Priya", "changed the group icon"), media
placeholders ("<Media omitted>", "image omitted", "video omitted", "audio
omitted", "sticker omitted", "GIF omitted", "document omitted", "Contact card
omitted"), deleted messages, missed calls, and anything left with no text. A
multi-line message keeps its continuation lines.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

try:
    from zoneinfo import ZoneInfo
except ImportError:  # pragma: no cover - Python < 3.9
    ZoneInfo = None  # type: ignore

INVISIBLES = "\ufeff\u200e\u200f\u202a\u202b\u202c\u202d\u202e\u2066\u2067\u2068\u2069"

# [12/05/24, 9:41:23 PM] Ravi: text
IOS_LINE = re.compile(r"^\[(?P<stamp>[^\]]{6,40})\]\s*(?P<sender>[^:\n]{1,80}):\s?(?P<text>.*)$")
# 12/05/24, 9:41 PM - Ravi: text
ANDROID_LINE = re.compile(
    r"^(?P<stamp>\d{1,4}[/.\-]\d{1,2}[/.\-]\d{1,4},?\s+\d{1,2}:\d{2}(?::\d{2})?"
    r"(?:\s*[AaPp]\.?[Mm]\.?)?)\s+[-–—]\s+(?P<sender>[^:\n]{1,80}):\s?(?P<text>.*)$"
)

STAMP_FORMATS = (
    "%d/%m/%y, %I:%M:%S %p",
    "%d/%m/%y, %I:%M %p",
    "%d/%m/%Y, %I:%M:%S %p",
    "%d/%m/%Y, %I:%M %p",
    "%d/%m/%y, %H:%M:%S",
    "%d/%m/%y, %H:%M",
    "%d/%m/%Y, %H:%M:%S",
    "%d/%m/%Y, %H:%M",
    "%d.%m.%y, %H:%M:%S",
    "%d.%m.%y, %H:%M",
    "%d.%m.%Y, %H:%M:%S",
    "%d.%m.%Y, %H:%M",
    "%d-%m-%y, %H:%M",
    "%d-%m-%Y, %H:%M",
)

MEDIA_PLACEHOLDERS = (
    "<media omitted>",
    "media omitted",
    "image omitted",
    "video omitted",
    "audio omitted",
    "sticker omitted",
    "gif omitted",
    "document omitted",
    "contact card omitted",
    "photo omitted",
)

SYSTEM_MARKERS = (
    "messages and calls are end-to-end encrypted",
    "messages to this group are now secured",
    "changed the subject",
    "changed this group's icon",
    "changed the group icon",
    "you created group",
    "created group",
    "added you",
    "you added",
    "joined using this group's invite link",
    "left",
    "changed their phone number",
    "this message was deleted",
    "you deleted this message",
    "missed voice call",
    "missed video call",
)


def clean_line(line: str) -> str:
    return line.lstrip(INVISIBLES).strip("\ufeff")


def parse_stamp(stamp: str, dayfirst: bool, tz: "ZoneInfo | None") -> datetime | None:
    text = stamp.replace("\u202f", " ").strip()
    for fmt in STAMP_FORMATS:
        try:
            parsed = datetime.strptime(text, fmt)
        except ValueError:
            continue
        if dayfirst is False:
            # The formats above are day-first; swap the two fields for a
            # month-first export and try again.
            try:
                swapped = datetime.strptime(text, fmt.replace("%d/%m", "%m/%d"))
            except ValueError:
                pass
            else:
                parsed = swapped
        if tz is not None:
            return parsed.replace(tzinfo=tz)
        return parsed.replace(tzinfo=timezone.utc)
    return None


def looks_month_first(stamps: list[str]) -> bool:
    """Decide the date order from the export itself.

    A stamp whose first field is above 12 can only be a day, and one whose
    second field is above 12 can only be a month. With neither, day-first is
    right for the exports this ships for, and the flag overrides it.
    """
    for stamp in stamps:
        match = re.match(r"^\[?(\d{1,2})[/.\-](\d{1,2})[/.\-]", stamp)
        if not match:
            continue
        first, second = int(match.group(1)), int(match.group(2))
        if first > 12 and second <= 12:
            return False
        if second > 12 and first <= 12:
            return True
    return False


def parse_export(text: str, dayfirst: bool, tz: "ZoneInfo | None") -> tuple[list[dict], dict]:
    lines = text.splitlines()
    raw_messages: list[dict] = []
    current: dict | None = None
    skipped = 0
    for raw_line in lines:
        line = clean_line(raw_line)
        if not line:
            continue
        match = IOS_LINE.match(line) or ANDROID_LINE.match(line)
        if not match:
            lowered = line.casefold()
            if current is not None:
                # A continuation of the message above, not a new message.
                current["text"] += "\n" + line
                continue
            skipped += 1
            continue
        sender = match.group("sender").strip()
        body = match.group("text").strip()
        if not sender or any(marker in sender.casefold() for marker in SYSTEM_MARKERS):
            skipped += 1
            current = None
            continue
        current = {"stamp": match.group("stamp"), "sender": sender, "text": body}
        raw_messages.append(current)

    messages: list[dict] = []
    media = 0
    system = 0
    empty = 0
    for item in raw_messages:
        body = item["text"].strip()
        lowered = body.casefold()
        if not body:
            empty += 1
            continue
        if any(marker in lowered for marker in MEDIA_PLACEHOLDERS) and len(lowered) <= 80:
            media += 1
            continue
        if any(marker in lowered for marker in SYSTEM_MARKERS) and len(lowered) <= 160:
            system += 1
            continue
        parsed_at = parse_stamp(item["stamp"], dayfirst, tz)
        if parsed_at is None:
            skipped += 1
            continue
        messages.append({
            "sender": item["sender"],
            "text": body,
            "sent_at": parsed_at,
            "epoch": int(parsed_at.timestamp()),
        })
    stats = {"lines": len(lines), "skipped_lines": skipped, "media": media, "system": system, "empty": empty}
    return messages, stats


def group_name_from(path: Path, override: str | None) -> str:
    if override:
        return override
    stem = path.stem
    for prefix in ("WhatsApp Chat with ", "WhatsApp Chat - ", "WhatsApp Chat "):
        if stem.startswith(prefix):
            return stem[len(prefix):].strip()
    return stem.strip()


def slug(value: str) -> str:
    return re.sub(r"[^a-z0-9]+", "-", value.casefold()).strip("-") or "import"


def payload_for(message: dict, group_name: str, group_jid: str, broker_id: str) -> dict:
    uid = hashlib.sha256(
        f"{group_name}|{message['epoch']}|{message['sender']}|{message['text']}".encode("utf-8")
    ).hexdigest()[:24]
    return {
        "event": "messages.upsert",
        "instance": broker_id,
        "data": {
            "broker_id": broker_id,
            "key": {
                "remoteJid": group_jid,
                "fromMe": False,
                "id": f"import-{uid}",
            },
            "pushName": message["sender"],
            "sender": {"name": message["sender"]},
            "conversationName": group_name,
            "message": {"conversation": message["text"]},
            "messageTimestamp": message["epoch"],
        },
    }


def post(api: str, token: str, payload: dict, timeout: float, attempts: int = 6) -> dict:
    """Post one message, waiting out a rate limit instead of losing the message."""
    body = json.dumps(payload).encode("utf-8")
    for attempt in range(1, attempts + 1):
        request = urllib.request.Request(
            f"{api}/api/selfhost/ingest",
            data=body,
            headers={"Content-Type": "application/json", "X-PropAI-Internal-Token": token},
            method="POST",
        )
        try:
            with urllib.request.urlopen(request, timeout=timeout) as response:
                return json.loads(response.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            if exc.code != 429 or attempt == attempts:
                raise
            wait = 2.0 * attempt
            try:
                wait = float(exc.headers.get("Retry-After") or wait)
            except (TypeError, ValueError):
                pass
            time.sleep(min(max(wait, 0.5), 30.0))
    raise RuntimeError("rate limit never cleared")


def main() -> int:
    parser = argparse.ArgumentParser(description="Import a WhatsApp chat export into a running PropAI stack.")
    parser.add_argument("export", help="path to the WhatsApp .txt export")
    parser.add_argument("--api", default=os.environ.get("PROPAI_SELFHOST_API", "http://localhost:8000"))
    parser.add_argument("--token", default=os.environ.get("PROPAI_INTERNAL_TOKEN", "selfhost-internal-token"))
    parser.add_argument("--broker-id", default=os.environ.get("PROPAI_IMPORT_BROKER_ID", "propai-import"),
                        help="broker id of the connection row the ingest route checks (default propai-import)")
    parser.add_argument("--group-name", default=None, help="group name; defaults to the export filename")
    parser.add_argument("--timezone", default=os.environ.get("PROPAI_IMPORT_TIMEZONE", "Asia/Kolkata"),
                        help="timezone the export's timestamps are written in (default Asia/Kolkata)")
    parser.add_argument("--month-first", action="store_true", help="the export writes month before day")
    parser.add_argument("--day-first", action="store_true", help="force day before month")
    parser.add_argument("--limit", type=int, default=0, help="import at most this many messages")
    parser.add_argument("--concurrency", type=int, default=4, help="messages posted in parallel (default 4)")
    parser.add_argument("--rate", type=float, default=20.0,
                        help="messages posted per second (default 20; the stack allows 100)")
    parser.add_argument("--timeout", type=float, default=120.0, help="per-request timeout in seconds")
    parser.add_argument("--dry-run", action="store_true", help="parse and report, post nothing")
    args = parser.parse_args()

    path = Path(args.export)
    if not path.is_file():
        print(f"error: {path} is not a file", file=sys.stderr)
        return 2
    text = path.read_text(encoding="utf-8", errors="replace")
    stamps = [line for line in text.splitlines() if IOS_LINE.match(clean_line(line)) or ANDROID_LINE.match(clean_line(line))]
    if args.day_first:
        dayfirst = True
    elif args.month_first:
        dayfirst = False
    else:
        dayfirst = not looks_month_first(stamps)
    tz = ZoneInfo(args.timezone) if ZoneInfo is not None else None

    messages, stats = parse_export(text, dayfirst, tz)
    if args.limit:
        messages = messages[: args.limit]
    group_name = group_name_from(path, args.group_name)
    group_jid = f"import-{slug(group_name)}@g.us"

    print(f"export: {path.name}")
    print(f"group: {group_name} ({group_jid})")
    print(f"date order: {'day first' if dayfirst else 'month first'}, timezone {args.timezone}")
    print(f"lines: {stats['lines']}, messages: {len(messages)}, skipped: "
          f"{stats['media']} media, {stats['system']} system, {stats['empty']} empty, "
          f"{stats['skipped_lines']} unparsed lines")
    if messages:
        first, last = messages[0]["sent_at"], messages[-1]["sent_at"]
        print(f"range: {first.isoformat()} to {last.isoformat()}")
    if args.dry_run:
        if messages:
            sample = messages[0]
            print(f"first message: {sample['sender']}: {sample['text'][:120]}")
        print("dry run: nothing posted")
        return 0
    if not messages:
        print("nothing to import", file=sys.stderr)
        return 1

    started = time.time()
    interval = 1.0 / max(args.rate, 0.1)
    pace_lock = __import__("threading").Lock()
    next_slot = [time.monotonic()]
    posted = 0
    cards = 0
    ignored = 0
    failures: list[str] = []
    lock = __import__("threading").Lock()

    def send(message: dict) -> None:
        nonlocal posted, cards, ignored
        payload = payload_for(message, group_name, group_jid, args.broker_id)
        with pace_lock:
            now = time.monotonic()
            slot = max(now, next_slot[0])
            next_slot[0] = slot + interval
        if slot > now:
            time.sleep(slot - now)
        try:
            result = post(args.api, args.token, payload, args.timeout)
        except urllib.error.HTTPError as exc:
            detail = exc.read().decode("utf-8", "replace")[:200]
            with lock:
                failures.append(f"{exc.code} {detail}")
            return
        except Exception as exc:  # network, timeout, bad JSON
            with lock:
                failures.append(str(exc)[:200])
            return
        with lock:
            if result.get("status") == "ignored":
                ignored += 1
            else:
                posted += 1
                cards += int(result.get("cards") or 0)
            done = posted + ignored + len(failures)
            if done % 200 == 0 or done == len(messages):
                elapsed = max(time.time() - started, 0.001)
                print(f"  {done}/{len(messages)} messages, {cards} cards, {elapsed:.0f}s "
                      f"({done / elapsed:.1f}/s)", flush=True)

    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.concurrency)) as pool:
        list(pool.map(send, messages))

    elapsed = time.time() - started
    print()
    print(f"posted {posted} messages, {ignored} ignored, {cards} cards in {elapsed:.0f}s")
    if failures:
        print(f"{len(failures)} failed; first: {failures[0]}", file=sys.stderr)
        return 1
    print("now search them: curl -s \"$API/api/external/v1/listings/search?q=<word>\" "
          "-H \"Authorization: Bearer <key>\"")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
