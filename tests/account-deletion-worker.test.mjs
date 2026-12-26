import test from "node:test";
import assert from "node:assert/strict";
import { TELEGRAM_DELETE_WINDOW_MS, telegramMessageDisposition, uniqueTelegramMessages, isPartialAccountDeletion } from "../supabase/functions/genzvid-account-deletion-worker/core.mjs";

test("Telegram messages are deletable only inside the Bot API 48-hour window", () => {
  const now = Date.parse("2026-12-26T12:00:00Z");
  assert.equal(telegramMessageDisposition(new Date(now - 1000).toISOString(), now), "delete");
  assert.equal(telegramMessageDisposition(new Date(now - TELEGRAM_DELETE_WINDOW_MS).toISOString(), now), "retained");
  assert.equal(telegramMessageDisposition("not-a-date", now), "retained");
  assert.equal(telegramMessageDisposition(new Date(now + 1000).toISOString(), now), "retained");
});

test("Telegram message inventory deduplicates message IDs and rejects invalid IDs", () => {
  const rows = uniqueTelegramMessages([
    { message_id: 10, source: "single_upload" },
    { message_id: "10", source: "chunk_part" },
    { message_id: 11, source: "chunk_manifest" },
    { message_id: -1 },
    { message_id: "bad" },
  ]);
  assert.deepEqual(rows.map((row) => row.message_id), [10, 11]);
  assert.equal(rows[0].source, "chunk_part");
});

test("account deletion is partial when Telegram retention is reported", () => {
  assert.equal(isPartialAccountDeletion({ telegram_messages_retained: 0, legacy_telegram_assets_possible: false }), false);
  assert.equal(isPartialAccountDeletion({ telegram_messages_retained: 1, legacy_telegram_assets_possible: false }), true);
  assert.equal(isPartialAccountDeletion({ telegram_messages_retained: 0, legacy_telegram_assets_possible: true }), true);
});
