# Security review follow-up — 21 October 2026

## Deployment boundaries

The website-only corrections in this source can be published independently. The PostgreSQL hardening and replacement Supabase media/call backend are PREPARED AND LOCALLY TESTED, NOT APPLIED TO PRODUCTION. Automatic approval review rejected the production migration twice, requesting explicit user re-approval of the concrete persistent authorization/quota changes. Do not substitute execute_sql or an indirect path to bypass that rejection.

Production checks found zero room invitations, group/channel rooms and room memberships at review time. This is not a complete incident investigation. The current live database retains the old invite/comment authorization until the approved migration succeeds.

## Prepared database change: backend/security-hardening.sql

- Invitation documents become readable only by their owner/room owner. A signed-in caller who knows an exact high-entropy token can preview only room ID/name/mode through a throttled RPC. Links expire after seven days and revoked/mismatched-owner tokens cannot join a room. No invitation tokens are enumerated or returned by the preview API.
- New comments accept only bounded fields, correct channel name, valid parent, recent creation time and absent/false creator flags. Only the creator/editor can subsequently pin or heart a comment. Historical comments are not silently deleted or rewritten.
- One account cannot multiply votes/reactions by using several channels. Existing historical feedback is not mass-deleted or recounted.
- Only the latest playback session lease of each type for a user can advance analytics. Starts are capped at 30 per user/content/hour, one new session per batch, and session seconds are bounded by known content duration (up to six hours when unknown). Existing latest valid sessions are backfilled into the private lease table. These controls do not restrict video playback or how many distinct videos can be watched.
- Per-account upload/call limits are stored atomically in a private, RLS-protected table, shared across function instances. Upload authorizations and transfers each have a 60/hour budget; call tokens have 20/minute. Private tables/helpers have no general client read/write grants.
- The migration checks current rule-body hashes before replacing them. Existing accounts, content and stored messages are preserved.

Tests/security-hardening.mjs reproduces the old invite enumeration and forged comment, then checks patched denial and normal owner/join/comment/counter flows. The deliberately vulnerable rule fixture in tests/fixtures is TEST ONLY; never deploy it.

## Prepared backend change — deploy only AFTER the database change

backend/media contains a quota-RPC-dependent backend. It has NOT been deployed by this follow-up. Its upload proxy keeps Cloudinary upload signatures off the client, checks body/file size before storage, checks channel/chat ownership, and verifies resulting size/format/dimensions/duration. Direct browser uploads remain the old live behavior until this replacement is approved and deployed. The frontend retains rolling-deployment compatibility with the old endpoint.

Media errors distinguish expired sessions, quota limits, provider outages and authorization failures without returning internal provider/database messages. The canonical auth bridge is backend/media/auth-bridge.mjs; backend/auth-bridge.mjs is now a compatibility re-export. The prepared share origin points to https://genzvid.pmbsiamofficial.com/.

The proxy does not implement an automatic orphan-file janitor or paid Cloudinary moderation. No existing Cloudinary files were guessed to be unused or deleted. A safe cleanup job needs a durable upload/reference ledger and a reviewed deletion policy; provider-side moderation availability/cost must also be confirmed. These remain outstanding rather than being labelled fixed.

## Website-only corrections

- Distinct, opaque maskable icons with extra padding; normal and maskable checksums differ.
- Existing applyAppLanguage behavior retained and tested. Dialog labels and all confirmation messages are localized.
- Safe generic bilingual error fallbacks replace Firebase setup instructions and raw server messages. Console diagnostics omit messages, details, account IDs, tokens and request URLs.
- Toast timeout replacement, and install-button observation no longer scans on every unrelated feed/chat mutation.
- Source font-size values below 11px raised; mobile input/textarea/select 16px rules retained.
- Supabase JS 2.95.0 is pinned, bundled locally and served from vendor/supabase.js; esm.sh is no longer a runtime dependency.
- Three ZEGO global-object fallback expressions were replaced with globalThis. No eval/Function constructor remains in that bundle. This is a narrow compatibility patch, not a claim of a complete third-party SDK audit.
- Full CSP is now enforced, without unsafe-eval or esm.sh. Production framing is same-origin only. Inline styles and external HTTPS media/images plus dynamic RTC network endpoints remain permitted to preserve existing supported media/calls. CSP reports log only directive and blocked origin, never document URLs, query strings or tokens.
- The large legacy application has not been comprehensively split into page chunks; broad closure refactoring was not presented as a completed performance fix.

## Privacy and verification

The existing follower/membership graph is public. This behavior is disclosed in the privacy page; this update does not silently change the social model.

Local tests cover the production-minified app, SQL authorization/normal flows, proxy limits, dialog language, toast timing, private-cache exclusions, CSP/routing and retained Create/mini-player behavior. Physical mobile installation, all 18 visual comparisons and actual two-device SDK behavior remain unverified because the managed browser preview was unavailable.

The live Supabase advisor additionally reports password leak protection disabled: https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection . No password-auth setting was changed. Private feed tables with RLS and no client policies are intentionally inaccessible; no permissive policy was added just to silence an informational notice.
