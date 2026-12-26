import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { signOutLocalSession, signOutOtherSessions } from "../session-management.mjs";

test("multi-device session management revokes other refresh sessions but preserves this device", async () => {
  const calls = [];
  const auth = { signOut: async options => { calls.push(options); return { error: null }; } };
  assert.equal(await signOutOtherSessions(auth), true);
  assert.equal(await signOutLocalSession(auth), true);
  assert.deepEqual(calls, [{ scope: "others" }, { scope: "local" }]);
});

test("session management surfaces provider errors and missing auth", async () => {
  await assert.rejects(() => signOutOtherSessions(null), /unavailable/);
  await assert.rejects(() => signOutOtherSessions({ signOut: async () => ({ error: new Error("revocation failed") }) }), /revocation failed/);
});

test("account settings exposes sign-out-other-devices and local sign-out actions", async () => {
  const source = await readFile(new URL("../settings-center.js", import.meta.url), "utf8");
  assert.match(source, /signOutOtherSessions/);
  assert.match(source, /signOutLocalSession/);
  assert.match(source, /Other refresh sessions revoked/);
});
