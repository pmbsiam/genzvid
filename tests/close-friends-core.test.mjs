import test from "node:test";
import assert from "node:assert/strict";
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
