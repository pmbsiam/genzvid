# Android wrapper integration still required

No Android Activity, Gradle project or manifest was supplied in this repository. The web changes do NOT change the installed app's target SDK, transparent system bars or Android HapticFeedbackConstants.

Completed web support:
- viewport-fit=cover, safe-area CSS variables and a dark theme-color.
- no swipe interception in the outer 28 CSS pixels of chat rows; vertical scrolling stays native.
- Create uses the existing native HTML dialog/focus lifecycle and a bottom sheet presentation.
- browser-supported short vibration fallback; user can disable via localStorage `gen-haptics=off`.
- optional `window.GenZNativeHaptics.postMessage(JSON.stringify({type:'tap'|'long'|'send'}))` contract. It has no implementation unless the wrapper installs it.

When the actual Android wrapper source is available:
1. Enable edge-to-edge in its Activity using AndroidX WindowCompat.enableEdgeToEdge(window). Configure dark-background/light system icons. Handle 3-button navigation contrast and system/IME insets intentionally; do not claim CSS alone makes bars transparent.
2. Forward system-bar/display-cutout insets to the web view's CSS --native-safe-top/--native-safe-bottom in CSS pixels if that WebView does not populate env(safe-area-inset-*). Do not apply the same insets twice. Test keyboard resize and Android 11+ gesture navigation.
3. Implement the haptic contract with AndroidX WebViewCompat.addWebMessageListener, allowed origins restricted to the exact owned production origin, and reject subframe/non-main-frame messages. Do NOT expose an unrestricted addJavascriptInterface to pages containing remote YouTube iframes. Validate type/size, post to the UI thread, rate-limit, and call WebView.performHapticFeedback with VIRTUAL_KEY for tap/send and LONG_PRESS for long. Respect the OS feedback setting; do not use ignore-setting flags.
4. Android back handling must dismiss an open HTML dialog before traversing WebView history, then return to the Activity's normal back behavior. Do not disable system edge gestures globally.
5. Build/sign/test a new AAB. These native changes require an app update; website publication alone does not install them.

Official references:
https://developer.android.com/develop/ui/views/layout/edge-to-edge
https://developer.android.com/develop/ui/views/haptics/haptic-feedback

Verification needed on real devices: status/gesture bars, 3-button mode, keyboard, split-screen, back gesture, touch feedback setting, TalkBack, and Android 11–current.
