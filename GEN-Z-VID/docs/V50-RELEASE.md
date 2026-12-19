# GEN Z VID v50 — Golden Jubilee interface

Date: 26 October 2026

This release addresses the reported presentation and discoverability defects. It does not represent completion of the entire feature inventory. The inventory remains 359 Implemented, 30 In Progress and 528 Not Started, across 917 tracked requirements.

| Change | Where to find it on mobile, tablet and desktop |
| --- | --- |
| Golden welcome with edition 50 seal and a skip action | Initial app opening; Settings → Appearance & accessibility → Preview golden welcome |
| Larger, page-aware animated wordmark | App header; respects operating-system and app reduced-motion preferences |
| Notifications restored on phones | Top header row, beside the account button; searchable app tools retain their Notifications entry |
| Usable search without a crowded single header row | Second header row on phones; original search form and submit handler |
| Status avatar containment | Home and Status story rings; portrait, landscape and very large source images stay inside a circular content box |
| Create v50 badge and full icon rotation | Original animated Plus button; 17 category glyphs include the jubilee mark; touch focus no longer prevents rotation |
| Explicit pinned shortcuts | App hub and header grid launcher → Pinned tools bar; scroll sideways; Pin/Unpin; Ctrl / Command K |
| Improved conversation spacing | Existing Inbox list, composer and floating Shorts chat; original message, attachment and call handlers retained |
| Visible creator messaging from Shorts | Shorts → Message; mutual subscriptions are required to send; own-channel chat stays hidden |
| Long video stays visible while reading recommendations | Watch page → scroll; original media element remains in its measured contain frame, below the measured sticky header |
| Broken-thumbnail fallback | Real feed cards show a clean unavailable-preview surface instead of oversized image alt text |

## Data and behavior boundaries

Pins are saved on the current browser. Removing a pin does not remove a feature. Account-scoped content preferences and message bookmarks remain private in their existing Supabase table. No backend schema, authentication rule, user data or third-party credentials were changed for v50.

The Golden Jubilee visual is available to everyone and does not claim a paid VIP subscription. This update preserves the existing Plus animation, Remix, gallery uploads, original quality behavior, private chat access rules and English-only interface. Advertising remains disabled. No original video is cropped to fill its player.

## Verification

- Full built app → original Supabase adapter → PostgreSQL policy integration: retained Create, channel switching, Studio, real message send from floating chat, non-member denial, calls, minimize/restore and report flows.
- Added v50 pin tests: actual open action, reload persistence, named shelf, launcher/App hub synchronization, Pinned filter, malformed local data and failed-storage feedback.
- Added integration assertions for visible Shorts Message, retained Remix, 17 rotating Create glyphs under touch focus, v50 badge and welcome preview/skip.
- Existing layout geometry, reference presentation, settings, preferences, images, security, PWA, English-only and HTTP routing checks retained.
- Browser acceptance observations are recorded after publication below. CSS viewport tests do not replace real-device camera, codec or push-notification acceptance.
