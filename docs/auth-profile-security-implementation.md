# Authentication, profile privacy and account lifecycle

## MFA login enforcement

- The application checks Supabase Auth's current and next Authenticator Assurance Level during authenticated startup.
- When a verified MFA factor is enrolled and the session is AAL1, the app displays a blocking second-factor screen. Verified TOTP and phone factors are selectable.
- The gate creates a fresh challenge, verifies the six-digit code, refreshes the session, and proceeds only after Supabase reports AAL2.
- Database enforcement is not UI-only: a restrictive policy named `genzvid_mfa_optin_guard` is installed on all 48 of the 49 public RLS-enabled tables and on `storage.objects`. The app's `gen_private.gen_commit` SECURITY DEFINER write path also checks both MFA assurance and account status before writing, so it cannot bypass table RLS. Only the recovery-code control table is exempt from the general guard so a one-time recovery code can be consumed; the account-lifecycle table remains MFA-guarded but is exempt from the deactivation block so the owner can reactivate.
- The `gen_private.mfa_ok()` predicate allows AAL1 only when the account has no verified MFA factor; enrolled-factor sessions must be AAL2.
- The `gen_private.account_active()` predicate blocks authenticated data access for deactivated accounts.

## Recovery codes

- Ten random 128-bit codes are generated using Web Crypto.
- Only SHA-256 hashes are stored in `public.genzvid_recovery_codes`.
- Replacing a code set requires AAL2 and is atomic through `genzvid_replace_recovery_codes`.
- `genzvid_consume_recovery_code` is a SECURITY INVOKER public wrapper around a private SECURITY DEFINER function and atomically consumes a matching code once; replay attempts return false.
- A custom recovery code does not mint a Supabase AAL2 session. The sign-in gate consumes it once, enrolls a replacement TOTP factor, and requires the user to scan the QR/manual key and verify the new authenticator before continuing.
- The app UI warns users to store codes securely and shows plaintext only immediately after generation.

## Profile privacy

- Birthday (month/day only) and relationship status are stored separately from public profile documents.
- Visibility is private by default; channel-viewer visibility is explicit.
- Column grants hide `owner_uid` from public profile reads and prevent client-side ownership changes.
- RLS limits writes to the channel owner and applies MFA assurance for accounts with a verified factor.

## Account lifecycle

- The Edge Function `genzvid-account-lifecycle` is deployed with JWT verification enabled.
- Deactivation and reactivation require a signed-in user; if MFA is enrolled, the request must be AAL2.
- Deactivation blocks authenticated access through `gen_private.account_active()` guards. The owner can sign in again and reactivate.
- A deletion request is recorded with a 30-day grace period and can be cancelled during that period.
- **Permanent purge is not enabled yet.** The Edge Function marks the request as `pending_worker`; it does not delete the Auth user or remove database, Storage, Telegram or other external assets. Do not treat a recorded request as completed deletion.

## Verification performed

- The GitHub Actions suite passes 25 Node unit tests covering email/TOTP helpers, AAL2 challenge handling, recovery-code generation/hash/consumption and replacement enrollment, MFA login challenge behavior, and profile input validation.
- Supabase SQL integration checks were run inside transactions and rolled back. They verified profile owner reads/inserts/updates, non-owner write denial, owner-ID immutability, hidden owner IDs, anonymous private-read denial, recovery-code AAL2 replacement, one-time consumption/replay rejection, deactivated-account data blocking, `gen_commit` account-status enforcement, reactivation, and deletion grace-period access.
- A live browser sign-in using a real enrolled MFA factor, a live phone/TOTP challenge, and an end-to-end recovery/re-enrollment session have not yet been run.

## Remaining security work

- Enable Supabase leaked-password protection in Authentication → Password Security; the current advisor still reports it disabled.
- The current Supabase Security Advisor reports one remaining `public.socializor_*` SECURITY DEFINER RPC executable by `anon` (the public page-count function) and five executable by `authenticated`. The two private recipient RPCs were restricted to authenticated users. Review the remaining calls and narrow grants where public access is not required.
- The new recovery-code RPCs are exposed as SECURITY INVOKER wrappers; their privileged implementation lives in the unexposed `gen_private` schema.
- Build and schedule the permanent account-purge worker, including Storage and Telegram/external asset cleanup, then run a dedicated test account deletion end-to-end.
