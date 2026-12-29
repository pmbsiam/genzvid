# GEN Z VID Android Version 1 — first 100 feature acceptance register

Source of truth: first 100 entries (F001–F100) in website `features.html`. Website tracker status is context only and does not prove Android implementation.

"Implemented in native v1 source" means a native Kotlin action and backend call exist. "Partially wired" means only part of the flow exists. Neither means device-tested or production-ready.

| ID | Feature | Website tracker | Native Android status |
|---|---|---|---|


## Native flows in this branch
- Email/password registration and sign-in UI, magic-link request and password-reset request.
- Google OAuth browser handoff and deep-link token parsing scaffold.
- Native channel creation, unique handle reservation, channel switching and profile name/bio/handle updates.
- Public feed and owned-channel feed retrieval using existing GEN Z VID RPC/data model.
- Text/link/media-reference post publishing, audience selection, draft save, post edit/delete repository actions.
- Follow/unfollow repository operations and following list retrieval.
- Like/dislike reaction writes, comment add/delete repository actions, bookmarking and view-history writes.
- Native Compose navigation for Home, Discover, Create, People and You.

## Verification still required
- Compile latest branch commit and fix all build errors.
- Run live Supabase integration tests with a dedicated test account and verify RLS behavior.
- Add tests for authentication/session lifecycle, profile validation, channel ownership, follows, feed visibility, post edits/deletes, comments and library writes.
- Exercise the flows on a physical Android device.
- Do not call this a completed 100-feature release until all 100 acceptance checks pass.
