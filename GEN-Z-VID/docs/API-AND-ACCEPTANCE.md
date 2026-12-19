# GEN Z VID additive community APIs and acceptance evidence

## Current interfaces

Browser code uses the pinned Supabase JavaScript client and the existing public project key.
The public key is an identifier, not an administrator credential. Signed-in requests must carry the user's Supabase access token. A service-role key is never shipped to browsers or embeds.

| Table | Operations exposed to app users | Authorization |
| --- | --- | --- |
| `community_events` | Read, create, edit, cancel/restore | Public rows; private rows only organizer/invited account; create must use an owned channel; identity columns immutable |
| `event_guests` | Read, invite, RSVP, remove | Organizer sees/manages guest list; account reads/responds only to its own invitation; no RSVP on behalf of another account |
| `event_discussions` | Read, comment, edit/delete | Must have event access; author edits, author/organizer deletes; cancelled event rejects new comments |
| `support_tickets` | Read, create, change status | Account reads its own; verified existing administrator can read queue/change status; user cannot forge resolved status |
| `support_replies` | Read, append | Explicit ticket owner or authorized administrator only; closed ticket rejects replies; authors and content are immutable |
| `search_history` | Read, upsert, delete | Own account only; submitted searches stored only after device opt-in; term up to 200 characters; timestamps checked |
| `content_subtitles` | Read, create, replace/delete | Related content must be readable; writes only channel owner/editor; immutable content/language/uploader; WebVTT <=100 KiB, <=20 tracks |

All seven tables have RLS and explicit column/table grants. Private predicates use a fixed empty search path, return boolean authorization only and are not public-data export functions. Support and event writes have shared database quotas (events 20/day, tickets 10/day, event comments/support replies 60/hour per account). Existing document-store authorization and the old unapproved broad hardening migration are not replaced.

The production migration was `community_services_with_explicit_ticket_owner_reply_policy`. An earlier attempt was rejected by automatic review because the support-reply read policy relied on the parent table's RLS. The applied version directly requires the ticket owner or authorized admin in the reply policy, and negative permission tests were rerun before retrying. No alternate execution route was used.

## Browser routes

- `/events`: visible upcoming events and organizer dashboard.
- `/events/<uuid>`: authorized event details, RSVP, guest tools and discussion. Private links still require an invitation.
- `/support`: account tickets, submissions, replies and statuses.
- `/admin/support`: existing verified-Google administrator support inbox.
- `/embed/<content-id>`: isolated read-only public player. It uses the public key only, omits cookies and never opens an authenticated browser client. Public/unlisted content must pass database RLS plus visibility/draft/schedule/expiry checks. The dedicated embed HTML permits external framing; ordinary authenticated app pages retain `frame-ancestors 'self'`.

Creator Studio content rows include **Subtitles**. Native video options load saved tracks and expose the track selector; YouTube keeps provider-managed captions. Video options include **Embed video**. Channel About includes **Profile QR code**. The QR encoder is pinned, self-hosted, loaded on demand, and retains third-party license notices. QR URLs must be same-origin clean content/profile URLs and cannot contain a secret query/hash.

Safety buttons on channel About, video comments, group conversation settings and message actions open a safety ticket with a content reference. They do not silently transmit entire private conversations. The reporter chooses the evidence to include and submits the form. Existing direct video/content reporting remains intact.

## Calendar export

`.ics` exports contain UTC start/end, stable event UID, title, description, location, canonical event link and cancelled/confirmed status. Text is escaped and folded by UTF-8 byte count to prevent injected calendar properties. The user imports the file with their calendar app; there is no claim of automatic calendar account synchronization, push reminders or ticket sales.

## Verification completed

- `tests/community-services-db.mjs`: actual PostgreSQL RLS for public/private events, invitations/revocation, RSVP identity, discussion privacy, private tickets/replies, admin status/reply, immutable fields, closed-state guard and daily quota.
- `tests/community-services-ui.mjs`: actual UI → SQL/RLS creation → invitation → other account RSVP → discussion → ticket → administrator reply/status → owner reply visibility. Includes literal HTML escaping and ICS property-injection checks.
- `tests/search-subtitles-db.mjs`: own history upsert/clear, foreign identity denial, caption owner/editor writes, private content caption denial, format/size validation.
- `tests/search-history-ui.mjs`: real UI → PostgreSQL opt-in save/upsert/list/clear and account isolation.
- `tests/subtitles-ui.mjs`: real manager UI → PostgreSQL → native player track Blob/selector and cleanup. The jsdom fixture injects a file directly and bypasses its unsupported native FileList-validity emulation; native browser file-picker behavior remains unverified.
- `tests/download-progress.mjs`: actual readable stream bytes, percentage, cancellation/failure/retry UI; no partial video saved as a completed download.
- `tests/embed-share.mjs`: public source rendering, omission of auth/cookies, private denial, YouTube URL allowlist, XSS prevention and actual self-hosted QR generation/cleanup.
- Existing full app/adapter/PostgreSQL regression, player/mini-player/Remix, new and old permissions, legal routes, sitemap, PWA and English-only build checks are retained.

