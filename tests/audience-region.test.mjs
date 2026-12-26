import test from "node:test";
import assert from "node:assert/strict";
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
