export const MODERATION_STATUSES = Object.freeze(["pending", "reviewing", "resolved", "dismissed"]);

export function isVerifiedModerationAdmin(user, allowedEmails = []) {
  if (!user?.emailVerified || typeof user.email !== "string") return false;
  const email = user.email.trim().toLowerCase();
  const googleProvider = Array.isArray(user.providerData) && user.providerData.some(item => item?.providerId === "google.com");
  return Boolean(email && googleProvider && allowedEmails.some(value => String(value).trim().toLowerCase() === email));
}

export function normalizeModeratorNote(value) {
  return String(value ?? "").trim().slice(0, 2000);
}
