from services.google_drive_export import export_values


def test_export_values_is_private_and_source_faithful():
    rows = [{
        "id": 7,
        "building_name": "Ten BKC",
        "location": "Bandra East",
        "transaction_type": "rent",
        "asset_type": "office",
        "bhk": "",
        "area_sqft": 310,
        "quote": "1.6 Lacs",
        "furnishing": "",
        "availability": "available",
        "notes": "Corner unit",
        "updated_at": "2026-09-02T00:00:00Z",
        "contact_number": "+919000000093",
    }]
    values = export_values(rows)
    # The first column says what kind of record the row is (market listing or
    # private CRM card), which is why it is `record_type` and not an id.
    assert values[0][0] == "record_type"
    assert rows[0]["contact_number"] not in values[1]
    # record_type, source_id, title, building, location, transaction, asset
    assert values[1][:7] == ["private_crm", "7", "Ten BKC", "Ten BKC", "Bandra East", "rent", "office"]
