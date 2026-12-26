import { shouldCachePublicAsset } from "./offline-cache-core.mjs";

const CACHE = "genzvid-public-shell-20261226-v1";
const CORE = ["/", "/index.html", "/offline.html", "/offline.css", "/manifest.json", "/precache-manifest.json", "/offline-cache-core.mjs", "/offline-status.js", "/offline-status.css"];

async function cacheOne(cache, path) {
  try {
    const response = await fetch(path, { cache: "reload", credentials: "same-origin" });
    if (response.ok && response.type !== "opaque" && !response.headers.has("set-cookie")) {
      await cache.put(path, response);
    }
  } catch {}
}

async function precacheAssets(cache, assets) {
  for (let index = 0; index < assets.length; index += 8) {
    await Promise.allSettled(assets.slice(index, index + 8).map(path => cacheOne(cache, path)));
  }
}

self.addEventListener("install", event => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    let assets = CORE;
    try {
      const response = await fetch("/precache-manifest.json", { cache: "no-store" });
      if (response.ok) {
        const manifest = await response.json();
        if (Array.isArray(manifest.assets)) assets = [...new Set([...CORE, ...manifest.assets])];
      }
    } catch {}
    await precacheAssets(cache, assets);
    await self.skipWaiting();
  })());
});

self.addEventListener("activate", event => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.filter(key => key.startsWith("genzvid-public-shell-") && key !== CACHE).map(key => caches.delete(key)));
    await self.clients.claim();
  })());
});

self.addEventListener("fetch", event => {
  const request = event.request;
  const url = new URL(request.url);
  if (request.method !== "GET" || url.origin !== self.location.origin || request.headers.has("Authorization") || request.headers.has("Range")) return;

  if (request.mode === "navigate") {
    event.respondWith(fetch(request).catch(async () => {
      const cache = await caches.open(CACHE);
      return await cache.match(request) || await cache.match("/index.html") || await cache.match("/offline.html");
    }));
    return;
  }

  if (!shouldCachePublicAsset({
    method: request.method,
    origin: url.origin,
    appOrigin: self.location.origin,
    pathname: url.pathname,
    authorization: request.headers.has("Authorization"),
    range: request.headers.has("Range")
  })) return;

  event.respondWith(fetch(request).then(response => {
    if (response.ok && response.type !== "opaque" && !response.headers.has("set-cookie")) {
      caches.open(CACHE).then(cache => cache.put(request, response.clone())).catch(() => {});
    }
    return response;
  }).catch(async () => {
    const cache = await caches.open(CACHE);
    return await cache.match(request) || await cache.match(url.pathname);
  }));
});
