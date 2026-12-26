export function createRoomInviteToken(randomUUID = () => crypto.randomUUID()) {
  const first = String(randomUUID()).replaceAll("-", "");
  const second = String(randomUUID()).replaceAll("-", "");
  const token = first + second;
  if (!/^[a-f0-9]{64}$/i.test(token)) throw new Error("A secure invite token could not be generated.");
  return token;
}

export function isValidRoomInviteToken(value) {
  return typeof value === "string" && /^[a-zA-Z0-9_-]{32,128}$/.test(value);
}

export function buildRoomInviteUrl(origin, token) {
  if (!isValidRoomInviteToken(token)) throw new Error("Invalid room invite token.");
  const base = new URL(origin);
  if (base.protocol !== "https:" && base.hostname !== "localhost") throw new Error("Room invite links require a secure origin.");
  return new URL("/inbox?join=" + encodeURIComponent(token), base).href;
}
