// market_search can return a card the typed tables never stored: the
// source-backed path parses raw messages directly. Its id has to resolve back
// to the same card through listing_get, or a client follows an id and is told
// the listing does not exist. This pins the resolution half; the CI smoke
// follows real ids from market_search through listing_get against a live
// database.
import assert from "node:assert/strict";
import test from "node:test";

import { sliceFromRawMessage } from "./data.ts";

const TEXT =
  "*Sample Residency Alpha* - Test Nagar 3 BHK - 2880 sq ft - Fully Furnished - 40 Cr\n" +
  "*Sample Residency Beta* - 4 BHK - 2600 sq ft - 24.50 Cr";

test("a source-backed id resolves to the card it was parsed from", () => {
  const card = sliceFromRawMessage({ rawId: 41, index: 0, text: TEXT });
  assert.ok(card, "the id market_search handed out resolved to nothing");
  assert.equal(card?.price, 400000000);
  assert.equal(card?.bhk, 3);
  assert.equal(card?.listing_id, "41:0");
});

test("an index the message does not have resolves to nothing", () => {
  assert.equal(sliceFromRawMessage({ rawId: 41, index: 9, text: TEXT }), null);
});

test("the resolved card keeps the id it was asked for", () => {
  const card = sliceFromRawMessage({ rawId: 42, index: 0, text: TEXT });
  assert.equal(card?.source_message_id, "42");
});
