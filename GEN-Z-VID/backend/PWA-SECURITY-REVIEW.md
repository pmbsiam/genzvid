# Historical v29 review note

Current follow-up status is in `SECURITY-FOLLOWUP.md`. Its enforced CSP/self-hosted SDK and pending database/backend deployment status supersede the initial rollout notes below.

# PWA, mobile and delivery corrections

Implemented in the source after v27:

- Public manifest, 192/512 icons (separate maskable variants), 180px Apple touch icon, iOS metadata, service worker registration.
- Only an explicit offline page/CSS/icon allowlist enters Cache Storage. Navigation HTML, account pages, auth callbacks, API responses, videos, messages and cross-origin requests are never cached. An offline navigation gets a generic reconnect page, not a cached account screen. Updating does not force an active player/call/form to reload.
- An Install action appears in Settings only after the browser offers `beforeinstallprompt`; no fake installation prompt is displayed. iOS instructions remain available. Installation eligibility/prompt timing depends on the actual browser, secure origin and user history.
- Library now exposes Settings; theme/language controls remain there. HTML lang follows language choice. Google fonts were already loaded through CSS @import; they are now linked in the HTML head to avoid the serial CSS-import chain.
- Mobile tap targets and small Shorts/comment/chat labels enlarged. Inputs use 16px mobile text. Legacy vh values replaced with dvh in application styles and markup. Center Create animation code and styles remain unchanged.
- All application confirm/prompt calls use asynchronous app dialogs. A separate dialog preserves the parent editor DOM/unsaved values; cancellation, text entry and focus restoration are tested. Browser-native consent/login/media-permission dialogs are not bypassed.
- ZEGO SDK was already lazy-loaded by callEngine. It remains excluded from home imports, offline precache and application minification.
- `npm run build` combines six app stylesheets, minifies application code with esbuild, emits content-derived release keys for entry scripts/module imports, and versions the worker cache. Editable source is web; production output is dist. Do not hand-copy web files over dist after building.
- Explicit SPA route rewrites and security-header configuration are in web/_redirects and web/_headers. The first live check proved the static host ignored those files. The self-contained HTTP Worker in worker/router.js now applies the same policy and explicit SPA routing directly; scripts/build-worker.mjs embeds the public assets for the supported Worker artifact.

## CSP rollout deliberately has two layers
Enforced policy restricts base URI, plugin/object loading and framing (same origin and ChatGPT preview). A detailed script/style/frame policy is supplied as Report-Only pending real browser testing of the external players, Google OAuth, IMA ads and ZEGO. This avoids silently breaking calls/playback while pretending a restrictive policy was verified. The ZEGO bundle contains `new Function`, so the candidate script policy lists unsafe-eval; do not remove it without vendor/browser validation. External user-supplied HTTPS media/images and dynamic provider RTC endpoints require broad media/image/connect allowances. No credentials were changed and database RLS was not relaxed.

## XSS and auth scope
Existing HTML escaping and HTTPS URL checks are retained. The new question dialogs use textContent/value exclusively. Integration tests cover hostile title/metadata rendering. No blanket claim that every legacy innerHTML sink has undergone a complete security audit is made. A dedicated end-to-end audit remains separate from counting escape() calls.

The audit's statement that no tokens are stored locally should not be treated as a verified fact: Supabase Auth session persistence is configured by its client library. A public publishable key is not a server secret. Existing auth/session behavior was not weakened or replaced as part of these UI/PWA changes.

## Verification limits
The managed preview supervisor was unavailable during this change. Local tests cover production-minified app handlers, offline-cache boundaries, manifest/icon dimensions, dialogs and install-event handling. Physical iOS/Android installation, live SDK behavior, permission flows and 18-screen visual comparison remain unverified. Offline support does not mean offline video or offline chat.
