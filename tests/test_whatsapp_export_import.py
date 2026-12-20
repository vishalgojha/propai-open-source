"""The export importer, pinned against the four shapes WhatsApp writes.

No real export is used here: each shape is written out the way WhatsApp writes
it, including the left-to-right mark some systems put at the start of the first
line, and the parser has to read all four. The numbers and names are synthetic.
"""

from __future__ import annotations

import importlib.util
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location(
    "import_whatsapp_export", REPO / "selfhost" / "import_whatsapp_export.py"
)
import_whatsapp_export = importlib.util.module_from_spec(SPEC)
assert SPEC.loader is not None
sys.modules["import_whatsapp_export"] = import_whatsapp_export
SPEC.loader.exec_module(import_whatsapp_export)

parse_export = import_whatsapp_export.parse_export
group_name_from = import_whatsapp_export.group_name_from
payload_for = import_whatsapp_export.payload_for

ANDROID_12H = """12/05/24, 9:41 PM - Ravi: Sample Court - Test Nagar 2 BHK - 900 sq ft - 2.10 Cr
12/05/24, 9:42 PM - Priya: Sample Heights - Test Colony 3 BHK - 1200 sq ft - 3.40 Cr"""

ANDROID_24H = """12/05/2024, 21:41 - Ravi: Sample Court - Test Nagar 2 BHK - 900 sq ft - 2.10 Cr
12/05/2024, 21:42 - Priya: Sample Heights - Test Colony 3 BHK - 1200 sq ft - 3.40 Cr"""

IOS_12H = """[12/05/24, 9:41:23 PM] Ravi: Sample Court - Test Nagar 2 BHK - 900 sq ft - 2.10 Cr
[12/05/24, 9:42:10 PM] Priya: Sample Heights - Test Colony 3 BHK - 1200 sq ft - 3.40 Cr"""

IOS_24H_LTR = """\u200e[12/05/2024, 21:41:23] Ravi: Sample Court - Test Nagar 2 BHK - 900 sq ft - 2.10 Cr
\u200e[12/05/2024, 21:42:10] Priya: Sample Heights - Test Colony 3 BHK - 1200 sq ft - 3.40 Cr"""


def _parse(text: str):
    return parse_export(text, dayfirst=True, tz=None)


def test_android_12_hour_export():
    messages, stats = _parse(ANDROID_12H)
    assert [m["sender"] for m in messages] == ["Ravi", "Priya"]
    assert messages[0]["text"].startswith("Sample Court")
    assert messages[0]["sent_at"].hour == 21
    assert stats["skipped_lines"] == 0


def test_android_24_hour_export():
    messages, _ = _parse(ANDROID_24H)
    assert len(messages) == 2
    assert messages[1]["sent_at"].hour == 21 and messages[1]["sent_at"].minute == 42


def test_ios_bracketed_export():
    messages, _ = _parse(IOS_12H)
    assert len(messages) == 2
    assert messages[0]["sent_at"].second == 23
    assert messages[1]["sender"] == "Priya"


def test_ios_bracketed_export_with_left_to_right_mark():
    messages, _ = _parse(IOS_24H_LTR)
    assert len(messages) == 2
    assert messages[0]["sender"] == "Ravi"
    assert messages[0]["sent_at"].day == 12


def test_media_placeholders_and_system_lines_are_skipped():
    text = "\n".join([
        "12/05/24, 9:41 PM - Ravi: Sample Court - Test Nagar 2 BHK - 900 sq ft - 2.10 Cr",
        "12/05/24, 9:42 PM - Ravi: \u200eimage omitted",
        "12/05/24, 9:43 PM - Ravi: <Media omitted>",
        "12/05/24, 9:44 PM - Priya: This message was deleted",
        "Messages and calls are end-to-end encrypted. No one outside of this chat can read them.",
        "12/05/24, 9:45 PM - Priya: Sample Heights - Test Colony 3 BHK - 1200 sq ft - 3.40 Cr",
    ])
    messages, stats = _parse(text)
    assert [m["sender"] for m in messages] == ["Ravi", "Priya"]
    assert stats["media"] == 2
    # "This message was deleted" is a stamped system line; the encryption notice
    # has no stamp at all and is counted as an unparsed line, which is what it is.
    # The encryption notice has no stamp, so it continues the stamped line
    # above it and the pair is skipped as one system message.
    assert stats["system"] == 1
    assert stats["skipped_lines"] == 0


def test_a_multiline_message_keeps_its_continuation():
    text = "\n".join([
        "12/05/24, 9:41 PM - Ravi: Sample Court - Test Nagar 2 BHK",
        "900 sq ft - 2.10 Cr",
        "12/05/24, 9:42 PM - Priya: Sample Heights - Test Colony 3 BHK - 3.40 Cr",
    ])
    messages, _ = _parse(text)
    assert len(messages) == 2
    assert "900 sq ft" in messages[0]["text"]


def test_month_first_export_is_read_when_the_dates_say_so():
    text = "05/12/24, 9:41 PM - Ravi: Sample Court - Test Nagar 2 BHK - 2.10 Cr"
    messages, _ = parse_export(text, dayfirst=False, tz=None)
    assert messages[0]["sent_at"].month == 5 and messages[0]["sent_at"].day == 12


def test_group_name_comes_from_the_filename_or_the_flag():
    assert group_name_from(Path("WhatsApp Chat with Sample Brokers.txt"), None) == "Sample Brokers"
    assert group_name_from(Path("WhatsApp Chat - Sample Brokers.txt"), None) == "Sample Brokers"
    assert group_name_from(Path("anything.txt"), "Named Group") == "Named Group"


def test_the_payload_keeps_the_original_time_and_carries_no_phone_number():
    messages, _ = _parse(ANDROID_12H)
    payload = payload_for(messages[0], "Sample Brokers", "import-sample-brokers@g.us", "propai-import")
    data = payload["data"]
    assert data["messageTimestamp"] == messages[0]["epoch"]
    assert data["key"]["remoteJid"].endswith("@g.us")
    assert "participant" not in data["key"]
    assert "phone" not in data["sender"]
    assert data["broker_id"] == "propai-import"
