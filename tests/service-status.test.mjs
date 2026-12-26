import test from "node:test";
import assert from "node:assert/strict";
import { normalizeProbeResult, overallServiceState } from "../service-status-core.mjs";

test("service probes normalize success, latency and timestamps", () => {
  const result = normalizeProbeResult("Auth", { ok: true, latencyMs: 12.7, checkedAt: "2026-12-26T00:00:00Z" });
  assert.deepEqual(result, { name: "Auth", state: "operational", latencyMs: 13, checkedAt: "2026-12-26T00:00:00Z" });
});

test("overall service state distinguishes healthy, degraded and unavailable", () => {
  assert.equal(overallServiceState([]), "unknown");
  assert.equal(overallServiceState([{ state: "operational" }]), "operational");
  assert.equal(overallServiceState([{ state: "operational" }, { state: "unavailable" }]), "degraded");
  assert.equal(overallServiceState([{ state: "unavailable" }]), "unavailable");
});
