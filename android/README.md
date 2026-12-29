# GEN Z VID Android — Version 1

Native Kotlin + Jetpack Compose project. No WebView.

- Package: com.pmbsiam.genzvid
- Version: 1.0 (versionCode 1)
- Minimum Android: 8.0 (API 26)
- Compile/target SDK: 35
- Scope: first 50 entries in the website feature catalogue (F001–F050: account registration/login and profile management).

The existing Supabase project and publishable key are configured. The initial adapter implements email/password sign-in, email registration, magic-link request, password-reset request, sign-out and Google OAuth browser handoff. The session is currently memory-only; secure persistence/refresh, callback hardening, MFA/TOTP/recovery-code flows, and full profile persistence are not complete.

Open this android/ folder in Android Studio or run Gradle 8.9 with JDK 17:
gradle :app:assembleDebug

This is the initial source foundation, not a completed or verified APK. Feed/search data, profile persistence and most catalogue items are not yet complete.
