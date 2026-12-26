import test from "node:test";
import assert from "node:assert/strict";
import { buildEmailShareUrl } from "../share-links.mjs";

test("email share link encodes title and HTTPS destination", () => {
  const href = buildEmailShareUrl("A & B", "https://genzvid.example/watch/123");
  assert.match(href, /^mailto:\?/);
  assert.match(decodeURIComponent(href), /Watch: A & B/);
  assert.match(decodeURIComponent(href), /https:\/\/genzvid\.example\/watch\/123/);
});

test("email share link rejects non-HTTPS and empty destinations", () => {
  assert.throws(() => buildEmailShareUrl("Title", "javascript:alert(1)"), /HTTPS/);
  assert.throws(() => buildEmailShareUrl("Title", ""), /required/);
});
