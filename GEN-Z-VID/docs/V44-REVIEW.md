# GEN Z VID — v44 interface update

Date: 24 October 2026. This is the web interface release label, not a rebuilt Windows installer.

## Reported UI defects addressed

| Problem | Change | Evidence |
| --- | --- | --- |
| Video bottom disappears / frame is cropped | One measured media surface; height includes the separate drag handle. Native media uses contain. Metadata, viewport resize and fullscreen have explicit sizing. The source/media node is preserved when minimizing. | Eight viewport dimensions × five aspect ratios, metadata/resize/clear/mini restore, and full-app same-node miniplayer regression. |
| Search history consumes the input width | History is a sibling below the whole search bar, not a flex child beside the input. | Real history UI → PostgreSQL test checks exact DOM placement, persistence and clearing. |
| Studio Create overlaps title | Action is in normal flow. Hero uses two grid columns on wider screens and stacks on narrow screens. | Built CSS contract and retained original action in full-app integration; visual browser QA remains unverified. |
| Hidden / overflowing tools | Bounded horizontal scroll rows for Studio/channel/video; wrapping form/admin buttons; 44 px tap height and Studio scroll hint. | CSS/build contract and action regression. |
| Generic default banner | Personalized channel name/handle on violet-blue background; uploaded banners remain. | Actual channel-rendering regression. |
| Desktop colors | Shared navy surfaces, violet accent, light-mode panels and optional Violet/Ocean/Rose preference. | Preference persistence and built CSS; not rendered-pixel verification. |
| Narrow header | Four 44 px action targets with a bounded flexible wordmark; original Plus/name animation definitions retained. | CSS contract; physical phone testing remains unverified. |
| Community reporting | Report post action uses the existing report form/API. | Actual card click → form and report RLS tests. |

## Feature locations on both layouts

Open `/features` from the desktop sidebar or Settings, and from mobile Library → All features / Settings (also footer). The same guide serves both widths. It lists **327 scoped entries**, including existing features; 327 new features were not added in this turn.

`FEATURE-LOCATIONS.md` maps every listed entry to mobile instructions, desktop instructions, a real route and account/source/ownership limits. The live guide provides text search and category filtering. Admin tools intentionally remain restricted; ordinary users are not granted administrator access to make a button visible.

- Following count: channel header beneath the handle, exact count RPC.
- Call history: Inbox → Calls, cursor pagination tested with 102 actual PostgreSQL records.
- Shorts analytics: Creator Studio → Analytics → Shorts analytics, recorded views/watch minutes and capped session samples; more-content loading remains available.
- Report post: Community card → Report post.
- Status receipts: own active Status → Viewers. Account viewers with an owned channel record server-timestamped receipts. Seen history loads on other devices using the same account; guest history is device-local. Viewer lists are creator-only.
- Guided tour: Settings → Explore GEN Z VID → Start guided tour, back/next/finish and actual navigation links.
- Accent preferences: Settings → Appearance & accessibility → Accent color.

## Status receipt backend

Applied migration: `status_read_receipts_with_creator_and_viewer_permissions`.

Adds one RLS-protected table and private authorization/validation helpers. Existing document-store rules are not replaced; application metadata is not deleted or migrated. The server validates active readable direct/derived statuses, owned viewer channel, identity and expiry. One account has one receipt per Status; self-views are not recorded. Client identity/time/UPDATE/DELETE grants are absent. Expired receipts are unreadable and removed on new receipt inserts. The shared per-account bound is 3,000 active receipts/day.

Tests cover owner/viewer/outsider/anonymous isolation, forged identity/time/channel rejection, private/expired/missing statuses, derived statuses, deduplication, cross-device hydration, escaped viewer names and private-profile fallback. Live checks confirmed RLS, two policies and absent anonymous/identity/time/update grants. No fake production views or sample records were created.

Advisors added no finding for this table. Pre-existing notices remain: private feed tables with RLS/no direct policies (INFO), and disabled Auth leaked-password protection. Existing remediation: https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection . This is not a complete application security audit.

## Acceptance limits

The managed Sites preview daemon remains unavailable (`sites-previewd mailbox` missing). Supported workflow prohibits replacing that infrastructure. No browser screenshot, pixel comparison, physical device playback, real provider call, QR scan or Windows install test is claimed. Geometry/DOM/SQL tests do not prove every CSS combination on every device.

Inventory: **327 implemented within documented scope; 19 partial; 571 not started; 917 total**. Full completion of the original specification is not claimed. Telegram bulk migration/deletion, 2 GB+ merge, adaptive 8K/transcoding, AI/payment/native integrations and the previously unapproved broad security migration were not run.

## Review of the previously partial entries

| Previously partial feature | Current state | Scope / remaining work |
| --- | --- | --- |
| Account switching | In Progress | Existing owned/editor channel switching; separate authenticated-user switching is not implemented |
| Following count | Implemented | Channel header shows exact outgoing subscription count from count RPC, on mobile and desktop |
| Close friends | In Progress | Existing subscription notification mode only; not a private close-friend audience |
| Link posts | In Progress | Existing imported external content retained; new gallery composer does not add arbitrary link entry |
| User mentions | In Progress | Existing @handle search; mention notifications not established |
| Playlist privacy | In Progress | Existing collection/linked content visibility restrictions |
| Status read receipts | Implemented | Server-backed per-account seen receipts for active statuses; creator-only paginated viewer list, source-status support, cross-device hydration and negative RLS tests |
| Typing indicators | In Progress | Existing presence/session logic; live cross-device QA outstanding |
| Call history | Implemented | Inbox → Calls: real persisted incoming/outgoing history, 100-row cursor pagination, channel filter and durations tested against 102 SQL records; real provider call delivery remains separate |
| Reconnection | In Progress | Existing call/session reconnection logic; live network fault QA outstanding |
| Invite links | In Progress | Existing rooms; invite authorization issue remains identified and unpatched |
| Data deletion | In Progress | Support request via published Privacy Policy; no self-service permanent deletion added |
| Report posts | Implemented | Community cards expose Report post through the existing real content-report API; owner/admin RLS and UI action tested |
| Human moderation | In Progress | Admin review workflow exists; actual staffing/response time is operational, not code |
| Reels analytics | Implemented | Studio → Analytics → Shorts analytics table shows recorded views/watch minutes and sampled sessions for loaded Shorts; metadata pagination retained |
| Unique viewers | In Progress | Existing view documents; precise aggregate UI coverage unverified |
| Audience location | In Progress | Existing approximate region metadata; location is not guaranteed accurate |
| Screen reader support | In Progress | Existing labels/live regions; full external accessibility audit outstanding |
| Offline mode | In Progress | Public offline page + local downloaded media; not offline server-backed editing |
| Real-time synchronization | In Progress | Existing Supabase document listeners; new friend lists load on demand |
| Multi-device login | In Progress | Supabase sessions; other refresh sessions can be revoked; physical devices untested |
| Failed-upload retry | In Progress | Existing file reselect retry; not a resumable chunk upload queue |
| Email integration | In Progress | Enabled Supabase email auth plus mailto support; no bulk messaging |
| Service status | In Progress | New device network status only; no server-wide SLA status page |
