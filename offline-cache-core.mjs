const PUBLIC_EXTENSIONS = new Set([".html", ".css", ".js", ".mjs", ".json", ".woff2", ".svg", ".ico"]);
const PRIVATE_PREFIXES = ["/api/", "/rest/", "/auth/", "/storage/", "/functions/", "/rpc/", "/user-data/"];

export function shouldCachePublicAsset({ method = "GET", origin, appOrigin, pathname, authorization = false, range = false } = {}) {
  if (method !== "GET" || !origin || origin !== appOrigin || authorization || range) return false;
  const path = String(pathname || "/");
  if (PRIVATE_PREFIXES.some(prefix => path.startsWith(prefix))) return false;
  if (path.startsWith("/icons/") && /\.png$/i.test(path)) return true;
  const dot = path.lastIndexOf(".");
  if (dot < 0) return false;
  return PUBLIC_EXTENSIONS.has(path.slice(dot).toLowerCase());
}
