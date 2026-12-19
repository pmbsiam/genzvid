# v50 additional tools — 26 October 2026

This is an expansion of interface v50, preserving the Golden Jubilee welcome, animated Plus, Remix, original media/player functions and English-only interface.

## New working areas

- App hub → Collage maker; also Settings → Collage maker. Select 1–9 local images; grid, horizontal strip or vertical stack; full-image or cell-fill fit; adjustable gap and background; explicit reorder/remove controls; PNG/JPEG export; handoff to the existing Photo editor. No cloud image upload is performed.
- Header bell / App hub → Notifications. Account-private read/unread states, mark all currently loaded updates read, type filtering, subscription category preferences and private previews.
- Settings → Notification settings. Do Not Disturb and local-time quiet hours suppress the refreshed subscription badge. They do not alter incoming calls/messages or configure OS push delivery. While the center is mounted, the badge schedule is rechecked every 30 seconds.
- Both new tools use the existing responsive hierarchy with 44px controls, horizontally scrollable action groups and visible labels.

## Exact boundaries

Notifications are accessible content updates, not fabricated delivery events. The initial query uses up to 100 subscription records, then the first 15 enabled subscriptions, and keeps the newest 120 loaded updates. Content permissions remain enforced by existing read RPCs. This is not a complete immutable history or background push service. Read-state and preferences use the existing private account RLS store; no production schema or grants were changed.

Collages accept supported images under 19 MiB each, 60 MiB combined, 16 megapixels per decoded image and 40 megapixels combined. GIF export is a still frame. The tool requires a browser image decoder and canvas. Browser download/share behavior remains device dependent.

## Inventory

The provided repository contains 917 tracked requirements, not 927. Previously verified requirements remain preserved by the generator. Nine additional entries are implemented within the scopes above: Collages, Notification settings, Category preferences, Private notification previews, Do Not Disturb, Quiet Hours, Badge counters, Mark all read, Notification history.

Totals: 368 Implemented, 30 In Progress, 519 Not Started. The full roadmap is not complete. Native platform builds, payment/commerce operations, SMS/OAuth delivery, AI tools, production media transcoding, cloud recording and physical Agora/OBS/device acceptance still require their actual implementations and provider/operational prerequisites. They are not represented by fake working controls.

## Verification

- `tests/new-tools-v50.mjs`: notification state and account isolation, quiet schedules, private previews, filtering; collage geometry/canvas calls, decode, reorder, removal and bitmap cleanup.
- `tests/workspace-v49.mjs`: actual PostgreSQL/RLS persistence of notification read marks, existing owner isolation and original private workspace tools.
- Full app integration tests retain actual adapter/SQL coverage for original Create, Studio, channels, floating Shorts chat, calls, reports, mini-player and Library.
- Native live-device/push-delivery acceptance is not implied by viewport or fixture tests.
