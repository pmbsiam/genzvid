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
import { webcrypto } from "node:crypto";
import { normalizeRecoveryCode, hashRecoveryCode, createRecoveryCodes, ensureAal2, saveRecoveryCodes, consumeRecoveryCode } from "../account-hardening.js";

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

test("generates ten unique high-entropy recovery codes and hashes", async () => {
  const result = await createRecoveryCodes(webcrypto);
  assert.equal(result.codes.length, 10);
  assert.equal(result.hashes.length, 10);
  assert.equal(new Set(result.codes).size, 10);
  assert.equal(new Set(result.hashes).size, 10);
  for (const code of result.codes) assert.match(code, /^[0-9A-F]{4}(?:-[0-9A-F]{4}){7}$/);
  for (const hash of result.hashes) assert.match(hash, /^[0-9a-f]{64}$/);
});

test("normalizes and hashes recovery codes consistently", async () => {
  const a = await hashRecoveryCode("ABCD-EF01-2345-6789-ABCD-EF01-2345-6789", webcrypto);
  const b = await hashRecoveryCode("abcd ef01 2345 6789 abcd ef01 2345 6789", webcrypto);
  assert.equal(normalizeRecoveryCode("abcd-ef01"), "ABCDEF01");
  assert.equal(a, b);
  await assert.rejects(() => hashRecoveryCode("too-short", webcrypto), /valid 32-character/);
});

test("requires a fresh TOTP challenge and refreshes the session to AAL2", async () => {
  const calls = [];
  let assuranceCalls = 0;
  const client = { auth: {
    mfa: {
      getAuthenticatorAssuranceLevel: async () => {
        assuranceCalls++;
        return { data: assuranceCalls === 1 ? { currentLevel: "aal1", nextLevel: "aal2" } : { currentLevel: "aal2", nextLevel: "aal2" }, error: null };
      },
      listFactors: async () => ({ data: { totp: [{ id: "factor-1", status: "verified" }] }, error: null }),
      challenge: async (args) => { calls.push(["challenge", args]); return { data: { id: "challenge-1" }, error: null }; },
      verify: async (args) => { calls.push(["verify", args]); return { data: {}, error: null }; },
    },
    refreshSession: async () => { calls.push(["refresh"]); return { error: null }; },
  } };
  const result = await ensureAal2(client, { code: "123456" });
  assert.equal(result.currentLevel, "aal2");
  assert.deepEqual(calls, [
    ["challenge", { factorId: "factor-1" }],
    ["verify", { factorId: "factor-1", challengeId: "challenge-1", code: "123456" }],
    ["refresh"],
  ]);
});

test("does not claim AAL2 when the current session is only AAL1", async () => {
  const client = { auth: { mfa: {
    getAuthenticatorAssuranceLevel: async () => ({ data: { currentLevel: "aal1", nextLevel: "aal2" }, error: null }),
    listFactors: async () => ({ data: { totp: [{ id: "factor-1", status: "verified" }] }, error: null }),
  } } };
  await assert.rejects(() => ensureAal2(client), (error) => error.code === "MFA_CHALLENGE_REQUIRED");
});

test("saves only ten hashed recovery codes through the protected RPC", async () => {
  const codes = (await createRecoveryCodes(webcrypto)).codes;
  let request;
  const client = { rpc: async (name, args) => { request = { name, args }; return { data: 10, error: null }; } };
  assert.equal(await saveRecoveryCodes(client, codes), 10);
  assert.equal(request.name, "genzvid_replace_recovery_codes");
  assert.equal(request.args.p_hashes.length, 10);
  assert.ok(request.args.p_hashes.every((hash) => /^[0-9a-f]{64}$/.test(hash)));
  assert.equal(request.args.p_hashes.includes(codes[0]), false);
});

test("consumes a recovery code by its hash, never by plaintext", async () => {
  let request;
  const client = { rpc: async (name, args) => { request = { name, args }; return { data: true, error: null }; } };
  assert.equal(await consumeRecoveryCode(client, "ABCD-EF01-2345-6789-ABCD-EF01-2345-6789"), true);
  assert.equal(request.name, "genzvid_consume_recovery_code");
  assert.match(request.args.p_code_hash, /^[0-9a-f]{64}$/);
});
