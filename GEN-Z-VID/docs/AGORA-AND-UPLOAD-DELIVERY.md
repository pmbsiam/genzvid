# v45 — secure calls and chunked gallery uploads

## Published code and entry points

Both mobile and desktop use the same routes. Settings links Calling, Live, Upload and Recharge pages; `/how-to-use` is the public manual. Inbox and Library link Calls & Live (`/live`). Existing animated Plus, logo, Remix, legacy personal calls and small gallery uploads are retained.

- `/settings/uploads`: 1–3 concurrent parts; authenticated tiny WAV Telegram upload/manifest/range read-back test. This sends actual test documents, does not publish a post, and retains those documents.
- Plus → video/audio gallery: files over 19 MiB use private upload manifests, 19 MiB parts, SHA-256, leased writes, up to three retries, pause and same-file resume within 24 hours. Maximum file is 2 GiB (2,147,483,648 bytes), not larger. Images and the old small-file gateway remain capped at 19 MiB. File hashing happens before transfer and can take time.
- `/live`: owned group selection, equal group participants (six publishers), Video Live and Podcast Live, live host/audience, speaker request, host promotion/demotion/mute/kick, mic/camera/flip/audio controls, 10-second reconnect window, session-bound Agora identity and short renewed tokens. Requires configured Agora.
- Inbox personal calling keeps its existing mutual-subscription signaling and UI. It switches to Agora only when server readiness passes. Terminal call records have a durable private outbox and idempotent Telegram JSON backup; app-open polling retries up to five pending records. There is no offline cron delivery guarantee.
- Group incoming full-screen invitations work while the app is open, expire after 65 seconds and support persistent decline. Native FCM/background wake is not implemented.
- `/settings/recharge`: explicitly unavailable, no simulated balance or charge.

## Server configuration

Add `AGORA_APP_ID` and `AGORA_APP_CERTIFICATE` as Supabase Edge Function Secrets. Never place the certificate in client files or chat. Enable Agora publishing/co-host privilege authentication before setting `AGORA_PRIVILEGES_READY=true`. Subscriber tokens alone do not protect publishing if the Agora project ignores publishing privileges. The app stays on its prior calling provider until all three checks pass. Real two-device calls and live sessions must then be accepted with camera/microphone permissions.

New deployed functions are `gen-agora` and `gen-upload`; old `gen-media` and `gen-telegram` are retained. Their platform JWT switch is off because POST endpoints validate the Supabase bearer themselves and media reads validate signed HMAC tickets. Agora health is origin restricted; upload health exposes only public capability flags. Database RPCs are service-role only, security-definer functions use a fixed empty search path, and private tables have RLS with no public table grants. No credentials are returned to clients except public Agora App ID and short-lived RTC tokens.

## Media delivery and limitations

Telegram stores individual parts plus a JSON manifest. A private database index is still needed for efficient lookup and permissions; this does not erase or migrate existing Supabase content. The server checks each part SHA-256 and manifest hash; whole-file identity is client-computed, not independently reconstructed on the server. Completed file IDs remain private. Abandoned or unreferenced Telegram parts currently require operator cleanup; there is no automatic garbage collector. Stored bytes are not encrypted at the application layer from Telegram or channel administrators.

Playback uses signed range GETs with a maximum 4 MiB response window, cross-part seek, suffix/open ranges and bounded streaming; no full-file RAM concatenation. Requests without a Range are rejected. Actual browser compatibility and physical 2 GiB sustained transfer have not been verified. The software test transfers 19 MiB plus 257 bytes through the full local frontend/gateway/SQL pipeline using a simulated Telegram transport. Library stores files only up to 100 MiB. Larger chunked files can stream directly to a user-selected destination in browsers supporting File System Access; unsupported mobile browsers receive an honest limitation. Saving to a browser/device location does not guarantee automatic Photos/Gallery registration.

Quality remains Original. Chunking creates no new resolutions. No FFmpeg/transcoding, adaptive 360p–8K ladder, cloud recording/replay auto-post, native background push or payment/recharge provider is enabled. Live moderation changes compliant clients immediately; previously issued publishing privileges can persist up to the short 60-second token lifetime. Provider-side immediate bans are not configured.

## Verification

21 automated suites passed: services-database, chunk-gateway, agora-gateway-ui, app-integration, call-flow, call-session, telegram-gallery, media-tools, download-progress, pwa-platform, security, english-certification, http-worker, settings-center, app-updates, community-services-db, community-services-ui, status-viewer, workspace-ui, content-reports and search-history-ui. Tests exercise actual SQL permission functions, decoded official Agora token privileges, HTTP auth and range arithmetic, modal controls against a simulated SDK, old calls and key existing flows. They do not prove an external Agora media connection or real Telegram transfer.

Production health returned HTTP 200: gen-upload configured=true; gen-agora configured=false (all three Agora secrets absent). No secret value was printed. Managed preview infrastructure was unavailable, so physical mobile/desktop visual acceptance remains outstanding. The Upload settings test is available to a signed-in owner for a genuine Telegram round trip; it has not been run by this agent without an authenticated user session.
