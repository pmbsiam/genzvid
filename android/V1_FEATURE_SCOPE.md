# GEN Z VID Android — Version 1 feature scope

This is the exact first 50-item slice (F001–F050) from the website's 927-entry catalogue. The source catalogue's current statuses are preserved below; those statuses describe the website tracker, not Android completion. Android completion is only recorded after native implementation and verification.

| ID | Feature | Website tracker status | Android V1 |
|---|---|---|---|
| F001 | Email registration | Implemented | Not yet verified |
| F002 | Phone number registration | Not Started | Not yet verified |
| F003 | Username registration | Not Started | Not yet verified |
| F004 | Password login | Implemented | Not yet verified |
| F005 | Email OTP verification | In Progress | Not yet verified |
| F006 | SMS OTP verification | Not Started | Not yet verified |
| F007 | Email verification link | Implemented | Not yet verified |
| F008 | Phone verification | Not Started | Not yet verified |
| F009 | Google login | Implemented | Not yet verified |
| F010 | Microsoft login | Not Started | Not yet verified |
| F011 | Apple login | Not Started | Not yet verified |
| F012 | Magic Link login | Implemented | Not yet verified |
| F013 | Passkey login | Not Started | Not yet verified |
| F014 | QR login | Not Started | Not yet verified |
| F015 | Two-factor authentication | In Progress | Not yet verified |
| F016 | Authenticator verification | In Progress | Not yet verified |
| F017 | Recovery codes | In Progress | Not yet verified |
| F018 | Remember Me | Not Started | Not yet verified |
| F019 | Automatic login | Implemented | Not yet verified |
| F020 | Reset password | Implemented | Not yet verified |
| F021 | Change password | Implemented | Not yet verified |
| F022 | Login history | Not Started | Not yet verified |
| F023 | Multiple accounts | Not Started | Not yet verified |
| F024 | Account switching | In Progress | Not yet verified |
| F025 | Guest mode | Implemented | Not yet verified |
| F026 | Invitation-code registration | Not Started | Not yet verified |
| F027 | New user onboarding | Implemented | Not yet verified |
| F028 | Age verification | Not Started | Not yet verified |
| F029 | Account deactivation | Not Started | Not yet verified |
| F030 | Permanent account deletion | In Progress | Not yet verified |
| F031 | Profile picture | Implemented | Not yet verified |
| F032 | Cover picture | Implemented | Not yet verified |
| F033 | Display name | Implemented | Not yet verified |
| F034 | Unique username | Implemented | Not yet verified |
| F035 | Profile biography | Implemented | Not yet verified |
| F036 | Website links | Implemented | Not yet verified |
| F037 | Multiple social links | Implemented | Not yet verified |
| F038 | Profile location | Implemented | Not yet verified |
| F039 | Birthday visibility | Implemented | Not yet verified |
| F040 | Pronouns | Implemented | Not yet verified |
| F041 | Occupation | Implemented | Not yet verified |
| F042 | Education | Implemented | Not yet verified |
| F043 | Relationship status | Implemented | Not yet verified |
| F044 | User interests | Implemented | Not yet verified |
| F045 | Verification badge | Implemented | Not yet verified |
| F046 | Follower count | Implemented | Not yet verified |
| F047 | Following count | Implemented | Not yet verified |
| F048 | Friend count | Implemented | Not yet verified |
| F049 | Post count | Implemented | Not yet verified |
| F050 | Pinned posts | Not Started | Not yet verified |

## Native implementation checkpoint

- [x] Native Android Gradle project created.
- [x] Kotlin + Jetpack Compose app shell and navigation created.
- [x] Supabase Auth REST adapter added for email/password sign-in, email registration, magic-link request, password-reset request and sign-out.
- [x] Google OAuth browser handoff and deep-link callback parser scaffolded; provider redirect configuration and live end-to-end test still required.
- [ ] Secure persisted session and refresh lifecycle.
- [ ] MFA/TOTP challenge, authenticator enrollment and recovery-code lifecycle.
- [ ] Profile read/write mapping to existing GEN Z VID document model and private profile tables.
- [ ] All 50 native acceptance tests and device verification.

Do not treat the initial project scaffold as a finished 50-feature release or a finished APK.