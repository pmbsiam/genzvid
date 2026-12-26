import test from "node:test";
import assert from "node:assert/strict";
import { buildRoomInviteUrl, createRoomInviteToken, isValidRoomInviteToken } from "../room-invites.mjs";

test("room invite token uses two UUIDs without separators", () => {
  const values = ["12345678-1234-1234-1234-123456789abc", "abcdefab-cdef-abcd-efab-cdefabcdefab"];
  const token = createRoomInviteToken(() => values.shift());
  assert.equal(token, "12345678123412341234123456789abcabcdefabcdefabcdefabcdefabcdefab");
  assert.equal(isValidRoomInviteToken(token), true);
});

test("room invite URL preserves token and encodes it in the inbox join route", () => {
  const url = buildRoomInviteUrl("https://genzvid.socializor.xyz", "a".repeat(64));
  assert.equal(url, "https://genzvid.socializor.xyz/inbox?join=" + "a".repeat(64));
});

test("room invite helpers reject malformed tokens and insecure origins", () => {
  assert.equal(isValidRoomInviteToken("../settings"), false);
  assert.throws(() => buildRoomInviteUrl("http://example.com", "a".repeat(64)), /secure origin/);
  assert.throws(() => buildRoomInviteUrl("https://example.com", "bad"), /Invalid/);
});
