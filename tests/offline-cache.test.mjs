import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { shouldCachePublicAsset } from "../offline-cache-core.mjs";

const base = { method: "GET", origin: "https://genzvid.example", appOrigin: "https://genzvid.example" };

test("offline cache accepts public static app-shell assets", () => {
  for (const pathname of ["/index.html", "/spark-app.js", "/accessibility.css", "/manifest.json", "/icons/icon-192.png"]) {
    assert.equal(shouldCachePublicAsset({ ...base, pathname }), true, pathname);
  }
});

test("offline cache never stores private API, media or authenticated responses", () => {
  for (const pathname of ["/api/private.json", "/rest/v1/content", "/auth/v1/token", "/storage/v1/object/user.mp4", "/uploads/video.mp4"]) {
    assert.equal(shouldCachePublicAsset({ ...base, pathname }), false, pathname);
  }
  assert.equal(shouldCachePublicAsset({ ...base, pathname: "/spark-app.js", authorization: true }), false);
  assert.equal(shouldCachePublicAsset({ ...base, pathname: "/spark-app.js", range: true }), false);
  assert.equal(shouldCachePublicAsset({ ...base, origin: "https://supabase.example", pathname: "/auth/v1/health" }), false);
});

test("offline cache accepts only GET and same-origin public assets", () => {
  assert.equal(shouldCachePublicAsset({ ...base, method: "POST", pathname: "/spark-app.js" }), false);
  assert.equal(shouldCachePublicAsset({ ...base, origin: "https://cdn.example", pathname: "/spark-app.js" }), false);
});

test("precache manifest contains only allowlisted public static assets", async () => {
  const manifest = JSON.parse(await readFile(new URL("../precache-manifest.json", import.meta.url), "utf8"));
  assert.ok(manifest.assets.includes("/index.html"));
  assert.ok(manifest.assets.includes("/spark-app.js"));
  for (const pathname of manifest.assets.filter(path => path !== "/")) {
    assert.equal(shouldCachePublicAsset({ ...base, pathname }), true, pathname);
  }
});
