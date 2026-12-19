# v50 chat, animated Z and playback patch

26 October 2026

The reported chat-header screenshot showed an orphan Call history button in a third implicit grid row. The real history/settings button is now appended to the existing call-action container with audio and video call buttons. Its handler, permission checks and accessible label remain unchanged. Search remains directly beneath the header, outside the collapsed message tools.

The mobile header Z now has three distinct CSS strokes that visibly extend and retract on a four-second cycle. Text and the wordmark's accessible label remain present. The animation runs in both browser and standalone web views, with device/app reduced-motion preferences still honored. Settings → Appearance & accessibility → Logo animation offers Follow device setting, Always animate the Z, or Static Z. The explicit On choice affects this mark only. No APK source/build was supplied or rebuilt.

New playback options:

- Play next video automatically: explicit device-local opt-in, native ended or YouTube played-to-ended transition; selects the first loaded accessible long-video recommendation. Browser/provider autoplay policy still applies; no fabricated next video or inaccessible content is selected.
- Sleep timer: 5/15/30/60 minutes or Off. Pauses native/embedded playback, disables automatic advance and is cancelled when the player is disposed. Timer UI reflects a still-active timer when the menu reopens. OS suspension and browser throttling can delay web timers.

Tests: `tests/playback-options-v50.mjs` exercises actual option handlers, opt-in persistence, loop exclusion, native ended, YouTube transition/duplicate prevention, sleep timer state and cleanup. The complete app integration confirms the real call-history button shares the call row while retaining floating-chat sends and existing access rules. Reference presentation tests confirm exactly three Z strokes and preserve Create handlers and page/media nodes.

Inventory: 917 requirements; 369 Implemented, 30 In Progress, 518 Not Started. Next-video autoplay is one newly completed tracked requirement. Sleep timer is an additional real tool, not an invented inventory entry. The entire roadmap is not complete.
