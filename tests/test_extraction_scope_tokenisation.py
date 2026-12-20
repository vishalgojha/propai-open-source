"""Locality entries are free text, so the matcher has to read what tenants typed.

Two shapes seen in practice: a workspace that stored
{primary_localities: ["Bandra", "khar and santacruz"]} and so lost every Khar
and Santacruz listing, and a Bandra workspace that lost a "BKC" post because
BKC was not selected separately. The message texts below are synthetic
examples built to exercise the same locality patterns.
"""

from extraction_scope import (
    configured_market_localities,
    market_scope_skip_reason,
)

# Example Realty (tenant aaaaaaaa), verbatim from workspace_market_preferences.
CHARIOT = {"primary_localities": ["Bandra", "khar and santacruz"],
           "nearby_localities": [],
           "transaction_types": ["sale", "rent"],
           "asset_types": ["residential", "commercial"]}

# A properly split selection, tenant bbbbbbbb.
VISHAL = {"primary_localities": ["Bandra East", "BKC", "Bandra West", "Khar West",
                                 "Santacruz West", "Bandra Kurla Complex"]}

# One pasted run with no separators, tenant cccccccc.
PASTED_RUN = {"primary_localities": ["Bandra West Khar West Santacruz West bandra East BKC or bandra Kurla complex"]}

KHAR_WEST_POST = ("*Sample 3bhk Flat on Sale in a New Building* "
                  "\U0001F4CD*Khar West (Near a landmark)* *Tastefully done up*")
SANTA_CRUZ_POST = ("*Sample 2BHK flats for Sale* Sample lane, off a main road, "
                   "Santacruz west Higher floor")
TEN_BKC_POST = ("\U0001F4B5*Sample lease options available in BKC* \u2022 Sample Tower "
                "1250 sqft 3 BHK 2.40 lakhs final")
ANDHERI_POST = ("\U0001F3D9\uFE0F *SAMPLE TOWER | 6BHK JODI FLAT FOR SALE / OUTRIGHT* "
                "\U0001F4CD Sample Circle, Andheri West")
OSHIWARA_POST = ("*URGENT SAMPLE SALE 4BHK* *Sample Heights, Oshiwara 4bhk* "
                 "*2bhk + 2bhk jodi on sale /outright*")
MOTA_MANSION_POST = ("\U0001F3E1 *SAMPLE SALE | SAMPLE MANSION* *Redevelopment by Sample Developers* "
                     "*1bhk + 1bhk on Sale / Outright* *Existing Carpet Area*: 936 sq. ft.")


def test_conjunction_inside_one_entry_is_split():
    assert configured_market_localities(CHARIOT) == ["bandra", "khar", "santacruz"]


def test_khar_and_santacruz_posts_are_now_in_scope_for_chariot():
    assert market_scope_skip_reason(KHAR_WEST_POST, CHARIOT) is None
    assert market_scope_skip_reason(SANTA_CRUZ_POST, CHARIOT) is None


def test_bkc_post_is_in_scope_for_a_bandra_workspace():
    assert market_scope_skip_reason(TEN_BKC_POST, CHARIOT) is None


def test_andheri_and_oshiwara_stay_out_for_chariot():
    assert market_scope_skip_reason(ANDHERI_POST, CHARIOT) == "outside_market_scope"
    assert market_scope_skip_reason(OSHIWARA_POST, CHARIOT) == "outside_market_scope"


def test_post_naming_only_a_building_still_has_no_locality():
    """Mota Mansion is a Bandra building, but the post never says so."""
    assert market_scope_skip_reason(MOTA_MANSION_POST, CHARIOT) == "outside_market_scope"


def test_bkc_alias_applies_without_selecting_bkc():
    spelled_out = {"primary_localities": ["Bandra Kurla Complex"]}
    assert market_scope_skip_reason(TEN_BKC_POST, spelled_out) is None
    bkc_only = {"primary_localities": ["BKC"]}
    assert market_scope_skip_reason("Office in Bandra Kurla Complex", bkc_only) is None


def test_bkc_selection_does_not_widen_to_all_of_bandra():
    bkc_only = {"primary_localities": ["BKC"]}
    assert market_scope_skip_reason("3 BHK in Bandra West", bkc_only) == "outside_market_scope"


def test_properly_split_selection_is_unchanged():
    assert configured_market_localities(VISHAL) == [
        "bandra east", "bkc", "bandra west", "khar west", "santacruz west",
        "bandra kurla complex",
    ]
    assert market_scope_skip_reason(KHAR_WEST_POST, VISHAL) is None
    assert market_scope_skip_reason(ANDHERI_POST, VISHAL) == "outside_market_scope"


def test_pasted_run_is_split_into_areas():
    assert configured_market_localities(PASTED_RUN) == [
        "bandra west", "khar west", "santacruz west", "bandra east", "bkc",
        "bandra kurla complex",
    ]
    assert market_scope_skip_reason(KHAR_WEST_POST, PASTED_RUN) is None
    assert market_scope_skip_reason(TEN_BKC_POST, PASTED_RUN) is None
    assert market_scope_skip_reason(ANDHERI_POST, PASTED_RUN) == "outside_market_scope"


def test_short_multiword_locality_is_not_torn_apart():
    """A direction word must not split a normal two-word locality."""
    assert configured_market_localities({"primary_localities": ["Bandra West"]}) == ["bandra west"]
    assert configured_market_localities({"primary_localities": ["Bandra Kurla Complex"]}) == [
        "bandra kurla complex"
    ]
