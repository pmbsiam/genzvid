# Creator upload repair and original 927-feature reconciliation

The original supplied catalogue contains 927 requirements. Stable F001–F927 IDs are preserved in `feature-catalogue-927.json` and the generated feature directory. Two split account requirements were merged back to their original rows; twelve omitted infrastructure requirements were restored. No missing requirement is marked complete merely to match a count.

## Delivered changes

- `/create` is a dedicated creator workspace on phone, tablet and desktop. Video, Reel / Short, Post / photos, Audio, Status and Go Live are horizontally scrollable format choices.
- Video / Reel / Audio selections support up to twenty files. Each publishes as a separate item. Photo albums support up to ten images in one post, with local preview, removal, ordering and the existing crop editor. Optional thumbnails, descriptions, tags, categories and visibility remain available.
- No media is sent until Upload & publish. Completed uploads are reused when the database save fails; incomplete uploads are not published. Pause and retry preserve the selected files while this screen remains open.
- Phone files with an empty MIME type are detected from supported signatures. Known audio/video MIME aliases are normalized. Empty, unsupported and oversized files show a visible error.
- Small-upload authorization retries once after refreshing an expired session. Account/channel changes stop publishing.
- UTF-8 asset tickets support Bengali/emoji filenames. Previously, ticket generation could fail after the file had already been sent to Telegram.
- Archived album metadata now includes every `media_gallery` URL and duration when present.
- Chunked assets support a regular streaming GET as well as HEAD and byte ranges. Previously a download without a Range header failed.
- Live Studio binds Start before optional room-list requests finish. Format/source/group fields cannot change during startup. Failed camera/SDK startup ends a newly created room, preventing a ghost broadcast.
- Existing advanced post, poll, table, collection, broadcast, editing, upload-management, Remix, animated Plus and brand animation controls are retained.

## Verification

`tests/app-integration.mjs` exercises the actual app composer, Telegram gateway, Supabase adapter and PostgreSQL authorization rules, then reads back exact PNG/MP4 bytes. Album archive metadata includes all selected images. External Telegram and authentication transports are fixtures, not production account credentials. The run completed with 388 requests and zero database errors.

`tests/chunk-gateway.mjs` verifies SQL leases, checksums, resume, publication completion checks and byte-exact HEAD/range/full GET behavior. A full external 2 GiB upload was not performed. Telegram does not generate alternate video qualities; no synthetic 8K selection is introduced.

`tests/agora-gateway-ui.mjs` exercises real SQL room/role authorization and HTTP/UI lifecycle with a controlled SDK. `tests/live-start-regression.mjs` covers delayed optional room lists and cleanup after SDK failure. A real camera-to-viewer Agora broadcast still requires authenticated device acceptance.

Additional checks cover MIME validation, upload retries, PWA/offline behavior, preserved media nodes and animations, HTTP routes/security headers, feature-directory filtering, and the production build.

## Remaining scope

The directory currently records 369 Implemented, 33 In Progress and 525 Not Started. Implemented entries carry evidence and limits; that label is not a claim that every device or external provider passed acceptance. `/features` exposes the actual status and location of every original requirement. This repair is not completion of all 927 requirements.

The new composer preserves selected files only on its current screen; it does not persist binary drafts across navigation or browser closure. Existing Studio draft and advanced-post tools remain separate. Media remains limited to public/unlisted distribution until private media access is implemented.
