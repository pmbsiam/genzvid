import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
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

test("post editor, notification center and recipient-only RLS are connected", async () => {
  const app = await readFile(new URL("../spark-app.js", import.meta.url), "utf8");
  const formatter = await readFile(new URL("../post-formatting.mjs", import.meta.url), "utf8");
  const notifications = await readFile(new URL("../notification-center.js", import.meta.url), "utf8");
  const migration = await readFile(new URL("../supabase/migrations/20261226131500_user_mentions_notifications.sql", import.meta.url), "utf8");
  assert.match(app, /syncContentMentions/);
  assert.match(app, /genzvid_mentions/);
  assert.match(formatter, /post-mention/);
  assert.match(notifications, /"mention"/);
  assert.match(migration, /genzvid_mentions_recipient_read/);
  assert.match(migration, /genzvid_mentions_actor_insert/);
});
