# GEN Z VID delivery status — 23 October 2026

This is a production web update, not completion of the entire attached super-app specification.
The specification contains **917 checklist entries across 27 sections** (including repeated capabilities).
See `feature-status.csv` for one row per requested entry and the exact evidence/limits.
`Implemented` means code and wiring exist within the stated scope. It does **not** mean acceptance on real Windows hardware, verified email delivery, successful Store certification, or completion of every variant of that feature.
Entries marked `Not Started` have no verified end-to-end implementation established in this audit; this is not proof that an isolated legacy helper could never exist.

## New functionality in this update

- Account access: email/password registration and login, confirmation redirects, existing-account email links, password reset recovery, set/change password, local sign-out, and revocation of other refresh sessions. Google sign-in remains available. Error messages do not expose upstream details. Passwords are never saved in device draft/export data.
- Fixed the dedicated sign-in callback's external `esm.sh` import to use the self-hosted Supabase SDK permitted by CSP. Recovery redirects to the password form instead of silently returning to the feed.
- Friends & connections: directory of visible channels, send request, incoming/sent lists, accept/reject/cancel, friends list, profile link, and unfriend. Relationships are between authenticated accounts; channel subscriptions/mutual-subscription messaging keep their existing behavior. The participant-only table uses RLS, immutable identity fields, valid state transitions, an account-pair unique index, and a daily request check.
- Settings: account/security actions, persisted dark/light/system appearance, text scaling, high contrast, readable font/spacing, optional reduced motion, online/offline indicator, permission-status queries, browser storage estimates/persistence request, public offline-cache clearing, FAQ and support/legal links.
- Report tracking: paginated personal reports with content link and moderation status. Reporter privacy and admin-only status changes remain enforced by the existing report table.
- Export: owned content/channel/library JSON metadata, retrieved in pages under the current user's RLS. This is not a full private-chat or binary-media archive. A 50 MiB guard prevents uncontrolled browser-memory growth.
- Photo editor: local image decode, center crop ratios, 90-degree rotations, horizontal/vertical flips, brightness/contrast/saturation, grayscale/sepia, text/watermark, dimension limits, JPEG/PNG/WebP output quality and save-to-device. Pixel re-encoding does not copy original metadata. GIF export is a still frame. Optional edit-before-upload integrates into the existing gallery composer. No HEIC/AI background-removal claim.
- Optional public profile fields: pronouns, occupation, education, profile location and interests. The form explicitly states visibility; leave fields blank to omit them. Existing banner/avatar/link/visibility/customization controls remain.
- Long-video tools: ±10-second seek, focused-player Space/arrow shortcuts, native loop, and theater layout. No fabricated video quality options were added.
- Device text drafts: debounced autosave, restore and clear for the Create composer, scoped by account and channel. Binary files, source URLs, tokens and passwords are excluded. This is not a resumable offline upload queue.

## Production database changes

`backend/social-connections.sql` was applied through the native Supabase migration tool as `social_connection_requests_with_participant_permissions`.
It adds only the new table/indexes/policies/validation trigger. It does not replace existing document-store authorization functions, delete content, run Telegram migration, expose service-role credentials, or alter the administrator allowlist.
Live inspection confirmed RLS, three policies, the validation trigger, no anonymous SELECT, and no client INSERT permission for sender identity or initial status.

The prior content-report table remains live. Terms, Community Guidelines and Privacy Policy remain public static pages, included in the sitemap and reachable from Settings/Footer.

## Automated verification

Passing checks for this update:

- `tests/settings-center.mjs`: Auth SDK call contracts, consent, recovery routing, safe failures, password confirmation, session scope, preferences and report UI.
- `tests/social-connections.mjs`: real PGlite/PostgreSQL permissions and valid/invalid request transitions, outside-user denial, immutable identities and uniqueness.
- `tests/connections-ui.mjs`: real UI → SQL/RLS → persisted request → recipient acceptance → friends → unfriend.
- `tests/photo-editor.mjs`: actual canvas method calls/transform/filter/text/output wiring with a test canvas, cancellation and bitmap cleanup. This is **not** a rendered-pixel quality test.
- `tests/device-drafts.mjs`: persistence/restore, account isolation and exclusion of file URLs/passwords.
- `tests/content-reports.mjs`: reporting UI and real PostgreSQL authorization.
- `GEN_TEST_DIST=1 GEN_TEST_ADMIN=1 node --experimental-vm-modules tests/app-integration.mjs`: real app/adapter/PostgreSQL regression; 284 requests, zero database errors; includes profile field persistence, Studio, admin visibility, same-node mini-player while loading, Create actions, Inbox and retained Remix-related controls.
- `tests/http-worker.mjs`: routes, legal/static content, sitemap XML MIME, security headers and denied API/write methods.
- `tests/english-certification.mjs`: English-only build, public privacy pages and no Bengali switcher.
- Existing `tests/media-tools.mjs`, `tests/telegram-gallery.mjs`, `tests/status-viewer.mjs`, `tests/pwa-platform.mjs`, `tests/security-ui.mjs`, and `tests/adapter-contract.mjs` passed.

