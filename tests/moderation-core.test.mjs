import test from "node:test";
import assert from "node:assert/strict";
import { isVerifiedModerationAdmin, MODERATION_STATUSES, normalizeModeratorNote } from "../moderation-core.mjs";

const admins = ["moderator@example.test"];

test("moderation dashboard guard requires verified Google sign-in and allowlisted email", () => {
  assert.equal(isVerifiedModerationAdmin({ emailVerified: true, email: "MODERATOR@example.test", providerData: [{ providerId: "google.com" }] }, admins), true);
  assert.equal(isVerifiedModerationAdmin({ emailVerified: false, email: "moderator@example.test", providerData: [{ providerId: "google.com" }] }, admins), false);
  assert.equal(isVerifiedModerationAdmin({ emailVerified: true, email: "moderator@example.test", providerData: [{ providerId: "password" }] }, admins), false);
  assert.equal(isVerifiedModerationAdmin({ emailVerified: true, email: "other@example.test", providerData: [{ providerId: "google.com" }] }, admins), false);
});

test("moderation review exposes only supported workflow states", () => {
  assert.deepEqual(MODERATION_STATUSES, ["pending", "reviewing", "resolved", "dismissed"]);
});

test("moderator notes are trimmed and bounded", () => {
  assert.equal(normalizeModeratorNote("  reviewed  "), "reviewed");
  assert.equal(normalizeModeratorNote("x".repeat(2500)).length, 2000);
});
