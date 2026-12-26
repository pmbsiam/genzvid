import test from "node:test";
import assert from "node:assert/strict";
import {
  normalizeEmail,
  isValidEmailOtp,
  listTotpFactors,
  verifyTotpEnrollment,
  sendEmailOtp,
  verifyEmailOtp,
} from "../account-security.js";

test("normalizes email input without changing the local part", () => {
  assert.equal(normalizeEmail("  User.Name+tag@Example.COM "), "User.Name+tag@example.com");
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

test("sends email OTP without silently creating an account", async () => {
  let request;
  const client = { auth: { signInWithOtp: async (args) => { request = args; return { error: null }; } } };
  await sendEmailOtp(client, " Person@Example.com ");
  assert.deepEqual(request, { email: "Person@example.com", options: { shouldCreateUser: false } });
});

test("verifies email OTP with the email token type", async () => {
  let request;
  const client = { auth: { verifyOtp: async (args) => { request = args; return { data: { user: { id: "user-1" } }, error: null }; } } };
  const result = await verifyEmailOtp(client, " Person@Example.com ", "654321");
  assert.deepEqual(request, { email: "Person@example.com", token: "654321", type: "email" });
  assert.equal(result.user.id, "user-1");
});

test("does not send or verify email OTP with invalid inputs", async () => {
  let called = false;
  const client = { auth: {
    signInWithOtp: async () => { called = true; return { error: null }; },
    verifyOtp: async () => { called = true; return { data: {}, error: null }; },
  } };
  await assert.rejects(() => sendEmailOtp(client, "not-an-email"), /valid email/);
  await assert.rejects(() => verifyEmailOtp(client, "person@example.com", "12345"), /six-digit/);
  assert.equal(called, false);
});

test("supports the Supabase signup OTP token type", async () => {
  let request;
  const client = { auth: { verifyOtp: async (args) => { request = args; return { data: { user: { id: "new-user" } }, error: null }; } } };
  const result = await verifyEmailOtp(client, "new@example.com", "112233", "signup");
  assert.equal(request.type, "signup");
  assert.equal(result.user.id, "new-user");
});
