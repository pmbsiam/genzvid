import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const telegramToken = Deno.env.get("TELEGRAM_BOT_TOKEN") || "";
const telegramChannel = Deno.env.get("TELEGRAM_CHANNEL_ID") || "-1004435555251";
const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
const TELEGRAM_DELETE_WINDOW_MS = 48 * 60 * 60 * 1000;

type TelegramMessage = { message_id: number; created_at: string; source: string; file_id: string };
type CleanupResult = {
  storage_objects_deleted: number;
  telegram_messages_deleted: number;
  telegram_messages_retained: number;
  telegram_assets_revoked: number;
  documents_deleted: number;
  legacy_telegram_assets_possible: boolean;
};

function json(body: unknown, status = 200) {
  return Response.json(body, { status, headers: { "Cache-Control": "no-store" } });
}

async function verifyWorker(request: Request) {
  const authorization = request.headers.get("Authorization") || "";
  if (!/^Bearer [A-Za-z0-9_-]{40,100}$/.test(authorization)) return false;
  const { data, error } = await admin.rpc("genzvid_verify_deletion_worker_token", {
    p_token: authorization.slice(7),
  });
  return !error && data === true;
}

async function callTelegramDelete(messageId: number) {
  if (!telegramToken) return false;
  const response = await fetch(`https://api.telegram.org/bot${telegramToken}/deleteMessage`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ chat_id: telegramChannel, message_id: messageId }),
  });
  const body = await response.json().catch(() => ({}));
  return response.ok && body?.ok === true;
}

async function revokeAndCleanTelegram(userId: string, result: CleanupResult) {
  const { data: revoked, error: revokeError } = await admin.rpc("genzvid_deletion_revoke_telegram_assets", {
    p_user_id: userId,
  });
  if (revokeError) throw revokeError;
  result.telegram_assets_revoked = Number(revoked || 0);

  const { data: messages, error: listError } = await admin.rpc("genzvid_deletion_list_telegram_messages", {
    p_user_id: userId,
  });
  if (listError) throw listError;

  const unique = new Map<number, TelegramMessage>();
  for (const item of (messages || []) as TelegramMessage[]) {
    if (Number.isSafeInteger(Number(item.message_id)) && Number(item.message_id) > 0) {
      unique.set(Number(item.message_id), item);
    }
  }

  for (const [messageId, item] of unique) {
    const created = Date.parse(item.created_at || "");
    const age = Date.now() - created;
    if (!Number.isFinite(created) || age >= TELEGRAM_DELETE_WINDOW_MS || age < 0) {
      result.telegram_messages_retained++;
      continue;
    }
    if (await callTelegramDelete(messageId)) {
      result.telegram_messages_deleted++;
    } else {
      result.telegram_messages_retained++;
    }
  }
}

async function removeOwnedStorage(userId: string) {
  let removed = 0;
  for (let page = 0; page < 100; page++) {
    const { data, error } = await admin.rpc("genzvid_deletion_list_storage_objects", {
      p_user_id: userId,
      p_after_id: null,
      p_limit: 500,
    });
    if (error) throw error;
    const objects = (data || []) as Array<{ object_id: string; bucket_id: string; name: string }>;
    if (!objects.length) return removed;

    const buckets = new Map<string, string[]>();
    for (const object of objects) {
      if (!object.bucket_id || !object.name) throw new Error("Storage returned an invalid object path.");
      const paths = buckets.get(object.bucket_id) || [];
      paths.push(object.name);
      buckets.set(object.bucket_id, paths);
    }
    for (const [bucket, paths] of buckets) {
      const { error: removeError } = await admin.storage.from(bucket).remove(paths);
      if (removeError) throw new Error(`Storage cleanup failed for bucket ${bucket}: ${removeError.message}`);
      removed += paths.length;
    }
  }
  throw new Error("Storage cleanup exceeded the bounded 50,000-object safety limit.");
}

async function processUser(userId: string): Promise<{ state: "completed" | "completed_partial"; result: CleanupResult }> {
  const result: CleanupResult = {
    storage_objects_deleted: 0,
    telegram_messages_deleted: 0,
    telegram_messages_retained: 0,
    telegram_assets_revoked: 0,
    documents_deleted: 0,
    legacy_telegram_assets_possible: false,
  };

  await revokeAndCleanTelegram(userId, result);
  result.storage_objects_deleted = await removeOwnedStorage(userId);

  const { data: documentsDeleted, error: documentsError } = await admin.rpc("genzvid_delete_user_documents", {
    p_user_id: userId,
  });
  if (documentsError) throw documentsError;
  result.documents_deleted = Number(documentsDeleted || 0);

  const { count: ownedChannels, error: channelError } = await admin
    .from("gen_documents")
    .select("path", { count: "exact", head: true })
    .eq("collection_path", "channels")
    .eq("data->>owner_uid", userId);
  if (channelError) throw channelError;
  result.legacy_telegram_assets_possible = Number(ownedChannels || 0) > 0;

  const { error: deleteError } = await admin.auth.admin.deleteUser(userId, false);
  if (deleteError) throw deleteError;

  const partial = result.telegram_messages_retained > 0 || result.legacy_telegram_assets_possible;
  return { state: partial ? "completed_partial" : "completed", result };
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response(null, { status: 204 });
  if (request.method !== "POST") return json({ error: "POST required" }, 405);
  try {
    if (!await verifyWorker(request)) return json({ error: "Unauthorized worker invocation" }, 401);

    const { data: jobs, error: claimError } = await admin.rpc("genzvid_claim_account_deletions", { p_limit: 5 });
    if (claimError) throw claimError;
    const outcomes = [];
    for (const job of (jobs || []) as Array<{ user_id: string; attempts: number }>) {
      try {
        const completed = await processUser(job.user_id);
        const { error } = await admin.rpc("genzvid_set_account_deletion_state", {
          p_user_id: job.user_id,
          p_state: completed.state,
          p_error: null,
          p_result: completed.result,
        });
        if (error) throw error;
        outcomes.push({ user_id: job.user_id, state: completed.state, ...completed.result });
      } catch (error) {
        const message = error instanceof Error ? error.message : "Account cleanup failed.";
        await admin.rpc("genzvid_set_account_deletion_state", {
          p_user_id: job.user_id,
          p_state: "retry",
          p_error: message,
          p_result: {},
        });
        outcomes.push({ user_id: job.user_id, state: "retry", error: message });
      }
    }
    return json({ processed: outcomes.length, outcomes });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Worker failed.";
    return json({ error: message }, 500);
  }
});
