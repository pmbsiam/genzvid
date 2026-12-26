import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { CALL_RECONNECT_TIMEOUT_MS, shouldStartCallReconnectTimer, isCallConnectionRecovered } from "../call-session.js";

test("RTC reconnection timer starts only while the SDK is reconnecting", () => {
  assert.equal(shouldStartCallReconnectTimer("RECONNECTING"), true);
  assert.equal(shouldStartCallReconnectTimer("CONNECTED"), false);
  assert.equal(shouldStartCallReconnectTimer("DISCONNECTED"), false);
  assert.equal(CALL_RECONNECT_TIMEOUT_MS, 10_000);
});

test("RTC recovery clears the reconnect state only on a confirmed connection", () => {
  assert.equal(isCallConnectionRecovered("CONNECTED"), true);
  assert.equal(isCallConnectionRecovered("RECONNECTING"), false);
  assert.equal(isCallConnectionRecovered("DISCONNECTED"), false);
});

test("RTC workspace wires the tested recovery timer into SDK connection events", async () => {
  const source = await readFile(new URL("../rtc-workspace.js", import.meta.url), "utf8");
  assert.match(source, /connection-state-change/);
  assert.match(source, /shouldStartCallReconnectTimer/);
  assert.match(source, /isCallConnectionRecovered/);
  assert.match(source, /CALL_RECONNECT_TIMEOUT_MS/);
});