An optional legacy-media test was not runnable because its external `GEN_LEGACY_ASSETS` fixture was not provided. It is not counted as a passing test.

## Verification limits and unmet dependencies

- Managed browser QA could not start: `sites-previewd mailbox is unavailable at /tmp/sites-previewd/requests`. No alternative browser/server was substituted. Mobile screenshots, actual touch behavior, real email/Google login, physical-device calls, Windows installer behavior, accessibility-reader review and rendered image quality remain unverified here.
- Live Supabase public Auth settings showed Google and Email enabled; Phone, Apple, Azure/Microsoft and Passkeys disabled. No unavailable-provider button was added. SMS requires provider credentials/billing; Apple/Microsoft require verified OAuth applications. Enabling a new provider is not equivalent to completing all login/privacy/security tests.
- Supabase's existing security advisor still reports leaked-password protection disabled. New UI requires 12 characters, but this is not a replacement for a server password policy. See https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection . The three pre-existing private feed tables with RLS/no policies were not changed.
- Existing earlier audit findings on room invites, comment-creation badges and analytics-session inflation have not been claimed fixed by this update. The old broad hardening migration remains outside this focused additive migration.
- No payment accounts, wallet, payout infrastructure, marketplace fulfillment, licensed AI models, AR pipeline, native OS packages, RTMP/live ingest, media transcoder or multi-GB upload server is provisioned by this update. No spending, contract acceptance or third-party accounts were created.
- Current Telegram gallery gateway limit remains 19 MiB. Telegram file storage is not an adaptive streaming/transcoding service. Uploaded video uses the actual source quality; 2K/4K/8K labels and 2GB+ merged upload support are not advertised.
- App advertising remains disabled as previously requested. No ad monetization placeholders were added.
- End-to-end encrypted messaging, passkey/MFA enforcement across every protected API, self-service account erasure and a full multi-device security protocol are not implemented. HTTPS alone is not E2EE.
- The English-only certification instruction remains in force. No Bengali language switcher was reintroduced by the generic multilingual items in the new checklist.

## Reproducing the inventory

`python3 scripts/build-feature-status.py` reads `docs/requirements.md` and writes the CSV and summary JSON.
The CSV is a developer delivery record, not a customer-facing list of available features.
A new entry should be marked Tested/Released only after its specific acceptance flow and environment have been verified.

## Subsequent community update

Events, private support tickets/replies, safety-ticket entry points, opt-in account search history, native WebVTT subtitle management/playback, download progress/cancel/retry, isolated public embeds and profile QR generation have now been added. See `API-AND-ACCEPTANCE.md` for the API/permission model and exact test evidence. The feature inventory has been regenerated; the original 917-entry specification remains only partially implemented. No entire-app completion claim is made.

## Settings and information completion update

- Completed the web version/update UI and wired old Settings feedback links to the real private ticket system with category presets.
- Added public About/getting-started/release-note and Copyright Policy pages, sitemap/footer/settings links.
- Fixed community-service dialog disposal after navigation, caught by the expanded UI → SQL regression.
- No existing feature or animation was intentionally removed. No Supabase metadata was deleted or migrated in this update.
- Current scope/evidence: `docs/API-AND-ACCEPTANCE.md`; inventory: 319 implemented, 24 partial, 574 not started. Physical mobile and Windows testing remain incomplete.

## v44 interface update — 24 October 2026

Reported player cropping, search/history layout, Studio Create positioning, bounded toolbars, default banner and desktop surfaces have source-level fixes and automated regression coverage. Plus and logo animation definitions remain. Shared `/features` and `FEATURE-LOCATIONS.md` provide access instructions for mobile and desktop.

Completed five previously partial entries: Following count, Call history, Report posts, Reels analytics and Status read receipts. Added accent preferences and a replayable onboarding guide (two checklist entries). Inventory: 327 implemented in scope, 19 partial, 571 not started. Detailed 24-entry review and remaining limitations are in `V44-REVIEW.md`. Managed preview is unavailable; no full visual/mobile/Windows acceptance is claimed.


## v45 service update

See [AGORA-AND-UPLOAD-DELIVERY.md](AGORA-AND-UPLOAD-DELIVERY.md) for the current upload limits and Agora activation status. Earlier 19 MiB-only gallery statements describe the prior release.


## v46 call controls and channel layout

See [V46-CALLS-AND-CHANNELS.md](V46-CALLS-AND-CHANNELS.md) for new Create/Live controls, Featured Channels fix, horizontal action rails, minimize/screen sharing and encoder prerequisites.


## v47 Media Studio and themes

See [V47-MEDIA-AND-THEMES.md](V47-MEDIA-AND-THEMES.md). Twenty-five automated suites passed, including the new video-editor and twelve-palette tests. Secrets were stored through the approved dashboard flow; production configuration health reports streamKeyAvailable=true. Physical media-encoding/OBS acceptance is separate.
