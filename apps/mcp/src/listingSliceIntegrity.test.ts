// One WhatsApp message can carry several listings. Each card must be its own
// slice: the name, price, BHK and area all from that slice, and the id carrying
// that slice's index. Before this, every card of a three-listing broadcast came
// back as "<raw>:0", so market_search showed the Cuffe Parade card under the id
// that listing_get resolved to NCPA — a broker acting on that id would fetch a
// different property than the one the card described.
import assert from "node:assert/strict";
import test from "node:test";

import { mapListingTableRowsToPublicListings } from "./data.ts";

// The three slices of selfhost/examples/broadcast.json, as the ingest stores
// them: one row per slice, each with its own listing_index.
const broadcastRows = [
  {
    id: 1,
    raw_message_id: 2,
    listing_index: 0,
    latest_raw_message_id: 2,
    representative_raw_message_id: 2,
    building_name: "NCPA",
    micro_market: "Nariman Point",
    bhk: "3",
    price: 400000000,
    price_unit: "abs",
    area_sqft: 2880,
    transaction_type: "sale",
    property_type: "residential",
    furnishing: "fully furnished",
  },
  {
    id: 2,
    raw_message_id: 2,
    listing_index: 1,
    latest_raw_message_id: 2,
    representative_raw_message_id: 2,
    building_name: "Cuffe Parade - Premium Tower",
    micro_market: "Cuffe Parade",
    bhk: "4",
    price: 245000000,
    price_unit: "abs",
    area_sqft: 2600,
    transaction_type: "sale",
    property_type: "residential",
  },
  {
    id: 3,
    raw_message_id: 2,
    listing_index: 2,
    latest_raw_message_id: 2,
    representative_raw_message_id: 2,
    building_name: "Waterfront towers",
    micro_market: "Colaba",
    bhk: null,
    price: 315000000,
    price_unit: "abs",
    area_sqft: 3000,
    transaction_type: "sale",
    property_type: "residential",
    // The whole message is attached as an excerpt; it must not become a source
    // of fields for a slice that is missing one.
    raw_message:
      "*NCPA* - Nariman Point 3 BHK - 2880 sq ft - Fully Furnished - 40 Cr\n" +
      "*Cuffe Parade - Premium Tower* - 4 BHK - 2600 sq ft - 24.50 Cr\n" +
      "*Waterfront towers* Near Colaba PO - 3000 sq ft - 31.50 Cr",
  },
];

test("each card of a multi-listing broadcast keeps its own slice's fields", () => {
  const cards = mapListingTableRowsToPublicListings(broadcastRows);
  assert.equal(cards.length, 3);

  const [ncpa, cuffe, waterfront] = cards;
  assert.deepEqual(
    [ncpa.source_message_id, ncpa.title, ncpa.price, ncpa.bhk, ncpa.size_sqft],
    ["2:0", "NCPA", 400000000, 3, 2880],
  );
  assert.deepEqual(
    [cuffe.source_message_id, cuffe.title, cuffe.price, cuffe.bhk, cuffe.size_sqft],
    ["2:1", "Cuffe Parade - Premium Tower", 245000000, 4, 2600],
  );
  assert.deepEqual(
    [waterfront.source_message_id, waterfront.title, waterfront.price, waterfront.size_sqft],
    ["2:2", "Waterfront towers", 315000000, 3000],
  );
});

test("every card of one message has its own id", () => {
  const ids = mapListingTableRowsToPublicListings(broadcastRows).map((card) => card.source_message_id);
  assert.equal(new Set(ids).size, ids.length, `cards share an id: ${ids.join(", ")}`);
});

test("a slice missing a BHK does not inherit a sibling's BHK from the message", () => {
  const [, , waterfront] = mapListingTableRowsToPublicListings(broadcastRows);
  assert.equal(waterfront.bhk, null);
});

test("a single-listing message still reads a missing field from its own text", () => {
  const [card] = mapListingTableRowsToPublicListings([
    {
      id: 9,
      raw_message_id: 9,
      listing_index: 0,
      latest_raw_message_id: 9,
      building_name: "Beau Pride",
      micro_market: "Bandra West",
      bhk: null,
      price: null,
      price_unit: "abs",
      area_sqft: null,
      transaction_type: "rent",
      property_type: "residential",
      raw_message: "Beau Pride - Bandra West - 3 BHK for rent - 1275 sqft - ₹3.25L",
    },
  ]);
  assert.equal(card.source_message_id, "9:0");
  assert.equal(card.bhk, 3);
  assert.equal(card.size_sqft, 1275);
});
