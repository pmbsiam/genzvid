import test from "node:test";
import assert from "node:assert/strict";
import { validBirthday, PROFILE_RELATIONSHIPS, createProfilePrivacyApi } from "../profile-privacy.js";

test("validates month/day pairs including leap day", () => {
  assert.equal(validBirthday(2, 29), true);
  assert.equal(validBirthday(2, 30), false);
  assert.equal(validBirthday(4, 31), false);
  assert.equal(validBirthday(12, 31), true);
  assert.equal(validBirthday(0, 1), false);
  assert.equal(validBirthday("2", "29"), true);
});

test("saves birthday with owner identity and restricted visibility values", async () => {
  let request;
  const client = { from: (table) => ({
    upsert: (row, options) => {
      request = { table, row, options };
      return { select: () => ({ single: async () => ({ data: { birth_month: row.birth_month, birth_day: row.birth_day, visibility: row.visibility }, error: null }) }) };
    },
  }) };
  const api = createProfilePrivacyApi(client);
  const result = await api.saveBirthday({ channelId: "channel-1", ownerUid: "user-1", month: "2", day: "29", visibility: "private" });
  assert.deepEqual(result, { birth_month: 2, birth_day: 29, visibility: "private" });
  assert.equal(request.table, "genzvid_profile_birthdays");
  assert.equal(request.row.owner_uid, "user-1");
  assert.deepEqual(request.options, { onConflict: "channel_id" });
  await assert.rejects(() => api.saveBirthday({ channelId: "channel-1", ownerUid: "user-1", month: 2, day: 30, visibility: "private" }), /valid birthday/);
  await assert.rejects(() => api.saveBirthday({ channelId: "channel-1", ownerUid: "user-1", month: 2, day: 2, visibility: "public" }), /valid birthday visibility/);
});

test("saves only supported relationship statuses and visibility", async () => {
  let request;
  const client = { from: (table) => ({
    upsert: (row, options) => {
      request = { table, row, options };
      return { select: () => ({ single: async () => ({ data: { relationship_status: row.relationship_status, visibility: row.visibility }, error: null }) }) };
    },
  }) };
  const api = createProfilePrivacyApi(client);
  const result = await api.saveRelationship({ channelId: "channel-1", ownerUid: "user-1", relationshipStatus: "in_relationship", visibility: "channel_viewers" });
  assert.deepEqual(result, { relationship_status: "in_relationship", visibility: "channel_viewers" });
  assert.equal(request.table, "genzvid_profile_relationships");
  assert.equal(request.row.owner_uid, "user-1");
  assert.equal(PROFILE_RELATIONSHIPS.some(([value]) => value === "married"), true);
  await assert.rejects(() => api.saveRelationship({ channelId: "channel-1", ownerUid: "user-1", relationshipStatus: "unknown", visibility: "private" }), /valid relationship status/);
  await assert.rejects(() => api.saveRelationship({ channelId: "channel-1", ownerUid: "user-1", relationshipStatus: "single", visibility: "public" }), /valid relationship visibility/);
});
