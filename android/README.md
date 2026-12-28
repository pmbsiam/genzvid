# GEN Z VID — Native Android

This module is the native Android client for the GEN Z VID service.

- Package: `com.pmbsiam.genzvid`
- UI: Kotlin + Jetpack Compose
- Backend: the same Supabase project used by the website
- Authentication: Supabase email/password REST API
- Feed: existing `gen_public_feed_head` RPC
- Session token storage: AndroidX encrypted shared preferences
- WebView: not used

The first development milestone provides email/password sign-in and authenticated public-feed loading. This is an early development foundation, not a complete release. Registration, OTP/MFA, account recovery, media upload/playback, chat, calls, live streaming, notifications, settings, and full web feature parity still require implementation and verification.

Build from the repository root:

```bash
gradle :android:app:assembleDebug
```
