// Smoke test for the self-hosted MCP server, run inside the mcp container:
//
//   docker compose run --rm -T mcp node scripts/selfhost-smoke.mjs
//
// Starts the stdio transport in the same container, lists tools, then calls the
// three typed tools the release turns on — raw_message_search, market_search,
// requirement_search and listing_get — against the database the API half of CI
// just ingested into. Every one of them must answer for the workspace that owns
// the cards and answer with nothing for a second workspace, so a tenant filter
// that stops filtering fails here rather than in production.

import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StdioClientTransport } from "@modelcontextprotocol/sdk/client/stdio.js";

// The repo carries no sample data, so this script and
// selfhost/ci/ingest_then_search.py define the payload CI ingests. Every name
// and number here is synthetic.
const QUERY = process.env.SELFHOST_SMOKE_QUERY || "Sample Residency Alpha";
const EXPECTED_CARDS = [
  { building: "Sample Residency Alpha", price: 400000000, priceFormatted: "₹40 Cr", bhk: 3 },
  { building: "Sample Residency Beta", price: 245000000, priceFormatted: "₹24.5 Cr", bhk: 4 },
  { building: "Sample Residency Gamma", price: 315000000, priceFormatted: "₹31.5 Cr", bhk: null },
];
const REQUIREMENT_LOCALITY = "Test Nagar";
// Created by selfhost/ci/ingest_then_search.py, which the workflow runs before
// this step. It owns no cards.
const SECOND_WORKSPACE = "55555555-5555-4555-8555-555555555555";

function fail(message) {
  console.error(`::error::${message}`);
  process.exit(1);
}

async function connect(env) {
  const transport = new StdioClientTransport({
    command: process.execPath,
    args: ["dist/stdio.js"],
    env: { ...process.env, ...env },
    stderr: "inherit",
  });
  const client = new Client({ name: "selfhost-smoke", version: "1.0.0" }, { capabilities: {} });
  try {
    await client.connect(transport);
  } catch (error) {
    fail(`MCP client could not connect: ${error instanceof Error ? error.message : error}`);
  }
  return client;
}

async function call(client, name, args) {
  let result;
  try {
    result = await client.callTool({ name, arguments: args });
  } catch (error) {
    fail(`${name} failed: ${error instanceof Error ? error.message : error}`);
  }
  const text = (result.content || []).map((part) => part.text || "").join("\n");
  return { text, structured: result.structuredContent || {} };
}

const workspaceOne = await connect({});
const tools = await workspaceOne.listTools();
for (const name of ["raw_message_search", "market_search", "requirement_search", "listing_get"]) {
  if (!tools.tools.some((tool) => tool.name === name)) {
    fail(`${name} is missing; the server listed ${tools.tools.length} tool(s)`);
  }
}
console.log(`MCP server listed ${tools.tools.length} tool(s); the four checked tools are present`);

// ── raw messages ────────────────────────────────────────────────────────────
const raw = await call(workspaceOne, "raw_message_search", { query: QUERY, limit: 3 });
if (!/raw message/i.test(raw.text) || !raw.text.includes(QUERY)) {
  fail(`raw_message_search returned no messages for "${QUERY}": ${raw.text.slice(0, 500)}`);
}
console.log(`raw_message_search("${QUERY}") returned messages`);

// ── listings ────────────────────────────────────────────────────────────────
const market = await call(workspaceOne, "market_search", { query: "Sample Residency", limit: 5 });
const marketRows = market.structured.results || [];
for (const expected of EXPECTED_CARDS) {
  const row = marketRows.find((item) => item.building_name === expected.building);
  if (!row) {
    fail(`market_search did not return ${expected.building}: ${market.text.slice(0, 800)}`);
  }
  if (row.price !== expected.price || row.price_formatted !== expected.priceFormatted) {
    fail(`${expected.building} came back at ${row.price} (${row.price_formatted}), expected ${expected.price}`);
  }
  if ((row.bhk ?? null) !== expected.bhk) {
    fail(`${expected.building} came back as ${row.bhk} BHK, expected ${expected.bhk}`);
  }
}
if (marketRows.length !== EXPECTED_CARDS.length) {
  fail(`market_search returned ${marketRows.length} card(s), the broadcast carries ${EXPECTED_CARDS.length}`);
}
if (/last seen date unavailable/i.test(market.text)) {
  fail(`a listing came back without a last-seen date: ${market.text.slice(0, 800)}`);
}
if (/\d{6,}\s*Cr/.test(market.text)) {
  fail(`a listing price is off by orders of magnitude: ${market.text.slice(0, 800)}`);
}
console.log(`market_search returned the ingested listings:\n${market.text.split("\n").slice(0, 5).join("\n")}`);

