# GEN Z VID — current web source

Live domains: https://genzvid.pmbsiamofficial.com/ and https://gen-z-vid-supabase.mirpurentertainmentn.chatgpt.site/ .

**Security follow-up:** read `backend/SECURITY-FOLLOWUP.md` before deploying backend/SQL. The database/media hardening is pending explicit production approval; source availability does not mean it is applied.

The frontend source is `web/`. Install pinned build dependencies using `npm ci`, then run `npm run build`. This emits minified public assets in `dist/` and a self-contained HTTP Worker in `dist/server/index.js`. The Worker serves explicit SPA routes and response security headers; the source hosting manifest deliberately no longer declares a static directory. Do not hand-copy `web` over a completed production build. `worker/router.js` and `scripts/build-worker.mjs` are required source files.

Run `node scripts/validate-artifact.mjs`, `node tests/http-worker.mjs` and `node tests/pwa-platform.mjs` after a build. For the existing application/database regression suite, install dependencies with `npm ci --prefix tests`, then run `GEN_TEST_DIST=1 node --experimental-vm-modules tests/app-integration.mjs` from the project root. Test files under `tests/` contain further focused checks.

PWA assets include a public manifest, 192/512/maskable icons, Apple touch icon and an explicit public offline shell. Offline does not provide videos, chat or private account data. See `backend/PWA-SECURITY-REVIEW.md` for cache boundaries, CSP rollout, verification and remaining device-testing limits.

Existing authentication, RLS and external media/call services remain in use. No server secrets or private database exports are included. This is not native Android or Windows wrapper source. The original migration notes below are historical and are not a statement of current deployment/verification status.

---

# GEN Z VID — Supabase migration candidate

The independent Supabase database and media/call Edge Function are deployed. The existing Firebase app is unchanged. Live Google callback, real media upload and two-device call verification are not yet complete. Existing Firebase records were not imported.

## Prepared changes
- The supplied UI/CSS is retained. A compatibility adapter replaces Firebase data/auth imports with pinned Supabase JS 2.95.0.
- Google Auth and persistent Supabase sessions use the new, independent project.
- `backend/schema.sql` creates a document table, indexes, restrictive read RLS, and four RPCs for get/query/count/atomic commit. Direct client writes are revoked. UID ownership is checked in the database.
- Private data lookups use internal functions with fixed search paths. Private helpers have execution revoked from public roles; only the policy helpers are granted.
- Transactions use revision preconditions, all-or-nothing authorization, server timestamps and increments. The short global transaction lock favors correctness at the expense of maximum write concurrency.
- Realtime publishes the new document table only. This final publication statement is not included in the local PGlite runtime test.
- The call/media backend validates Supabase sessions. It no longer contacts Firebase identity or Firestore endpoints. The two server secrets must exist only in Edge Function secrets. Media receipt keys are domain-separated for this independent deployment.
- Video/audio files remain external links; Cloudinary remains the upload target for supported files. No video files are copied into the Supabase database.

## Verification completed locally
- All SQL functions compile in PostgreSQL via PGlite.
- Owner channel+handle creation, private document RLS, direct write denial, owner-hijack rejection, mutual-only chat, badge privilege denial.
- Atomic rollback, stale-revision rejection, cursor pagination without duplicates and counts above 200.
- Forged profile/admin metadata rejection.
- Full supplied app through the real adapter to PostgreSQL: own channel, channel switch, Creator Studio, no database errors.
- Independent backend mocks: Supabase identity, active-call token issuance, wrong-owner denial, signed upload request, invalid token and CORS rejection.

## Still required before calling this production-ready
1. The initial migration was blocked by automatic approval review. After explicit user approval it was applied successfully. Default Supabase function grants were then hardened; security advisors returned no warnings.
2. Live checks: public query 200, anonymous writes 401, authenticated empty commit succeeds. Security advisors returned no warnings. Additional policy and performance checks remain useful.
3. The new Edge Function is active and both call/media health endpoints report ready. Invalid sessions are rejected. Actual ZEGO calls and Cloudinary uploads still need end-to-end checks.
4. Verify real Google sign-in and callback behavior in the hosted app. Provider enablement and initial Google redirect were checked only.
5. Complete feature regression tests beyond the covered flows, including invitations/ownership transfer, admin actions, status chapters and all analytics transitions.
6. Existing Firebase records are not in these source files. A separate export and verified UID mapping is needed to migrate old channels/content. Matching by display name or unverified email is prohibited.
7. The frontend is prepared for Sites publication after its checks pass. The returned deployment state, rather than this source note, is authoritative for live status.

## Local checks
In `tests`, install the pinned dependencies with `npm ci`, then run:
- `node adapter-contract.mjs`
- `node security.mjs`
- `node backend-security.mjs`
- `node --experimental-vm-modules app-integration.mjs`

No passwords, service-role keys, ZEGO secret, Cloudinary secret or uploaded media-receipt secret are included in this package. `web/supabase-config.js` contains only the public project URL and publishable API key.

## Firebase data migration

The completed owner export contains 16,227 documents: seven channels, 4,999 content documents, six verification badges, plus original catalog/feed entries, history, links, comments and analytics. No playlist collection documents were present in that export. The private export itself is never included in this repository or public assets.

`backend/firebase-import.sql` creates private staging and verified Google identity recovery. Recovery uses Google provider subjects stored by Auth, never display names or user-editable profile fields. On session recovery the adapter calls the zero-argument recovery RPC before notifying the application. Existing account path collisions abort rather than overwrite user data. Nested signed asset receipts retain their original values; exact trusted legacy receipt fingerprints are supported by the media backend after its existing session, channel ownership and membership checks.

Search uses an invoker RPC over a private, transactionally maintained catalog of content, channels and playlists. Its read-only internal reader explicitly restricts results to public channels and public, published, non-draft, non-expired items. This permits the GIN index to be used without exposing the catalog table to clients. It does not download a full catalog snapshot to the browser. Actor names in descriptions, titles, handles, tags and chapter metadata are searchable. Private and unlisted content is excluded. New uploads and edits are indexed immediately.

## Resumed YouTube checkpoint

The supplied checkpoint contained 19,110 additional playable video references and 1,150 complete playlists. The resulting channel has 24,109 distinct YouTube references; the original 4,999 records were verified unchanged. All 39,097 playlist positions were checked against the source sequence. The checkpoint did not contain the entire earlier reported channel count, and its exported tables omitted the separately stored verified Shorts ID list. New records retain a pending classification marker until that list is available; duration is not used to guess Shorts. The raw checkpoint, transport payloads and credentials are excluded from the repository.
