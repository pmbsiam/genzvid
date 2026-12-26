import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
};

function response(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: corsHeaders });
}

async function requireAal2IfEnrolled(client: ReturnType<typeof createClient>) {
  const [{ data: assurance, error: assuranceError }, { data: factors, error: factorError }] = await Promise.all([
    client.auth.mfa.getAuthenticatorAssuranceLevel(),
    client.auth.mfa.listFactors(),
  ]);
  if (assuranceError) throw assuranceError;
  if (factorError) throw factorError;
  const verified = (factors?.all ?? [...(factors?.totp ?? []), ...(factors?.phone ?? [])]).some((factor) => factor.status === "verified");
  if (verified && assurance?.currentLevel !== "aal2") {
    throw new Error("MFA_REQUIRED: verify a second factor before changing account status.");
  }
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return response({ error: "Method not allowed." }, 405);

  const authorization = request.headers.get("Authorization") ?? "";
  if (!authorization.startsWith("Bearer ")) return response({ error: "A signed-in session is required." }, 401);

  try {
    const userClient = createClient(supabaseUrl, anonKey, {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: authorization } },
    });
    const { data: userData, error: userError } = await userClient.auth.getUser();
    if (userError || !userData.user) return response({ error: "Your session is invalid or expired." }, 401);
    await requireAal2IfEnrolled(userClient);

    const body = await request.json().catch(() => ({}));
    const action = String(body?.action ?? "");
    const userId = userData.user.id;
    const now = new Date();

    if (action === "deactivate") {
      if (body?.confirmation !== "DEACTIVATE MY ACCOUNT") {
        return response({ error: "Type DEACTIVATE MY ACCOUNT to confirm." }, 400);
      }
      const { error } = await admin.from("genzvid_account_lifecycle").upsert({
        user_id: userId, status: "deactivated", requested_at: now.toISOString(),
        scheduled_deletion_at: null, updated_at: now.toISOString(),
      }, { onConflict: "user_id" });
      if (error) throw error;
      return response({ status: "deactivated", message: "Account access is deactivated. Sign out now; sign in again and choose Reactivate to restore access." });
    }

    if (action === "reactivate") {
      const { error } = await admin.from("genzvid_account_lifecycle").upsert({
        user_id: userId, status: "active", requested_at: null,
        scheduled_deletion_at: null, updated_at: now.toISOString(),
      }, { onConflict: "user_id" });
      if (error) throw error;
      return response({ status: "active", message: "Account access has been restored." });
    }

    if (action === "request_deletion") {
      if (body?.confirmation !== "DELETE MY ACCOUNT") {
        return response({ error: "Type DELETE MY ACCOUNT to confirm." }, 400);
      }
      const scheduled = new Date(now.getTime() + 30 * 24 * 60 * 60 * 1000);
      const { error } = await admin.from("genzvid_account_lifecycle").upsert({
        user_id: userId, status: "deletion_requested", requested_at: now.toISOString(),
        scheduled_deletion_at: scheduled.toISOString(), updated_at: now.toISOString(),
      }, { onConflict: "user_id" });
      if (error) throw error;
      return response({
        status: "deletion_requested",
        scheduled_deletion_at: scheduled.toISOString(),
        processing: "pending_worker",
        message: "Your deletion request is recorded with a 30-day grace period. Automated permanent data purging is not enabled yet; this request must not be treated as completed deletion.",
      });
    }

    if (action === "cancel_deletion") {
      const { data: existing, error: readError } = await admin.from("genzvid_account_lifecycle")
        .select("status,scheduled_deletion_at").eq("user_id", userId).maybeSingle();
      if (readError) throw readError;
      if (existing?.status !== "deletion_requested" || !existing.scheduled_deletion_at || new Date(existing.scheduled_deletion_at) <= now) {
        return response({ error: "There is no cancellable deletion request." }, 409);
      }
      const { error } = await admin.from("genzvid_account_lifecycle").upsert({
        user_id: userId, status: "active", requested_at: null,
        scheduled_deletion_at: null, updated_at: now.toISOString(),
      }, { onConflict: "user_id" });
      if (error) throw error;
      return response({ status: "active", message: "The deletion request has been cancelled." });
    }

    return response({ error: "Unsupported account lifecycle action." }, 400);
  } catch (error) {
    const message = error instanceof Error ? error.message : "Account lifecycle request failed.";
    const status = message.startsWith("MFA_REQUIRED:") ? 403 : 500;
    return response({ error: message.replace(/^MFA_REQUIRED:\s*/, "") }, status);
  }
});
