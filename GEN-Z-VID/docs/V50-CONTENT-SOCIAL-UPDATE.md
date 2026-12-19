# Content and social update

## Available controls

- Header: small **PMB SIAM** credit. The three-stroke Z animates by default, including installed web mode; Appearance → Logo animation still allows explicit Off or Follow device setting. Plus is preserved.
- Channel → **Manage uploads** (also Plus → More ways to create): paginate all channel posts/videos/Shorts/audio/images, collections, video statuses and remixes. Select single records or all loaded records; confirm and delete. Load additional pages to include them. Server ownership rules are unchanged. Telegram archival files are retained; this is app-record deletion, not archival erasure.
- Studio → Content: selection checkboxes, select all loaded, delete selected, existing single Delete.
- Branding/thumbnail controls: replace, remove, crop/edit the current image. Save the parent form to apply. Fetching a remote image for crop requires the source to allow CORS; uploaded images use existing storage endpoints. Editor is local; edited result uploads through the existing path.
- Community composer: text, audio attachments, and an album of up to **10** gallery photos. Albums scroll horizontally. Individual album photos can be removed before saving. Text/poll privacy restrictions are retained; externally served media remains public/unlisted.
- Plus → **Multiple Shorts**: choose **1–20** gallery videos, common description and visibility; original file names become titles. Sequential uploads use the existing resumable 2 GiB pipeline, save separate posts, archive metadata and report per-file completion. Already completed uploads remain if a later item fails; select only remaining files when retrying.
- Existing Shorts vertical feed continues to load and swipe through multiple posts.
- Plus → **Audio post**: explicit access to the existing gallery audio/community publishing path.
- Chat and Community composer → **Table / list**: paste tab-separated Excel cells; preview a semantic table and insert calculated values. Bounded to 30 rows × 10 columns. Cell arithmetic, parentheses and SUM/AVERAGE/AVG/MIN/MAX/COUNT ranges are supported; cycles, code and divide-by-zero are rejected. Not an XLSX workbook importer or a complete Excel engine. `- item` multiline messages render as lists. Chat payload limit remains 4,000 characters; community limit remains 20,000.
- Channel profile: four horizontally scrollable **Subscribers / Following / Members / Friends** counters. First three open paginated, permission-filtered lists; Members means reciprocal subscriptions. Friends are existing account friendships, not mutual subscriptions. Own Friends opens accepted requests; other accounts' friend identities remain private. Existing Incoming/Sent/Find people handle search is retained.
- Likes/dislikes/saves: active state comes from the current channel's stored document on load and subsequent updates; selected SVG icons fill. Watch Later toggles on/off. Community Like and Shorts Like/Save restore state.
- Own video/post watch page → **Who reacted**: paginated channel reaction identities, respecting channel read permissions.
- Status → emoji tray: eight emoji and clear, saved on the existing private status receipt. Only that viewer can edit their emoji, only viewer/creator can read the receipt; expires with status. Creator Viewers shows emoji. Existing mutual-member private emoji replies remain.
- Own Status → **Spotlight on channel**: adds active statuses to channel Home's Spotlight rail. They retain normal 24-hour expiry; this is not permanent expired-story storage.

## Validation

- Full app → actual Supabase adapter → PGlite SQL policies integration: legacy channel/Studio/inbox/call/player flow plus album persistence, safe tables/lists, mutual list, two actual multi-Short records and bulk deletion.
- Formula unit tests reject executable input, cycles and divide by zero.
- Gallery test covers upload submit blocking and removing the last album photo clearing the underlying URL.
- Status receipt SQL/RLS test covers own emoji update, invalid emoji rejection, another account denial and immutable identity columns.
- Production additive `status_receipt_emoji_reactions` migration applied. Read-only verification: emoji exists, RLS enabled, emoji column update granted, identity column update denied.
- Existing Supabase security advisor still reports private internal tables with no client policies (closed) and the pre-existing leaked-password setting; this update does not change Auth configuration. Reference: https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection

No native APK installation or physical-device gallery save is claimed by automated tests. No production user messages/uploads were created as tests.

## Live counter follow-up

The previous social-counter RPC also scanned and authorized all content rows, which made public profile counters fail on large imported catalogs. The app now calls an additive `gen_channel_connection_counts` RPC containing only subscriber/following/mutual/friend aggregates. The existing generic query, content access rules, friend-list privacy and older social-count RPC are unchanged. The new function was verified on production as `anon` with a three-second statement timeout; all four numbers returned successfully. Unit coverage deliberately throws if content authorization is invoked, proving the new counter does not scan content. The Z stroke cycle is now continuous, without its previous long static plateau; Plus animation remains unchanged.
