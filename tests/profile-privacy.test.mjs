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

function profileClient({ existing = null, birthday = null, relationship = null } = {}) {
  const calls = [];
  return {
    calls,
    from: (table) => ({
      select: (columns) => ({
        eq: (column, value) => ({
          maybeSingle: async () => {
            calls.push({ kind: "select", table, columns, column, value });
            return { data: table === "genzvid_profile_birthdays" ? birthday : relationship, error: null };
          },
        }),
      }),
      update: (row) => ({
        eq: (column, value) => ({
          select: (columns) => ({
            maybeSingle: async () => {
              calls.push({ kind: "update", table, row, column, value, columns });
              return { data: existing, error: null };
            },
          }),
        }),
      }),
      insert: (row) => ({
        select: (columns) => ({
          single: async () => {
            calls.push({ kind: "insert", table, row, columns });
            return { data: { birth_month: row.birth_month, birth_day: row.birth_day, relationship_status: row.relationship_status, visibility: row.visibility }, error: null };
          },
        }),
      }),
    }),
  };
}

test("updates existing birthday without changing or selecting owner_uid", async () => {
  const client = profileClient({ existing: { birth_month: 2, birth_day: 29, visibility: "private" } });
  const api = createProfilePrivacyApi(client);
  const result = await api.saveBirthday({ channelId: "channel-1", ownerUid: "user-1", month: "2", day: "29", visibility: "private" });
  assert.deepEqual(result, { birth_month: 2, birth_day: 29, visibility: "private" });
  assert.equal(client.calls.length, 1);
  assert.equal(client.calls[0].kind, "update");
  assert.equal(client.calls[0].table, "genzvid_profile_birthdays");
  assert.equal("owner_uid" in client.calls[0].row, false);
  assert.equal(client.calls[0].columns, "birth_month,birth_day,visibility");
});

test("inserts birthday with owner identity when no row exists", async () => {
  const client = profileClient();
  const api = createProfilePrivacyApi(client);
  await api.saveBirthday({ channelId: "channel-1", ownerUid: "user-1", month: 2, day: 29, visibility: "private" });
  assert.deepEqual(client.calls.map((call) => call.kind), ["update", "insert"]);
  assert.equal(client.calls[1].row.owner_uid, "user-1");
  await assert.rejects(() => api.saveBirthday({ channelId: "channel-1", ownerUid: "user-1", month: 2, day: 30, visibility: "private" }), /valid birthday/);
  await assert.rejects(() => api.saveBirthday({ channelId: "channel-1", ownerUid: "user-1", month: 2, day: 2, visibility: "public" }), /valid birthday visibility/);
});

test("updates and inserts only supported relationship statuses and visibility", async () => {
  const client = profileClient({ existing: { relationship_status: "in_relationship", visibility: "channel_viewers" } });
  const api = createProfilePrivacyApi(client);
  const result = await api.saveRelationship({ channelId: "channel-1", ownerUid: "user-1", relationshipStatus: "in_relationship", visibility: "channel_viewers" });
  assert.deepEqual(result, { relationship_status: "in_relationship", visibility: "channel_viewers" });
  assert.equal(client.calls[0].table, "genzvid_profile_relationships");
  assert.equal("owner_uid" in client.calls[0].row, false);
  assert.equal(PROFILE_RELATIONSHIPS.some(([value]) => value === "married"), true);
  await assert.rejects(() => api.saveRelationship({ channelId: "channel-1", ownerUid: "user-1", relationshipStatus: "unknown", visibility: "private" }), /valid relationship status/);
  await assert.rejects(() => api.saveRelationship({ channelId: "channel-1", ownerUid: "user-1", relationshipStatus: "single", visibility: "public" }), /valid relationship visibility/);
});

test("loads saved birthday and relationship privacy without selecting owner identity", async () => {
  const client = profileClient({
    birthday: { birth_month: 7, birth_day: 12, visibility: "private" },
    relationship: { relationship_status: "married", visibility: "channel_viewers" },
  });
  const api = createProfilePrivacyApi(client);
  const result = await api.load("channel-1");
  assert.deepEqual(result, {
    birthday: { birth_month: 7, birth_day: 12, visibility: "private" },
    relationship: { relationship_status: "married", visibility: "channel_viewers" },
  });
  assert.equal(client.calls.length, 2);
  assert.equal(client.calls.every(call => call.kind === "select" && call.column === "channel_id" && call.value === "channel-1"), true);
  assert.equal(client.calls.some(call => call.columns.includes("owner_uid")), false);
  await assert.rejects(() => api.load(""), /Choose a channel/);
});
