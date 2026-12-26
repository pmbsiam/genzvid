import test from "node:test";
import assert from "node:assert/strict";
import { extractMentionHandles } from "../mention-core.mjs";

test("mention extraction normalizes and deduplicates valid channel handles", () => {
  assert.deepEqual(extractMentionHandles("Hello @PMB_SIAM, then @friend-1 and @pmb_siam"), ["pmb_siam", "friend-1"]);
});

test("mention extraction does not treat email addresses or short handles as mentions", () => {
  assert.deepEqual(extractMentionHandles("mail user@example.com, @ab, and text"), []);
});

test("mention extraction is bounded and ignores malformed handles", () => {
  assert.deepEqual(extractMentionHandles("@" + "a".repeat(41) + " @valid_1"), ["valid_1"]);
});
