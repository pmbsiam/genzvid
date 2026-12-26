export function normalizeAudienceRegion(value = {}) {
  const rawCountry = String(value.country || "").trim().toUpperCase();
  const country = /^[A-Z]{2}$/.test(rawCountry) && rawCountry !== "XX" ? rawCountry : "unknown";
  const region = String(value.region || "").replace(/[\u0000-\u001f\u007f]/g, "").trim().slice(0, 80);
  const continent = String(value.continent || "unknown").replace(/[^A-Za-z_-]/g, "").slice(0, 10) || "unknown";
  return { country, region, continent };
}
