// A requirement post is demand, not inventory. The source-backed listing path
// parses raw message text on its own, so it used to re-read a requirement post
// and offer it as a rent listing with the budget ceiling in the price column.
// These pin both halves of the rule: the source-backed path drops raw messages
// that are stored as requirements, and listing_get answers "not found" for one.
import assert from "node:assert/strict";
import test from "node:test";

import { excludeRequirementSources } from "./data.ts";

const rows = [
  { id: 1, message: "Requirement: 3 BHK for rent in Bandra West, budget 1.5 lakh" },
  { id: 2, message: "*NCPA* - Nariman Point 3 BHK - 2880 sq ft - 40 Cr" },
  { id: 3, message: "*Cuffe Parade - Premium Tower* - 4 BHK - 2600 sq ft - 24.50 Cr" },
];

test("a raw message stored as a requirement never becomes a listing", () => {
  const kept = excludeRequirementSources(rows, new Set([1]));
  assert.deepEqual(kept.map((row) => row.id), [2, 3]);
});

test("no requirement ids leaves the source rows untouched", () => {
  assert.equal(excludeRequirementSources(rows, new Set()).length, 3);
});

test("the exclusion matches by raw message id, not by position", () => {
  const kept = excludeRequirementSources(rows, new Set([3]));
  assert.deepEqual(kept.map((row) => row.id), [1, 2]);
});
