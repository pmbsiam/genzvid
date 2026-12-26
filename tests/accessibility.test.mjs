import test from "node:test";
import assert from "node:assert/strict";
import { accessibilityClassNames, normalizeAccessibilityPreferences } from "../accessibility-core.mjs";

test("accessibility preferences clamp text scale and normalize toggles", () => {
  assert.deepEqual(normalizeAccessibilityPreferences({ textScale: 999, highContrast: 1 }), {
    textScale: 140, highContrast: false, reduceMotion: false, underlineLinks: false
  });
  assert.equal(normalizeAccessibilityPreferences({ textScale: 87 }).textScale, 100);
  assert.equal(normalizeAccessibilityPreferences({ textScale: 117 }).textScale, 115);
});

test("accessibility class list only includes enabled preferences", () => {
  assert.deepEqual(accessibilityClassNames({ highContrast: true, reduceMotion: true }), [
    "a11y-high-contrast", "a11y-reduce-motion"
  ]);
});

test("accessibility UI includes keyboard skip link and live announcements", async () => {
  const { result } = await import("node:fs/promises").then(fs => fs.readFile(new URL("../accessibility.js", import.meta.url), "utf8").then(content => ({ result: content })));
  assert.match(result, /Skip to main content/);
  assert.match(result, /aria-live/);
  assert.match(result, /aria-expanded/);
  assert.match(result, /prefers-reduced-motion|a11y-reduce-motion/);
});
