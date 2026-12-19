# GEN Z VID v49 — workspace, navigation and personal tools

## Where to find the changes (same routes on phone, tablet and desktop)

| Area | Location | Behavior |
| --- | --- | --- |
| App tools | Header grid button, Ctrl / Command K, /workspace | Search categories and pin shortcuts locally. Opens real existing tools, not unfinished controls. |
| Feed order | Home toolbar | Recommended, newest, oldest, recorded views; date ranges over loaded content. |
| Personal feed | /preferences | Private favorite creators, muted channels/keywords, followed tags and optional favorites-only/tag-only feed. |
| Channel | Channel profile actions and counts | Favorite/mute actions; exact accessible Posts & media count, original subscribers/members/friends retained. |
| Following | /following, App hub | Paginated selected-channel subscriptions with profile links. |
| Inbox search | Inbox conversation list | Search loaded conversation names, handles and recent text. Pin/mute/archive retain existing device scope. |
| Message tools | Conversation → Search & message tools | Search loaded text; filter media/starred; 1–2× voice playback; media gallery; export loaded chat; restore messages hidden by you. |
| Message bookmarks | Message menu → Star / unstar; /saved-messages | Private references, with original message access checked again. |
| Delete for me | Message action menu | Account-private hide; never deletes other people's original messages. |
| Creator CSV | Creator Studio → Export content CSV | Up to 5,000 owned content metadata rows, formula-safe strings. Not invented analytics. |
| Photos | Tap/click an image post | Zoom, rotate, fit, browser fullscreen, bounded 19 MiB image download where the source allows it. |
| Layout | Content preferences → Layout & keyboard | Comfortable/compact preference on this browser; tap sizes retained. |

The English-only UI, animated Plus and logo, Remix, uploads, player, private chat permissions, live speaker approvals, original settings, administration and editor functions remain in place. v49 does not enable advertising or Bengali toggles that the owner previously requested removed.

## Evidence and honest boundaries

The tracked specification remains 917 requirements, not 9,078. After implementation and review: 359 Implemented, 30 In Progress, 528 Not Started. Thirty rows moved to Implemented; three of those expose already existing tested conversation pin/mute/archive behavior. No placeholder working buttons were added for unfinished requirements. The feature directory provides actual paths and scope.

New SQL/DOM tests cover ownership isolation, account switches, persistence, feed filters, actual preference forms, message bookmark/hide/search/audio controls, creator CSV ownership/formula escaping, launcher search/pins/keyboard, image download caps and cleanup. Existing app/database, calls, media, editors and policy regressions are rerun. A same-origin responsive preview renders the real app in fixed CSS viewport sizes; this is not a physical phone or codec test.

Payments, native desktop/mobile packages, external identity providers, AI services, closed-browser push, live recording and transcoded rendition delivery still need their actual provider infrastructure/acceptance. They are not claimed complete by this release.

## Feed issue found during published browser QA

The first public Home check hit PostgreSQL `57014`: sorting a large generic catalog exceeded the API statement deadline. The production-wide generic read RPC remains unchanged. The fix uses bounded, feed-specific public keyset/head endpoints with dedicated indexes, current visibility checks and no direct client table access. Newest public rows refresh through the existing catalog-change signal. Both endpoints returned 12 records under a 2.8-second statement deadline on the live database. Tests cover private channel changes, pagination and invalid cursors.

Browser checks before the final polish confirmed: 390px App hub opens the real video editor; 768px Settings has no overflowing buttons; 320px Settings fits the viewport and opens App tools. These are browser CSS viewport checks, not physical hardware certification.

Final published browser verification confirmed a 390px Home with 32 actual content cards and no alert. A real Shorts iframe measured 390×720 with `object-fit: contain` and no transform; a long-video iframe retained a 16:9 frame. These checks establish visible geometry, not source playback rights or physical device certification.
