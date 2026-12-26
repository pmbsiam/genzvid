import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { getVerifiedMfaFactors, startMfaChallenge, verifyMfaLogin, enrollRecoveryAuthenticator, toAuthenticatorQrImageSource } from "../mfa-login-gate.js";

test("only verified TOTP and phone factors are selectable", () => {
  const factors = getVerifiedMfaFactors({
    totp: [{ id: "totp-1", status: "verified", factor_type: "totp" }, { id: "totp-pending", status: "unverified", factor_type: "totp" }],
    phone: [{ id: "phone-1", status: "verified", factor_type: "phone" }],
  });
  assert.deepEqual(factors.map((factor) => factor.id), ["totp-1", "phone-1"]);
});

test("starts MFA challenges only for a selected factor", async () => {
  let request;
  const client = { auth: { mfa: { challenge: async (args) => { request = args; return { data: { id: "challenge-1" }, error: null }; } } } };
  assert.equal(await startMfaChallenge(client, "factor-1"), "challenge-1");
  assert.deepEqual(request, { factorId: "factor-1" });
  await assert.rejects(() => startMfaChallenge(client, ""), /Choose a verified/);
});

test("verifies login factor, refreshes session, and confirms AAL2", async () => {
  const calls = [];
  const client = { auth: {
    mfa: {
      verify: async (args) => { calls.push(["verify", args]); return { error: null }; },
      getAuthenticatorAssuranceLevel: async () => ({ data: { currentLevel: "aal2", nextLevel: "aal2" }, error: null }),
    },
    refreshSession: async () => { calls.push(["refresh"]); return { error: null }; },
  } };
  const result = await verifyMfaLogin(client, { factorId: "factor-1", challengeId: "challenge-1", code: "123456" });
  assert.equal(result.currentLevel, "aal2");
  assert.deepEqual(calls, [
    ["verify", { factorId: "factor-1", challengeId: "challenge-1", code: "123456" }],
    ["refresh"],
  ]);
});

test("does not accept malformed MFA codes or an AAL1 result", async () => {
  let called = false;
  const client = { auth: { mfa: {
    verify: async () => { called = true; return { error: null }; },
    getAuthenticatorAssuranceLevel: async () => ({ data: { currentLevel: "aal1" }, error: null }),
  }, refreshSession: async () => ({ error: null }) } };
  await assert.rejects(() => verifyMfaLogin(client, { factorId: "factor-1", challengeId: "challenge-1", code: "12345" }), /six-digit/);
  assert.equal(called, false);
  await assert.rejects(() => verifyMfaLogin(client, { factorId: "factor-1", challengeId: "challenge-1", code: "123456" }), /has not reached AAL2/);
});

test("starts a replacement TOTP enrollment after recovery", async () => {
  let request;
  const client = { auth: { mfa: {
    enroll: async (args) => {
      request = args;
      return { data: { id: "new-factor", totp: { secret: "ABCD1234", qr_code: "<svg></svg>" } }, error: null };
    },
  } } };
  const factor = await enrollRecoveryAuthenticator(client);
  assert.deepEqual(request, { factorType: "totp", friendlyName: "GEN Z VID recovery authenticator" });
  assert.equal(factor.id, "new-factor");
  assert.equal(factor.status, "unverified");
  assert.equal(factor.secret, "ABCD1234");
  assert.equal(factor.qrCode, "<svg></svg>");
});

test("rejects incomplete replacement authenticator setup", async () => {
  const client = { auth: { mfa: { enroll: async () => ({ data: { id: "new-factor", totp: {} }, error: null }) } } };
  await assert.rejects(() => enrollRecoveryAuthenticator(client), /setup details/);
});

test("recovery setup mode is explicitly initialized before the UI flow uses it", () => {
  const source = readFileSync(new URL("../mfa-login-gate.js", import.meta.url), "utf8");
  assert.match(source, /let recoverySetup = false;/);
});

test("authenticator QR source accepts image data and encodes SVG safely", () => {
  const dataUrl = "data:image/png;base64,AA==";
  assert.equal(toAuthenticatorQrImageSource(dataUrl), dataUrl);
  const svg = "<svg viewBox=\"0 0 1 1\"><path d=\"M0 0\"/></svg>";
  assert.equal(
    toAuthenticatorQrImageSource(svg),
    "data:image/svg+xml;charset=utf-8," + encodeURIComponent(svg),
  );
  assert.equal(toAuthenticatorQrImageSource("javascript:alert(1)"), "");
  assert.equal(toAuthenticatorQrImageSource(""), "");
});