## Verification not completed

Physical phone/Windows browser operation, video codec playback, calendar-app import, real QR camera scanning, real email delivery, provider OAuth/call tests, native Store package/release and pixel-level visual QA have not been performed. The managed preview supervisor remains unavailable (`sites-previewd mailbox`), so no browser result was fabricated.

## Remaining external prerequisites

A fresh public Auth-settings check still showed only Google/Email enabled, Phone/Apple/Azure/Passkeys disabled. The connected Sites runtime has no configured environment-variable entries. No AI/payment/SMS/OAuth credentials, billing authorization, native signing credentials or media-transcoding/live-ingest service were supplied by this update. Telegram gallery remains 19 MiB and direct local-video downloads remain capped at 100 MiB. HTTPS does not constitute E2EE. The per-requirement CSV continues to mark unimplemented targets explicitly; this release is not acceptance of the full 917-entry specification.

Live endpoint checks after migration returned HTTP 200 for anonymous public Events/subtitle reads, and HTTP 401 for anonymous support tickets, replies and search history. A public content RPC was also tested without an Authorization header; it returned public media successfully. No production test tickets/events were created. `npm audit --omit=dev --json` reported zero known production dependency advisories at this check; that is not a full application security certification. Auth callback and embed entry scripts/styles now receive automatic release-query versions, verified by the production Worker test.

## Settings completion update — 23 October 2026

Settings now displays the actual compiled web release digest, with a same-origin `/build-info.json` update check. The request omits credentials, bypasses browser cache, times out after ten seconds and validates the release format. The Worker serves build information with `Cache-Control: no-cache`. It does not automatically reload, activate a waiting worker, interrupt playback or claim to update a Windows installer. A newer release exposes a reload button with explicit unsaved-work confirmation. Failed checks show a safe retry message.

Feedback, bugs, appeals and deletion requests can open a correctly preselected support form. Submission remains an explicit user action and follows the existing private owner/admin RLS. No account is automatically deleted. Community-service dialogs now close on route disposal, preventing a private stale ticket thread from remaining open after navigation/account cleanup.

New public English `/about` and `/copyright-policy` pages include real getting-started instructions, dated web release notes, a copyright complaint checklist and appeal/support links. Sitemap, Settings and footer link to them; aliases and no-login/no-script responses are covered by Worker tests.

`tests/app-updates.mjs` tests compiled identity, unchanged/new/invalid/offline responses, credential omission, manual reload confirmation, safe errors, actual information-page responses and cache headers. `tests/community-services-ui.mjs` additionally submits all supported preset ticket categories through the real SQL adapter and verifies invalid presets open no form. Full application SQL/adapter regressions and player/Status/gallery/PWA tests were also run. Browser visual QA, physical phones and native Windows certification remain unverified.

Checklist after this update: 319 implemented in their documented scope, 24 partial, 574 not started (917 total). This is not a claim that all requested functionality is complete. Existing blocked migration/security changes, Telegram bulk migration, adaptive encoding, native packaging and external-provider integrations have not been executed by this release.

## v44 interface and Status receipt update — 24 October 2026

See `V44-REVIEW.md` for defect changes, acceptance limits and the review of all 24 previously partial entries. `FEATURE-LOCATIONS.md` and public `/features` map every currently implemented entry to mobile and desktop entry paths and conditions. The inventory now contains 327 scoped implemented entries, 19 partial and 571 not started.

New `status_read_receipts` stores one account receipt per active Status. The viewer can hydrate their own seen state; only the Status creator can read other viewer rows for that Status. Identity, selected-channel ownership, server time and original Status expiry are validated by private helpers/triggers. No anonymous read, client identity/time INSERT, UPDATE or DELETE grant is present. Expired rows are hidden and purged upon new inserts; there is no automatic native notification or third-party delivery claim. Derived chapter Status entries use the existing status reference/source visibility rules.

Applied through native migration tooling: `status_read_receipts_with_creator_and_viewer_permissions`. Live RLS/grant checks passed. No production fixture views were created. Tests use actual SQL, not a mocked successful insert. Existing permissions are retained; the old broad hardening migration was not reapplied.

Player geometry tests are mathematical/DOM checks for eight viewport sizes and five source ratios, including drag handle accounting, metadata/resize, clear mode and preservation of the media node through mini-player moves. They are not screenshots or physical codec tests. `tests/app-integration.mjs` also checks actual count RPCs, Shorts analytics fed by SQL fixtures, non-video reports and 102-row call-history pagination.
