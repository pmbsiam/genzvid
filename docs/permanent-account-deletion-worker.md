# Permanent account deletion and external media cleanup

## Current implementation state

- A database-backed deletion queue is created automatically when an account enters `deletion_requested` with a scheduled timestamp.
- The worker endpoint `genzvid-account-deletion-worker` is deployed with a Vault-backed, high-entropy invocation token. The cron schedule is currently **paused** until the final worker revision and live browser acceptance tests are deployed and verified.
- Supabase Storage cleanup inventories objects by Storage `owner_id` and removes them by bucket before Auth-user deletion.
- Telegram uploads from the single-file endpoint and the chunk-manifest endpoint are now recorded in a private ledger. Chunk-part messages are inventoried from the existing private upload tables.
- Legacy Telegram asset tickets are extracted from owned documents and tombstoned so the GEN Z VID `/asset` endpoint rejects those old signed URLs after deletion is requested.
- App-owned documents, channel descendants, content descendants and user-scoped paths are removed through service-role-only RPCs. The Auth user is deleted last.
- A pseudonymous SHA-256 user hash and cleanup counts are kept in a private audit table; the raw user ID is not written to the audit record.

## Telegram limitations — do not report full erasure

Telegram Bot API `deleteMessage` only permits deletion of messages sent less than 48 hours ago. It does not provide a general method for purging a bot's already-uploaded file cache. The former single-file upload endpoint also returned a message ID to the browser without storing it, so old channel posts cannot always be enumerated.

The cleanup process therefore:
1. Revokes app-facing signed Telegram asset tickets for tracked and discoverable legacy files.
2. Deletes channel messages only when their recorded timestamp is within Telegram's 48-hour deletion window.
3. Counts old or untracked Telegram messages as retained and reports `completed_partial`, never `completed`.

A partial result means Auth and app-owned records may be removed while some old Telegram channel messages or Telegram-side cached bytes remain. Do not describe that result as complete external media erasure.

## Worker activation

The production worker schedule is intentionally paused. Before re-enabling it:

1. Deploy the latest `supabase/functions/genzvid-account-deletion-worker/index.ts` and `core.mjs` together.
2. Verify the worker's Vault token check and empty-queue response.
3. Run the Storage cleanup integration test against a dedicated disposable account and test bucket.
4. Verify Telegram message deletion using a dedicated test channel and fresh test messages (not production user uploads).
5. Run the live browser MFA and recovery suite below.
6. Confirm no pending or due deletion jobs exist before enabling the 10-minute cron schedule.

The worker uses a 30-day grace period already recorded by the account lifecycle endpoint. Do not shorten it for testing.

## Live browser MFA and recovery E2E

The browser harness at `tests/e2e/mfa.html` mounts the production `mfa-login-gate.js` component and connects to a real Supabase Auth project. The Playwright test performs:
- Password sign-in to a dedicated E2E account.
- A real Supabase TOTP challenge and AAL2 verification.
- A second fresh sign-in, one-time recovery-code consumption, replacement TOTP enrollment, and a real second-factor verification.

Enable the opt-in GitHub Actions workflow by setting repository variable `E2E_AUTH_E2E_ENABLED=true` and adding these repository Actions secrets:

- `E2E_SUPABASE_URL`
- `E2E_SUPABASE_ANON_KEY`
- `E2E_MFA_EMAIL`
- `E2E_MFA_PASSWORD`
- `E2E_TOTP_SECRET`
- `E2E_RECOVERY_CODE`

Use a dedicated non-production test account with a verified TOTP factor and one unused recovery code. The recovery test consumes that code exactly once. After a successful run, generate a fresh recovery-code set for the test account and update `E2E_RECOVERY_CODE` before the next run. Never use a real user's password, TOTP secret or recovery code.

The workflow is opt-in and has not been marked passed until it runs successfully with the dedicated secrets. The current environment does not have those test-account credentials, so the live browser run remains pending.

## Acceptance criteria before marking Implemented

- [ ] Latest worker source deployed and cron enabled only after acceptance checks.
- [ ] Storage object removal verified against a dedicated disposable user and bucket.
- [ ] Telegram fresh-message deletion verified; old-message and legacy-ticket behavior verified as partial.
- [ ] Auth-user deletion verified after Storage cleanup, including session invalidation and job audit.
- [ ] Live browser TOTP login E2E passes.
- [ ] Live browser recovery-code consumption and replacement TOTP E2E passes.
- [ ] GitHub Actions quality and unit tests pass.
