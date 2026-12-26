import test from "node:test";
import assert from "node:assert/strict";
import {
  normalizeEmail,
  isValidEmailOtp,
  listTotpFactors,
  verifyTotpEnrollment,
} from "../account-security.js";

test("normalizes email input without changing the local part", () => {
  assert.equal(normalizeEmail("  User.Name+tag@Example.COM "), "user.name+tag@example.com");
});

test("accepts exactly six numeric OTP digits", () => {
  assert.equal(isValidEmailOtp("123456"), true);
  assert.equal(isValidEmailOtp(" 123456 "), true);
  assert.equal(isValidEmailOtp("12345"), false);
  assert.equal(isValidEmailOtp("1234567"), false);
  assert.equal(isValidEmailOtp("12a456"), false);
  assert.equal(isValidEmailOtp(""), false);
});

test("lists only TOTP factors from Supabase factor data", () => {
  const factors = [
    { id: "a", factor_type: "totp", status: "verified" },
    { id: "b", factor_type: "phone", status: "verified" },
    { id: "c", factor_type: "totp", status: "unverified" },
  ];
  assert.deepEqual(listTotpFactors({ all: factors }), [factors[0], factors[2]]);
  assert.deepEqual(listTotpFactors({ all: [] }), []);
  assert.deepEqual(listTotpFactors(null), []);
});

test("verifies TOTP with a fresh Supabase challenge", async () => {
  const calls = [];
  const client = { auth: { mfa: {
    challenge: async (args) => { calls.push(["challenge", args]); return { data: { id: "challenge-1" }, error: null }; },
    verify: async (args) => { calls.push(["verify", args]); return { data: { access_token: "test" }, error: null }; },
  } } };
  const result = await verifyTotpEnrollment(client, "factor-1", "123456");
  assert.deepEqual(result, { access_token: "test" });
  assert.deepEqual(calls, [
    ["challenge", { factorId: "factor-1" }],
    ["verify", { factorId: "factor-1", challengeId: "challenge-1", code: "123456" }],
  ]);
});

test("rejects malformed authenticator codes before calling Supabase", async () => {
  let called = false;
  const client = { auth: { mfa: { challenge: async () => { called = true; } } } };
  await assert.rejects(() => verifyTotpEnrollment(client, "factor-1", "12345"), /six-digit/);
  assert.equal(called, false);
});
