import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { CALL_RECONNECT_TIMEOUT_MS, shouldStartCallReconnectTimer, isCallConnectionRecovered, GROUP_CALL_MAX_PARTICIPANTS, isGroupCallMode } from "../call-session.js";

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

test("group audio and video calls share the six-participant capacity contract", async () => {
  assert.equal(isGroupCallMode("group_audio"), true);
  assert.equal(isGroupCallMode("group_video"), true);
  assert.equal(isGroupCallMode("live_audio"), false);
  assert.equal(isGroupCallMode("live_video"), false);
  assert.equal(GROUP_CALL_MAX_PARTICIPANTS, 6);
  const source = await readFile(new URL("../rtc-workspace.js", import.meta.url), "utf8");
  assert.match(source, /Group voice call/);
  assert.match(source, /Group video call/);
  assert.match(source, /isGroupCallMode/);
  assert.match(source, /GROUP_CALL_MAX_PARTICIPANTS/);
});
