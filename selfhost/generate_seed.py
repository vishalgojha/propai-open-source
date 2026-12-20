"""Generate selfhost/seed.sql: a workspace, one API key and 300 broker messages.

Deterministic: same output every run. Synthetic numbers only, and the phone
values follow the 9000000xxx range the tests already use, so nothing here can
collide with a real subscriber.

    python3 selfhost/generate_seed.py > selfhost/seed.sql
"""

from __future__ import annotations

import hashlib
import random
from datetime import datetime, timedelta, timezone

TENANT_ID = "11111111-1111-4111-8111-111111111111"
USER_ID = "22222222-2222-4222-8222-222222222222"
KEY_ID = "33333333-3333-4333-8333-333333333333"

# Local development token. Not a secret: it only opens this seeded database.
DEV_TOKEN = "ppai_selfhost_local_dev_token_change_me_000000"

GROUPS = [
    "Bandra West Brokers",
    "Khar Santacruz Deals",
    "BKC Commercial Circle",
    "Juhu Versova Rentals",
]

BROKERS = [
    ("Ravi Deshmukh", "9000000011"),
    ("Nisha Kulkarni", "9000000012"),
    ("Farhan Shaikh", "9000000013"),
    ("Meera Iyer", "9000000014"),
    ("Aditya Rao", "9000000015"),
    ("Priya Nair", "9000000016"),
]

BUILDINGS = [
    ("Rustomjee Paramount", "Khar West"),
    ("Lodha Bellissimo", "Mahalaxmi"),
    ("Kalpataru Magnus", "Bandra East"),
    ("Omkar 1973", "Worli"),
    ("Sunteck Signia Pearl", "BKC"),
    ("Ashiana", "Bandra West"),
    ("Pioneer Heights", "Khar West"),
    ("Ten BKC", "BKC"),
    ("Rustomjee Elements", "Juhu"),
    ("Parinee Crescenzo", "BKC"),
]

LISTING_TEMPLATES = [
    "*{building}* {bhk} BHK, {area} sqft carpet, {floor} floor, {furnishing}, {locality}. Asking {price}. {note}",
    "{bhk} BHK for sale in *{building}*, {locality}. {area} sqft, {furnishing}. Price {price}. {note}",
    "*{building}* — {bhk} BHK {furnishing} flat, {area} sqft carpet, {locality}. {price} negotiable. {note}",
    "Available {bhk} BHK in {building}, {locality}, {area} sqft, {floor} floor, {furnishing}. Expecting {price}. {note}",
]

RENT_TEMPLATES = [
    "*{building}* {bhk} BHK on rent, {area} sqft, {furnishing}, {locality}. {price} per month. {note}",
    "{bhk} BHK available on rent in {building}, {locality}. {area} sqft, {furnishing}. Rent {price}/month. {note}",
]

REQUIREMENT_TEMPLATES = [
    "Requirement: {bhk} BHK in {locality}, budget {budget}, {furnishing}, immediate possession. {note}",
    "Client requirement — {bhk} BHK {locality}, {furnishing}, budget {budget}. {note}",
]

NOTES = [
    "Call for inspection.",
    "Owner keen to close.",
    "Brokerage applicable.",
    "Parking included.",
    "Sea facing, corner unit.",
    "Society allows company lease.",
    "Ready to move.",
    "Two covered parking.",
]

FURNISHING = ["unfurnished", "semi-furnished", "fully furnished"]
FLOORS = ["3rd", "7th", "11th", "14th", "19th", "23rd"]


def price_sale(rng: random.Random) -> str:
    crores = round(rng.uniform(1.8, 14.5), 2)
    return f"₹{crores:g} Cr"


def price_rent(rng: random.Random) -> str:
    lakhs = round(rng.uniform(0.55, 4.2), 2)
    return f"₹{lakhs:g} Lakh"


def budget(rng: random.Random) -> str:
    low = rng.choice([80, 95, 120, 150, 175])
    high = low + rng.choice([10, 15, 25, 40])
    return f"₹{low}L–₹{high}L"


