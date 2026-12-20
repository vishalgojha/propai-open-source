import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StdioClientTransport } from "@modelcontextprotocol/sdk/client/stdio.js";

const BASE_ENV = {
  ...process.env,
  SUPABASE_URL: "http://127.0.0.1:3001",
  SUPABASE_SERVICE_KEY: process.env.SUPABASE_SERVICE_KEY,
  SUPABASE_JWT_SECRET: "selfhost-dev-jwt-secret-change-me-000000000000",
  PROPAI_REST_PREFIX: "",
  PROPAI_USER_ID: "22222222-2222-4222-8222-222222222222",
};

async function open(tenantId) {
  const transport = new StdioClientTransport({
    command: process.execPath,
    args: ["dist/stdio.js"],
    env: { ...BASE_ENV, PROPAI_TENANT_ID: tenantId },
    stderr: "inherit",
  });
  const client = new Client({ name: "proof", version: "1.0.0" }, { capabilities: {} });
  await client.connect(transport);
  return client;
}

function text(result) {
  return (result.content || []).map((p) => p.text || "").join("\n");
}

const one = await open("11111111-1111-4111-8111-111111111111");
const market = await one.callTool({ name: "market_search", arguments: { query: "3 BHK NCPA Nariman Point", limit: 5 } });
console.log("=== market_search (workspace 1) ===");
console.log(text(market).slice(0, 900));
const structured = market.structuredContent || {};
const rows = structured.results || [];
console.log("rows:", rows.length, rows.map((r) => `${r.building_name || r.title || "?"} ${r.price ?? ""}`).join(" | "));

let listingId = rows.length ? String(rows[0].source_message_id || rows[0].id || rows[0].listing_id || "") : "";
if (listingId) {
  const got = await one.callTool({ name: "listing_get", arguments: { listing_id: listingId } });
  console.log("=== listing_get ===", listingId);
  console.log(text(got).slice(0, 300));
} else {
  console.log("=== listing_get skipped: no id in market_search rows ===");
}
const req = await one.callTool({ name: "requirement_search", arguments: { query: "3 BHK rent Bandra West" } });
console.log("=== requirement_search (workspace 1) ===");
console.log(text(req).slice(0, 300));
await one.close();

const two = await open("55555555-5555-4555-8555-555555555555");
const market2 = await two.callTool({ name: "market_search", arguments: { query: "3 BHK NCPA Nariman Point", limit: 5 } });
const rows2 = (market2.structuredContent || {}).results || [];
console.log("=== market_search (workspace 2) rows:", rows2.length, "===");
console.log(text(market2).slice(0, 300));
const req2 = await two.callTool({ name: "requirement_search", arguments: { query: "3 BHK rent Bandra West" } });
console.log("=== requirement_search (workspace 2) ===");
console.log(text(req2).slice(0, 200));
const got2 = await two.callTool({ name: "listing_get", arguments: { listing_id: listingId || "301:0" } });
console.log("=== listing_get (workspace 2) ===");
console.log(text(got2).slice(0, 200));
await two.close();
