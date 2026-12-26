# Account security setup

This repository's account settings use Supabase Auth. Complete the provider-side setup below before enabling the related user-facing flows.

## Email code sign-in and signup confirmation

1. In Supabase Dashboard, open Authentication → Email Templates.
2. For the relevant sign-in and signup confirmation templates, include the one-time token variable `{{ .Token }}` in the email body. A template that only renders `{{ .ConfirmationURL }}` sends a link, not a code; users should then choose **Email link** sign-in.
3. Keep the configured Site URL and redirect allow-list aligned with the deployed app origin and `/auth/callback`.
4. Send test emails to controlled test accounts and verify both sign-in and signup confirmation before announcing the feature as generally available.

The app's email-code flow uses Supabase Auth `signInWithOtp` with account creation disabled, and `verifyOtp` with the `email` token type. Signup confirmation uses the `signup` token type.

## Authenticator app (TOTP)

1. Confirm App Authenticator (TOTP) MFA is enabled in Supabase Authentication settings.
2. Sign in to GEN Z VID and open Settings → Account & security.
3. Choose **Set up authenticator**, scan the QR code in an authenticator app, then enter the current six-digit code.
4. Confirm the factor is shown as verified. Remove a factor only when the user has another working sign-in method.

This release adds TOTP enrollment, verification, listing and removal UI. It does **not** yet enforce AAL2 across every sensitive app operation, and it does not provide a GEN Z VID recovery-code screen. Do not describe the entire two-factor login policy as complete until enforcement and recovery are implemented and tested.

## Password and session hardening

- Enable Supabase's leaked-password protection in Authentication → Password Security.
- Review password length, email confirmation, rate limits, CAPTCHA and session lifetime in the Supabase Auth settings.
- The app already exposes password change, local sign-out and sign-out of other refresh-token sessions. Supabase notes that access tokens can remain valid until expiry after other sessions are revoked.
- Never place a Supabase service-role or secret key in browser code. The web client must use a publishable key.

## Provider dependencies

Microsoft, Apple, SMS and phone authentication require their provider credentials, redirect configuration and (for SMS) a configured messaging provider. The repository must not mark those methods complete merely because a button or placeholder is visible.