def sql_quote(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def build_rows() -> list[tuple[str, str, str, str, str, str]]:
    rng = random.Random(20261220)
    rows: list[tuple[str, str, str, str, str, str]] = []
    now = datetime.now(timezone.utc).replace(microsecond=0)
    for index in range(300):
        broker, phone = BROKERS[index % len(BROKERS)]
        group = GROUPS[index % len(GROUPS)]
        building, locality = BUILDINGS[index % len(BUILDINGS)]
        bhk = rng.choice([1, 2, 2, 3, 3, 4])
        area = rng.choice([420, 520, 610, 780, 950, 1150, 1340, 1620, 2100])
        furnishing = rng.choice(FURNISHING)
        floor = rng.choice(FLOORS)
        note = rng.choice(NOTES)
        kind = index % 10
        if kind < 5:
            template = rng.choice(LISTING_TEMPLATES)
            body = template.format(
                building=building, bhk=bhk, area=area, floor=floor,
                furnishing=furnishing, locality=locality,
                price=price_sale(rng), note=note,
            )
        elif kind < 8:
            template = rng.choice(RENT_TEMPLATES)
            body = template.format(
                building=building, bhk=bhk, area=area, furnishing=furnishing,
                locality=locality, price=price_rent(rng), note=note,
            )
        else:
            template = rng.choice(REQUIREMENT_TEMPLATES)
            body = template.format(
                bhk=bhk, locality=locality, furnishing=furnishing,
                budget=budget(rng), note=note,
            )
        # Spread over the last 20 days so the default 30-day search window
        # covers every row.
        minutes_ago = rng.randint(30, 20 * 24 * 60)
        ts = now - timedelta(minutes=minutes_ago)
        rows.append((group, broker, phone, body, ts.isoformat(), f"selfhost-{index:04d}"))
    rows.sort(key=lambda row: row[4])
    return rows


def main() -> None:
    digest = hashlib.sha256(DEV_TOKEN.encode("utf-8")).hexdigest()
    out: list[str] = []
    out.append("-- Generated by selfhost/generate_seed.py. Do not edit by hand.")
    out.append("-- One workspace, one API key, 300 synthetic broker messages.")
    out.append("")
    out.append("insert into auth.users (id, email) values")
    out.append(f"  ({sql_quote(USER_ID)}, 'selfhost@example.invalid')")
    out.append("on conflict (id) do nothing;")
    out.append("")
    out.append("insert into public.organizations (id, name) values")
    out.append(f"  ({sql_quote(TENANT_ID)}, 'Self-host workspace')")
    out.append("on conflict (id) do nothing;")
    out.append("")
    out.append("insert into public.organization_members (organization_id, user_id, role, is_active)")
    out.append(f"values ({sql_quote(TENANT_ID)}, {sql_quote(USER_ID)}, 'owner', true)")
    out.append("on conflict do nothing;")
    out.append("")
    out.append("insert into public.external_agent_api_keys")
    out.append("  (id, tenant_id, created_by, label, key_prefix, key_hash, scopes)")
    out.append("values")
    out.append(
        f"  ({sql_quote(KEY_ID)}, {sql_quote(TENANT_ID)}, {sql_quote(USER_ID)}, "
        f"'Self-host key', 'ppai_', {sql_quote(digest)}, "
        "array['raw_messages:read','inventory:read','requirements:read','matches:read'])"
    )
    out.append("on conflict (id) do nothing;")
    out.append("")
    out.append("truncate table public.raw_messages restart identity;")
    out.append("")
    out.append(
        "insert into public.raw_messages "
        "(tenant_id, group_name, sender, sender_jid, sender_phone, message, "
        "message_hash, timestamp, source, is_group, message_uid, processed)"
    )
    out.append("values")
    values: list[str] = []
    for group, broker, phone, body, ts, uid in build_rows():
        message_hash = hashlib.sha256(body.encode("utf-8")).hexdigest()[:32]
        values.append(
            "  ("
            + ", ".join(
                [
                    sql_quote(TENANT_ID),
                    sql_quote(group),
                    sql_quote(broker),
                    sql_quote(f"{phone}@s.whatsapp.net"),
                    sql_quote(phone),
                    sql_quote(body),
                    sql_quote(message_hash),
                    f"{sql_quote(ts)}::timestamptz",
                    "'WHATSAPP'",
                    "true",
                    sql_quote(uid),
                    "true",
                ]
            )
            + ")"
        )
    out.append(",\n".join(values) + ";")
    out.append("")
    out.append("select count(*) as seeded_messages from public.raw_messages;")
    print("\n".join(out))


if __name__ == "__main__":
    main()
