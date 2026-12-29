# GEN Z VID Android — Version 1

Native Kotlin + Jetpack Compose Android app. **No WebView.**

- Package: `com.pmbsiam.genzvid`
- Version: `1.0` (`versionCode 1`)
- Minimum Android: 8.0 / API 26
- Compile / target SDK: 35
- First release target: first 100 website catalogue items, F001–F100.
- Backend: existing GEN Z VID Supabase project; uses the public publishable key and existing RPC/document paths, with server-side RLS remaining authoritative.

## Native functionality currently in source

- Supabase email/password sign-in and registration, magic-link request, reset-password request, phone OTP request and email OTP verification.
- Google OAuth browser handoff and deep-link token parsing.
- AES-GCM encrypted session persistence using Android Keystore, refresh-token request and password update.
- Native channel creation, channel switching, unique handle reservation and profile name/biography/handle editing.
- Public feed and channel feed retrieval.
- Text, link and media-reference post publishing; audience selection; draft save; edit/delete repository actions.
- Follow/unfollow, following list, post reactions, comments, bookmarks and history writes.
- TOTP MFA enrollment/challenge/verification and recovery-code generation/consumption repository.
- Birthday and relationship visibility plus close-friends repository operations.
- Native Compose screens for Home, Discover, Create, People, account profile, MFA and profile privacy.

## Build

Open this `android/` folder in Android Studio, or use JDK 17 and Gradle 8.9:

```bash
gradle :app:assembleDebug
```

GitHub Actions workflow: [Android Version 1](https://github.com/pmbsiam/genzvid/actions/workflows/android-v1.yml).

## Release gate

The source contains real native flows, but this is **not yet a verified 100-feature release**. Several catalogue items remain partial or unimplemented. Live Supabase tests, physical-device acceptance tests and a successful APK artifact are required before calling the 100-feature version complete. See [V1_FEATURE_SCOPE.md](V1_FEATURE_SCOPE.md) for the exact F001–F100 status register.
