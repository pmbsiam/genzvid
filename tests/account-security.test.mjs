import test from "node:test";
import assert from "node:assert/strict";
import {
  normalizeEmail,
  isValidEmailOtp,
  listTotpFactors,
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
