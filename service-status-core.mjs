export function normalizeProbeResult(name, result) {
  const ok = result?.ok === true;
  const latencyMs = Number.isFinite(result?.latencyMs) ? Math.max(0, Math.round(result.latencyMs)) : null;
  return {
    name: String(name || "Service"),
    state: ok ? "operational" : "unavailable",
    latencyMs,
    checkedAt: result?.checkedAt || new Date().toISOString()
  };
}

export function overallServiceState(services) {
  if (!Array.isArray(services) || services.length === 0) return "unknown";
  if (services.every(service => service.state === "operational")) return "operational";
  if (services.some(service => service.state === "operational")) return "degraded";
  return "unavailable";
}
