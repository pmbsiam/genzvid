# English-only UI and public privacy route

The UI locale is fixed to en-US. Header/settings language controls and Bengali UI strings are removed. Stored language preferences are discarded. Language-query URLs redirect without the query and /bn/ is not a supported route. User-created content and third-party media retain their original language. No Next.js/i18n/Bengali locale JSON files were present in this plain JavaScript app.

The existing policy has an English-only static /privacy-policy route, with the .html alias retained, and links in the app footer and Settings. The policy reflects Telegram uploads and browser downloads; the separate app IMA integration is disabled. The owner has not supplied replacement policy wording yet. Connected custom domain: https://genzvid.pmbsiamofficial.com. genzvid.app is not attached.

The native automatic approval review rejected a production gen-media replacement for error-wording changes. That function was not replaced; client-side error normalization provides English fallback text. Do not deploy the pending security backend files as part of this localization work. No database records, auth rules, storage or Telegram files were changed by this task.

Automated checks cover the English-only assets, stale language preference, removed controls, manifest, dialogs, privacy static routes and routing. Live public HTTP checks must be recorded separately. No US VPN/incognito browser test or Play Console metadata update is claimed.
