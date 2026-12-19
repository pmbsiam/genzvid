# Gen Z Cosmic UI

The update changes only frontend presentation and existing read subscriptions. No Supabase schemas, RLS, channels, messages, media, identities or ad settings are migrated.

Inbox: vertical mutual-member and joined-room conversations; verified badge, last message, time and unread badge. Pin/right swipe, left-swipe mute/archive menu, with keyboard-focus/hover controls. Device preferences are scoped by authenticated UID plus active channel. Unread subscriptions fetch at most 100 incoming messages newer than the device read timestamp, and display 100+ when capped. Preferences/read state do not sync across devices. Mute is a local preference; this update does not claim to change OS push delivery. Existing reciprocal membership/room permissions remain server-enforced. Rows stop their subscriptions on membership removal/navigation. Existing custom wallpaper is preserved over the new default pattern.

Theme: electric purple/cyan/rose mesh, translucent navigation/dialog surfaces with solid-color fallback, reduced-motion overrides. Studio sparklines use loaded counted-view records, session seconds grouped by their last recorded update hour, and a bounded history of live cumulative totals observed during the current visit. They do not fabricate data, backfill historical measurements, or claim to reconstruct second-by-second hourly watch time.

Vinyl: real Shorts playback state controls transform-only spinning and opacity; CSS handles reduced motion. No extra player/timer is introduced.

Create bottom sheet retains the existing form callbacks/dialog lifecycle. Native Android items remain pending wrapper source; see android-integration/README.md. Browser/device visual testing remains necessary because supported managed control-browser is unavailable in this session. Automated behavior and app integration tests are recorded in tests/.
