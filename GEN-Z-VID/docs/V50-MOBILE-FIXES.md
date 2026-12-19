# v50 mobile corrections — 26 October 2026

- The Create SVG is rendered above its animated decorative ring. The ring and category glyph animations retain their original handlers and timing. The visible glyph and 50 badge cannot be covered by the opaque gradient pseudo-element.
- Returning to the app through pageshow/visibilitychange resumes existing paused wordmark animations and refreshes Create glyph rotation. No video, form or message node is rebuilt by this recovery.
- Device/app reduced-motion preferences remain respected. This patch does not rebuild an Android APK; live-site wrappers and PWA shortcuts receive web assets through their normal update flow. Physical APK/WebView acceptance remains separate.
- Default channel banners grow with name/handle text, permit wrapping and retain descenders. Uploaded banner images use contain so embedded image text stays within the displayed frame. Channel heading line boxes have room below the name.
- Mobile chat now hides the main app header while the full-screen conversation is open. It previously overlaid the peer identity. The conversation header gives the peer name/presence a dedicated flexible grid column and moves call actions to their own row.
- Conversation search is a visible, separate search bar beneath the peer heading on phone/tablet/desktop and in floating Shorts chat. Extra message tools remain in their existing expandable section; access checks and message handlers are unchanged.

Verification: original adapter/PostgreSQL app integration, chat search placement, retained floating-chat send and non-member denial; wordmark resume and original Create handler preservation. Public mobile browser checks cover actual header/Plus and channel banner geometry. Signed-in conversation pixel QA and installed APK tests require an authenticated/physical environment and are not claimed here.
