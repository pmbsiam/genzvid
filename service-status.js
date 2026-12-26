import { normalizeProbeResult, overallServiceState } from "./service-status-core.mjs";
import { supabaseConfig } from "./supabase-config.js";

const list = document.querySelector("#service-list");
const summary = document.querySelector("#service-summary");
const checked = document.querySelector("#last-checked");
const refresh = document.querySelector("#refresh-status");
const labels = { operational: "Operational", unavailable: "Unavailable" };

async function probe(name, url) {
  const started = performance.now();
  try {
    const response = await fetch(url, { method: "GET", cache: "no-store", mode: "cors", signal: AbortSignal.timeout(7000) });
    return normalizeProbeResult(name, { ok: response.ok, latencyMs: performance.now() - started });
  } catch {
    return normalizeProbeResult(name, { ok: false, latencyMs: performance.now() - started });
  }
}

function render(services) {
  const state = overallServiceState(services);
  summary.dataset.state = state;
  summary.textContent = state === "operational" ? "All monitored services are operational" :
    state === "degraded" ? "Some services are experiencing issues" :
    state === "unavailable" ? "Monitored services are unavailable" : "Status is not available";
  list.replaceChildren();
  for (const service of services) {
    const item = document.createElement("li");
    const name = document.createElement("strong");
    const status = document.createElement("span");
    name.textContent = service.name;
    status.textContent = labels[service.state] + (service.latencyMs === null ? "" : ` · ${service.latencyMs} ms`);
    status.dataset.state = service.state;
    item.append(name, status);
    list.append(item);
  }
  checked.textContent = `Last checked: ${new Date().toLocaleString()}`;
}

async function check() {
  refresh.disabled = true;
  summary.textContent = "Checking services…";
  const results = await Promise.all([
    Promise.resolve(normalizeProbeResult("GEN Z VID web", { ok: true, latencyMs: 0 })),
    probe("Supabase authentication", `${supabaseConfig.url}/auth/v1/health`)
  ]);
  render(results);
  refresh.disabled = false;
}

refresh.addEventListener("click", check);
check();
window.setInterval(check, 60000);
