export function buildEmailShareUrl(title, url) {
  const subject = String(title || "GEN Z VID").trim().slice(0, 180);
  const body = String(url || "").trim().slice(0, 2000);
  if (!body) throw new Error("A share URL is required.");
  let parsed;
  try { parsed = new URL(body); } catch { throw new Error("Enter a valid share URL."); }
  if (parsed.protocol !== "https:") throw new Error("Only secure HTTPS links can be shared by email.");
  return "mailto:?subject=" + encodeURIComponent("Watch: " + subject) + "&body=" + encodeURIComponent(body);
}
