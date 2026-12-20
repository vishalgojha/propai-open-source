// A card whose slice named no locality is still real inventory. It used to be
// dropped by the normaliser, so an ingest that stored three cards could show
// one, and the two counts disagreed. It is kept now with an empty locality, and
// it must not answer a locality filter: a card that never said Bandra is not a
// Bandra result.
import assert from "node:assert/strict";
import test from "node:test";

import { normalizePublicListings, filterPublicListingRows } from "./data.ts";

const withLocality = {
  source_message_id: "7:0",
  listing_type: "listing_sale",
  title: "Sample Residency Alpha",
  location: "Test Nagar",
  sub_area: "Test Nagar",
  area: "Test Nagar",
  price: 400000000,
  price_type: "abs",
  bhk: 3,
  size_sqft: 2880,
};

const withoutLocality = {
  source_message_id: "7:1",
  listing_type: "listing_sale",
  title: "Sample Residency Beta",
  location: "",
  sub_area: "",
  area: "",
  price: 245000000,
  price_type: "abs",
  bhk: 4,
  size_sqft: 2600,
};

test("a card with no locality is kept", () => {
  const cards = normalizePublicListings([withLocality, withoutLocality]);
  assert.equal(cards.length, 2);
  const kept = cards.find((card) => card.source_message_id === "7:1");
  assert.ok(kept, "the card that names no locality was dropped");
  assert.equal(kept?.title, "Sample Residency Beta");
});

test("a placeholder locality is still dropped", () => {
  const cards = normalizePublicListings([{ ...withLocality, sub_area: "unknown", location: "unknown", area: "unknown" }]);
  assert.equal(cards.length, 0);
});

test("a card with no locality does not answer a locality filter", () => {
  const cards = normalizePublicListings([withLocality, withoutLocality]);
  const filtered = filterPublicListingRows(cards as any, { locality: "Test Nagar" });
  assert.deepEqual(filtered.map((card: any) => card.source_message_id), ["7:0"]);
});