// ── the requirement post is demand, not inventory ───────────────────────────
const requirement = await call(workspaceOne, "requirement_search", { location: REQUIREMENT_LOCALITY, limit: 5 });
if (/No matching requirements found/i.test(requirement.text)) {
  fail(`requirement_search found nothing for ${REQUIREMENT_LOCALITY}: ${requirement.text.slice(0, 500)}`);
}
if (!requirement.text.includes(REQUIREMENT_LOCALITY)) {
  fail(`requirement_search did not return the ${REQUIREMENT_LOCALITY} requirement: ${requirement.text.slice(0, 500)}`);
}
console.log(`requirement_search("${REQUIREMENT_LOCALITY}") returned the requirement`);

const demandInMarket = await call(workspaceOne, "market_search", { query: "requirement 3 BHK Test Nagar 1.5 lakh rent", limit: 5 });
if (/150000|residential_rent|Requirement:/i.test(demandInMarket.text)) {
  fail(`market_search returned the requirement post as inventory: ${demandInMarket.text.slice(0, 800)}`);
}
console.log("market_search does not return the requirement post");

// ── every card the search showed resolves to that same card ─────────────────
// A broadcast carries several listings, and each card's id has to name its own
// slice. If the id resolves to a different card, a client that follows it acts
// on the wrong property.
const rows = marketRows;
if (!rows.length) fail(`market_search returned no rows to fetch: ${JSON.stringify(market.structured).slice(0, 500)}`);
const seenIds = new Set();
for (const row of rows) {
  const listingId = String(row.source_message_id || row.id || row.listing_id || "");
  if (!listingId) fail(`a market_search row has no id: ${JSON.stringify(row).slice(0, 400)}`);
  if (seenIds.has(listingId)) fail(`two cards of one broadcast share the id ${listingId}`);
  seenIds.add(listingId);
  const single = await call(workspaceOne, "listing_get", { listing_id: listingId });
  if (/not found/i.test(single.text)) {
    fail(`listing_get could not fetch ${listingId}, which market_search just returned: ${single.text.slice(0, 500)}`);
  }
  if (/last seen date unavailable/i.test(single.text)) {
    fail(`listing_get(${listingId}) has no last-seen date: ${single.text.slice(0, 500)}`);
  }
  const shownPrice = String(row.price_formatted || "");
  if (shownPrice && !single.text.includes(shownPrice)) {
    fail(`market_search showed ${listingId} at ${shownPrice} but listing_get says: ${single.text.slice(0, 500)}`);
  }
  console.log(`listing_get(${listingId}): ${single.text.split("\n")[0]}`);
}
const listingId = [...seenIds][0];

await workspaceOne.close();

// ── a second workspace sees none of it ──────────────────────────────────────
const workspaceTwo = await connect({ PROPAI_TENANT_ID: SECOND_WORKSPACE });
const twoMarket = await call(workspaceTwo, "market_search", { query: "Sample Residency", limit: 5 });
if (/Sample Residency|₹/i.test(twoMarket.text)) {
  fail(`a second workspace saw a listing: ${twoMarket.text.slice(0, 800)}`);
}
const twoRequirement = await call(workspaceTwo, "requirement_search", { location: REQUIREMENT_LOCALITY, limit: 5 });
if (!/No matching requirements found/i.test(twoRequirement.text)) {
  fail(`a second workspace saw a requirement: ${twoRequirement.text.slice(0, 800)}`);
}
const twoListing = await call(workspaceTwo, "listing_get", { listing_id: String(listingId) });
if (!/not found/i.test(twoListing.text)) {
  fail(`a second workspace fetched listing ${listingId}: ${twoListing.text.slice(0, 800)}`);
}
await workspaceTwo.close();
console.log("second workspace: 0 listings, 0 requirements, listing_get not found");
