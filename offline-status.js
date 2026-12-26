function mountOfflineIndicator() {
  if (document.querySelector("[data-offline-indicator]")) return;
  const banner = document.createElement("div");
  banner.className = "offline-indicator";
  banner.dataset.offlineIndicator = "true";
  banner.setAttribute("role", "status");
  banner.setAttribute("aria-live", "polite");
  banner.textContent = "You're offline. Unsent text drafts stay on this device; uploads, calls and server updates need a connection.";
  banner.hidden = navigator.onLine;
  document.body.append(banner);
  window.addEventListener("offline", () => { banner.hidden = false; });
  window.addEventListener("online", () => { banner.hidden = true; });
}
if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", mountOfflineIndicator, { once: true });
else mountOfflineIndicator();
