export const TELEGRAM_DELETE_WINDOW_MS = 48 * 60 * 60 * 1000;

export function telegramMessageDisposition(createdAt, now = Date.now()) {
  const created = Date.parse(createdAt ?? "");
  const age = now - created;
  if (!Number.isFinite(created) || age < 0 || age >= TELEGRAM_DELETE_WINDOW_MS) return "retained";
  return "delete";
}

export function uniqueTelegramMessages(messages = []) {
  const unique = new Map();
  for (const item of messages) {
    const id = Number(item?.message_id);
    if (Number.isSafeInteger(id) && id > 0) unique.set(id, { ...item, message_id: id });
  }
  return [...unique.values()];
}

export function isPartialAccountDeletion(result) {
  return Number(result?.telegram_messages_retained ?? 0) > 0
    || result?.legacy_telegram_assets_possible === true;
}
