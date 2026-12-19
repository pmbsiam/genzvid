# IMA test ads draft — publication withheld

The live version remains unchanged. This draft uses Google's official single skippable test ad, once per pre-roll, midpoint and post-roll of an eligible long-form native video. Midpoint is 50% of the content duration. Each break is attempted once per watch session; a replay/new watch session can request ads again. Ad errors/timeouts fail open. Post-roll does not restart completed content. Native fullscreen is exited for the overlay when required; responsive overlay dimensions follow resize/fullscreen changes.

No Supabase schema, rules, document or identity changes are required. Ads do not contribute to content watch-time or saved play position. YouTube imports/embeds, remixes, Shorts, Status, audio and Drive players are excluded. Chat/authentication code is unchanged. Miniplayer/PiP entry is blocked during an active ad; outside a break existing behavior remains, and leaving the watch page destroys IMA.

## Permission configuration

`web/ima-test-config.js` now enables `allDirectVideosRightsConfirmed` after the publisher explicitly confirmed permission for all direct videos on 2026-10-19. It applies only to eligible long-form native HTTPS videos. YouTube embeds/imports, remixes, Shorts, Status, audio and Drive remain excluded before this permission check. This is the publisher's declaration, not an independent rights audit. Set this flag false to return to the exact-ID/source allowlist. No database writes are needed.

## Browser preview

Use the existing Sites managed preview ONLY when control-browser is available. It is unavailable in the current session; do not claim real IMA/browser QA passed. If testing a downloaded checkout on a normal PC/Cloud Shell:

    python3 -m http.server 8080 --directory dist

Open `/ima-preview.html` on that preview server. This is an isolated Google sample video, not a database upload. Verify the actual IMA Skip control, pre/mid/post positions, mobile gesture behavior, 360px/PC layouts, resize, SDK/ad-block failure and navigation cleanup. Test a specifically approved own video in the integrated watch page before production. Do not use file://; serve over HTTP(S). Google SDK/ad domains must be reachable, and an ad blocker can prevent test ads.

## Completed automated checks

`node tests/ima-test-player.mjs` verifies mocked SDK events, eligibility, exact position restoration, once-per-break, post-roll completion, errors, stale requests and teardown. This is not a real ad playback test.

`node --experimental-vm-modules tests/app-integration.mjs` verifies existing sign-in recovery, profile/channel switch and Creator Studio through the actual adapter and PostgreSQL policies. Run other existing relevant checks as recorded in the delivery.

Production publication requires successful real browser preview followed by the user's explicit permission. No deploy call is authorized before those conditions.

Google references:
https://developers.google.com/interactive-media-ads/docs/sdks/html5/client-side/get-started
https://developers.google.com/interactive-media-ads/docs/sdks/html5/client-side/tags
https://developers.google.com/interactive-media-ads/docs/sdks/html5/client-side/multiple-requests

## Update 2026-10-19 — YouTube pause/resume test mode
The publisher explicitly requested YouTube iframe pause/resume test breaks and live testing after the previously stated policy caveat. `youtubePauseTestAds` enables eligible long-form YouTube watch pages. The iframe remains the content player; no YouTube stream URL is extracted. An independent IMA ad container runs the test creative while the official iframe API is paused. Saved time is restored via seekTo on skip/completion/error; pre/mid/post are each attempted once. Shorts, Status and remix copies remain excluded. No changes to YouTube-served ads are made; the application cannot guarantee those ads are absent. Real device/IMA browser playback remains unverified.
