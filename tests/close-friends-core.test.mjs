import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { canAddCloseFriend, isCloseFriendsTextOnly, normalizeCloseFriendHandle } from "../close-friends-core.mjs";

test("close-friend handles normalize safely", () => {
  assert.equal(normalizeCloseFriendHandle(" @PMB_SIAM "), "pmb_siam");
  assert.equal(normalizeCloseFriendHandle("bad handle"), "");
  assert.equal(normalizeCloseFriendHandle("x"), "");
});

test("only mutual follows can be added and self-add is rejected", () => {
  assert.equal(canAddCloseFriend("owner", "friend", true, true), true);
  assert.equal(canAddCloseFriend("owner", "friend", true, false), false);
  assert.equal(canAddCloseFriend("owner", "owner", true, true), false);
  assert.equal(canAddCloseFriend("", "friend", true, true), false);
});

test("close-friends visibility cannot expose media or thumbnails", () => {
  assert.equal(isCloseFriendsTextOnly({ visibility: "close_friends", description: "Hello" }), true);
  assert.equal(isCloseFriendsTextOnly({ visibility: "close_friends", media_url: "https://cdn.example/photo.jpg" }), false);
  assert.equal(isCloseFriendsTextOnly({ visibility: "close_friends", thumbnail: "https://cdn.example/thumb.jpg" }), false);
  assert.equal(isCloseFriendsTextOnly({ visibility: "close_friends", media_gallery: ["https://cdn.example/photo.jpg"] }), false);
  assert.equal(isCloseFriendsTextOnly({ visibility: "public", media_url: "https://cdn.example/photo.jpg" }), true);
});

test("close-friends manager and composer are wired to owner-only text audience", async () => {
  const app = await readFile(new URL("../spark-app.js", import.meta.url), "utf8");
  const composer = await readFile(new URL("../create-studio.js", import.meta.url), "utf8");
  const migration = await readFile(new URL("../supabase/migrations/20261226130000_close_friends_audience.sql", import.meta.url), "utf8");
  const mediaGuard = await readFile(new URL("../supabase/migrations/20261226130500_close_friends_text_only_guard.sql", import.meta.url), "utf8");
  assert.match(app, /manageCloseFriends/);
  assert.match(app, /genzvid_close_friends/);
  assert.match(composer, /close_friends/);
  assert.match(migration, /gen_private\.close_friend/);
  assert.match(migration, /gen_private\.owns\(owner_channel_id\)/);
  assert.match(mediaGuard, /media_gallery/);
});
