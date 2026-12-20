import { NextResponse } from "next/server";

// Server-side proxy for the connect gate's sample preview. The public site's
// API routes carry no CORS headers, so the locked connect screen fetches
// through this route instead of cross-origin from the browser. Returns a
// slim, truthful sample of what is currently listed on PropAI. The
// latest-listings feed empties when inventory is older than 14 days, so the
// sample comes from the public search API with broad locality queries.
export const dynamic = "force-dynamic";

const SAMPLE_QUERIES = ["Bandra", "Andheri", "office", "2bhk"];

const PUBLIC_BASE = (process.env.PUBLIC_WWW_URL || process.env.NEXT_PUBLIC_SITE_URL || "http://localhost:3001").replace(/\/$/, "");

export async function GET() {
  for (const query of SAMPLE_QUERIES) {
    try {
      const response = await fetch(`${PUBLIC_BASE}/api/search?q=${encodeURIComponent(query)}`, {
        cache: "no-store",
        signal: AbortSignal.timeout(8000),
      });
      if (!response.ok) continue;
      const data = await response.json();
      const results = Array.isArray(data?.results) ? data.results : [];
      const listings = results.slice(0, 3).map((row: any) => ({
        title: row?.card?.title || null,
        location: row?.card?.locality || row?.buildingName || null,
        priceLabel: row?.card?.priceLabel || null,
        dealType: row?.card?.dealType || null,
        listedOn: row?.card?.freshnessLabel || row?.card?.updatedLabel || null,
      })).filter((listing: { title: string | null }) => listing.title);
      if (listings.length > 0) {
        return NextResponse.json({ listings }, { headers: { "Cache-Control": "no-store" } });
      }
    } catch {
      // Try the next query.
    }
  }
  // The gate works without the sample; fail quiet and let it hide.
  return NextResponse.json({ listings: [] });
}
