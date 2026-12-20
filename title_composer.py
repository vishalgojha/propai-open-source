"""One place composition for card titles.

A card title names the property and where it is. Both the router-side title
builder and the extraction-side JODI/dual-transaction titles have to say that
the same way: "3 BHK for sale in Anand 268, Khar West". When the two sides
composed it themselves they drifted, and one form ("for sale at Khar West" with
no building) reads as though the locality were the building.

Keep this module dependency-free: both ``routers.infra`` and ``extraction``
import it, and it must never import either of them.
"""

from __future__ import annotations


def clean_place(value: object) -> str:
    return " ".join(str(value or "").replace("_", " ").split()).strip(" ,|-\n\t")


def listing_place(building: object = "", locality: object = "") -> str:
    """Return "in <building>, <locality>", "in <building or locality>", or "".

    The building and its locality are joined with a comma, never a dash, and a
    locality that merely repeats the building is not said twice. A bare
    locality is still phrased with "in", because that reads as a place rather
    than as a property name.
    """
    building_text = clean_place(building)
    locality_text = clean_place(locality)
    if building_text and locality_text and building_text.casefold() != locality_text.casefold():
        return f"in {building_text}, {locality_text}"
    single = building_text or locality_text
    return f"in {single}" if single else ""


def listing_title(subject: object, transaction: str, building: object = "", locality: object = "") -> str:
    """Compose "<subject> for <transaction> <place>" with one place phrasing."""
    head = f"{clean_place(subject)} for {transaction}".strip()
    place = listing_place(building, locality)
    return f"{head} {place}".strip()
