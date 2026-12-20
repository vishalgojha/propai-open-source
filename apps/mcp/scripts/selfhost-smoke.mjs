// Smoke test for the self-hosted MCP server, run inside the mcp container:
//
//   docker compose run --rm -T mcp node scripts/selfhost-smoke.mjs
//
// Starts the stdio transport in the same container, lists tools, calls
// raw_message_search against the seeded database and fails if no message comes
// back. This is the MCP half of the self-host CI check; the API half is a curl
// in the workflow.

import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StdioClientTransport } from "@modelcontextprotocol/sdk/client/stdio.js";

const QUERY = process.env.SELFHOST_SMOKE_QUERY || "BKC";

function fail(message) {
  console.error(`::error::${message}`);
  process.exit(1);
}

const transport = new StdioClientTransport({
  command: process.execPath,
  args: ["dist/stdio.js"],
  env: { ...process.env },
  stderr: "inherit",
});

const client = new Client({ name: "selfhost-smoke", version: "1.0.0" }, { capabilities: {} });

try {
  await client.connect(transport);
} catch (error) {
  fail(`MCP client could not connect: ${error instanceof Error ? error.message : error}`);
}

const tools = await client.listTools();
if (!tools.tools.some((tool) => tool.name === "raw_message_search")) {
  fail(`raw_message_search is missing; the server listed ${tools.tools.length} tool(s)`);
}
console.log(`MCP server listed ${tools.tools.length} tool(s), raw_message_search present`);

let text = "";
try {
  const result = await client.callTool({
    name: "raw_message_search",
    arguments: { query: QUERY, limit: 3 },
  });
  text = (result.content || []).map((part) => part.text || "").join("\n");
} catch (error) {
  fail(`raw_message_search failed: ${error instanceof Error ? error.message : error}`);
}

await client.close();

if (!/raw message/i.test(text)) {
  fail(`raw_message_search returned no messages for "${QUERY}": ${text.slice(0, 500)}`);
}
if (!text.includes(QUERY)) {
  fail(`raw_message_search results do not mention "${QUERY}": ${text.slice(0, 500)}`);
}

console.log(`MCP raw_message_search("${QUERY}") returned messages:`);
console.log(text.split("\n").slice(0, 8).join("\n"));
