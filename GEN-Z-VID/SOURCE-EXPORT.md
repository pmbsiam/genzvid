# GEN Z VID — Full source export, saved version 57

This archive contains all 375 tracked files from the original Sites source repository at commit `d974d3d3c3defcde89d822d4bda678a19fdda17c`.
The application source files have not been rewritten or reconstructed from the public website.

Original site: https://gen-z-vid-supabase.mirpurentertainmentn.chatgpt.site/
Current live domain recorded by Sites: https://genzvid.pmbsiamofficial.com

## Contents

- `web/`: editable frontend JavaScript, HTML, CSS, PWA files, icons and vendored client libraries.
- `backend/`: supplied SQL schema/migrations and source for media, upload, Telegram and Agora services.
- `worker/`: HTTP routing and security-header source.
- `scripts/`: build, artifact validation and feature-report tooling.
- `dist/`: the saved production build, including the self-contained HTTP Worker.
- `tests/`: the source repository's regression tests and fixtures.
- `docs/`: requirements, feature catalogue/status and implementation notes.
- `reference/`: retained Firebase/server reference files.
- `android-integration/`: integration notes; this is not a complete native Android or Windows wrapper project.
- Root package manifests/lockfiles, README, migration audit and Sites hosting manifest.

## Build

Use a current Node.js release compatible with `import.meta.dirname` (Node 22 or 24) and npm.
From this archive's `GEN-Z-VID/` directory, run:

```sh
npm ci
npm run build
node scripts/validate-artifact.mjs
node tests/http-worker.mjs
```

For tests requiring separate test dependencies:

```sh
npm ci --prefix tests
node tests/pwa-platform.mjs
```

Read the original `README.md` and `backend/SECURITY-FOLLOWUP.md` before backend deployment. Existing deployment and security limitations recorded in those documents remain applicable. SQL files describe the saved source; this export does not assert that every script is applied to production.

## Export verification

- Source HEAD matches the version-57 saved commit exactly; the checkout is clean.
- All 375 source-controlled files are included and byte-checked against `SOURCE-MANIFEST.sha256`.
- The existing generated Worker parses as ESM and exports `default.fetch`.
- The existing HTTP Worker regression checks passed (routing, public assets, security headers and legal/embed routes).
- The PWA regression was not run to completion because its `jsdom` test dependency is not installed in the export environment. The full application, live uploads, calls and database were not end-to-end tested during this source export.

## Source versus runtime data

This is a source-code export, not a live database, Auth-user, storage or private-message backup. User-uploaded videos/images and externally hosted media are not copied here. Runtime server secrets, service-role credentials, passwords and Git access credentials are not included. Existing browser-public project configuration is retained in the source. External backend services still need their separate runtime configuration to operate elsewhere.

The source includes its original Sites hosting identity for provenance. Importing this code to GitHub does not automatically publish a new deployment or copy production data.
