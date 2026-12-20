// Both tools that show a listing price must render the same string for the
// same row. market_search formats through formatCurrencyCr; listing_get used
// to append " Cr" to a rupee amount, so the same 400000000 row read
// "₹24.5 Cr" in one tool and "₹400000000 Cr" in the other.
import assert from "node:assert/strict";
import test from "node:test";

import { formatCurrencyCr } from "./format.js";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";

test("a rupee amount renders as Cr for both tools", () => {
  assert.equal(formatCurrencyCr(400000000), "₹40 Cr");
  assert.equal(formatCurrencyCr(245000000), "₹24.5 Cr");
  assert.equal(formatCurrencyCr(31500000), "₹3.15 Cr");
});

test("listing_get renders prices through the shared formatter", () => {
  const here = dirname(fileURLToPath(import.meta.url));
  const source = readFileSync(join(here, "..", "src", "tools", "listing.ts"), "utf8");
  assert.ok(
    source.includes("formatCurrencyCr("),
    "listing_get must format prices with formatCurrencyCr",
  );
  assert.ok(
    !/\$\{listing\.price[^}]*\}\s*Cr/.test(source),
    'listing_get must not append " Cr" to a raw price',
  );
});
