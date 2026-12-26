import test from "node:test";
import assert from "node:assert/strict";
import { countUniqueAccountViewers } from "../audience-analytics.mjs";
import { readFile } from "node:fs/promises";

test("unique viewer analytics deduplicates signed-in accounts across sessions", () => {
  assert.equal(countUniqueAccountViewers([
    { uid: "user-a" }, { uid: "user-a" }, { uid: "user-b" }, { uid: "" }, {}, null
  ]), 2);
  assert.equal(countUniqueAccountViewers([]), 0);
  assert.equal(countUniqueAccountViewers(null), 0);
});

test("creator analytics labels the metric as signed-in unique viewers", async () => {
  const source = await readFile(new URL("../spark-app.js", import.meta.url), "utf8");
  assert.match(source, /Unique viewers \(signed-in accounts\)/);
  assert.match(source, /countUniqueAccountViewers/);
  assert.match(source, /Load more analytics/);
});
