import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { subscribeCollectionRealtime } from "../realtime-sync.mjs";

function fakeRealtimeClient() {
  const calls = [];
  const channel = {
    on(event, filter, callback) { calls.push({ event, filter, callback }); return this; },
    subscribe() { calls.push({ subscribed: true }); return this; }
  };
  return {
    calls,
    channel(name) { calls.push({ name }); return channel; },
    removeChannel(value) { calls.push({ removed: value === channel }); }
  };
}

test("realtime collection subscription listens to database changes and debounces refresh", async () => {
  const client = fakeRealtimeClient();
  let refreshes = 0;
  const stop = subscribeCollectionRealtime(client, "test-channel", "content/item/comments", () => refreshes++, 5);
  const event = client.calls.find(call => call.event === "postgres_changes");
  assert.equal(event.filter.table, "gen_documents");
  assert.equal(event.filter.filter, "collection_path=eq.content/item/comments");
  event.callback();
  event.callback();
  await new Promise(resolve => setTimeout(resolve, 15));
  assert.equal(refreshes, 1);
  stop();
  assert.equal(client.calls.some(call => call.removed), true);
});

test("realtime subscription rejects invalid paths and unavailable clients", () => {
  assert.throws(() => subscribeCollectionRealtime({}, "channel", "content/item", () => {}), /unavailable/);
  assert.throws(() => subscribeCollectionRealtime(fakeRealtimeClient(), "channel", "content//comments", () => {}), /Invalid/);
  assert.throws(() => subscribeCollectionRealtime(fakeRealtimeClient(), "channel", "content/comments", () => {}), /Invalid/);
});

test("Supabase data adapter wires realtime changes into onSnapshot and cleans up", async () => {
  const source = await readFile(new URL("../supabase-adapter.js", import.meta.url), "utf8");
  assert.match(source, /subscribeCollectionRealtime/);
  assert.match(source, /export function onSnapshot/);
  assert.match(source, /visibilitychange/);
  assert.match(source, /stopRealtime\(\)/);
  assert.doesNotMatch(source, /clearTimeout\(s\)/);
});
