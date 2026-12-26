export function normalizeCloseFriendHandle(value) {
  const handle = String(value ?? "").trim().toLowerCase().replace(/^@/, "");
  return /^[a-z0-9_-]{3,40}$/.test(handle) ? handle : "";
}

export function canAddCloseFriend(ownerChannel, friendChannel, followsFriend, friendFollowsOwner) {
  return Boolean(ownerChannel && friendChannel && ownerChannel !== friendChannel && followsFriend && friendFollowsOwner);
}

export function isCloseFriendsTextOnly(content = {}) {
  if (content.visibility !== "close_friends") return true;
  const gallery = Array.isArray(content.media_gallery) ? content.media_gallery : [];
  return !String(content.media_url || "").trim() &&
    !String(content.thumbnail || "").trim() &&
    gallery.length === 0;
}
