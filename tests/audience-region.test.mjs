import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { normalizeAudienceRegion } from "../audience-region.mjs";

test("audience analytics retain only coarse country, region and continent labels", () => {
  const result = normalizeAudienceRegion({
    country: "bd",
    region: "Dhaka Division",
    continent: "Asia",
    latitude: 23.7,
    longitude: 90.4,
    ip: "203.0.113.1"
  });
  assert.deepEqual(result, { country: "BD", region: "Dhaka Division", continent: "Asia" });
  assert.equal("latitude" in result, false);
  assert.equal("longitude" in result, false);
  assert.equal("ip" in result, false);
});

test("unknown or malformed geo data stays unknown and bounded", () => {
  assert.deepEqual(normalizeAudienceRegion({ country: "XX", region: "x".repeat(200), continent: "A".repeat(30) }), {
    country: "unknown", region: "x".repeat(80), continent: "AAAAAAAAAA"
  });
  assert.equal(normalizeAudienceRegion({ country: "1!", region: "\u0000hidden" }).country, "unknown");
});

test("Creator Studio uses authenticated coarse geo and clearly avoids GPS collection", async () => {
  const source = await readFile(new URL("../spark-app.js", import.meta.url), "utf8");
  assert.match(source, /cloudRequest\("\/audience-region"/);
  assert.match(source, /Estimated audience country \/ region/);
  assert.match(source, /GPS is not collected/);
  assert.match(source, /normalizeAudienceRegion/);
});
