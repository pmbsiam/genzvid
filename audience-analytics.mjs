export function countUniqueAccountViewers(sessions) {
  if (!Array.isArray(sessions)) return 0;
  return new Set(sessions.map(session => String(session?.uid || "").trim()).filter(Boolean)).size;
}
