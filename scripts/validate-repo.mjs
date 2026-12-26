import fs from "node:fs";
import path from "node:path";
import { spawnSync } from "node:child_process";

const root = process.cwd();
const failures = [];
const checked = [];

function fail(message) { failures.push(message); }
function exists(relativePath) {
  return fs.existsSync(path.join(root, relativePath.replace(/^\//, "")));
}

for (const required of ["index.html", "features.html", "manifest.json", "sw.js", "offline.html", "offline.css", "accessibility.css", "accessibility.js", "accessibility-core.mjs", "tests/accessibility.test.mjs", "service-status.html", "service-status.js", "service-status-core.mjs", "tests/service-status.test.mjs", "camera-capture.js", "camera-capture-core.mjs", "tests/camera-capture.test.mjs", "post-formatting.mjs", "tests/post-formatting.test.mjs", "share-links.mjs", "tests/share-links.test.mjs", "room-invites.mjs", "tests/room-invites.test.mjs", "moderation-core.mjs", "tests/moderation-core.test.mjs", "offline-cache-core.mjs", "offline-status.js", "offline-status.css", "precache-manifest.json", "tests/offline-cache.test.mjs", "realtime-sync.mjs", "tests/realtime-sync.test.mjs", "session-management.mjs", "tests/session-management.test.mjs", "audience-region.mjs", "tests/audience-region.test.mjs", "audience-analytics.mjs", "tests/audience-analytics.test.mjs", "close-friends-core.mjs", "tests/close-friends-core.test.mjs", "mention-core.mjs", "tests/mention-core.test.mjs", "account-security.js", "account-security.css", "account-hardening.js", "account-hardening.css", "profile-privacy.js", "profile-privacy.css", "mfa-login-gate.js", "mfa-login-gate.css", "account-lifecycle.js", "account-lifecycle.css", "supabase/functions/genzvid-account-lifecycle/index.ts", "supabase/migrations/20261226000000_account_security_profile_lifecycle.sql", "supabase/migrations/20261226120400_permanent_account_deletion_worker.sql", "supabase/migrations/20261226121000_add_deletion_worker_token_verifier.sql", "supabase/migrations/20261226121500_revoke_legacy_telegram_asset_tickets_on_deletion.sql", "supabase/migrations/20261226121800_fix_legacy_telegram_ticket_parser.sql", "supabase/migrations/20261226122100_support_urlencoded_legacy_tickets_and_safe_document_prefixes.sql", "supabase/functions/genzvid-account-deletion-worker/index.ts", "supabase/functions/genzvid-account-deletion-worker/core.mjs", "supabase/functions/gen-telegram/gateway.mjs", "supabase/functions/gen-upload/gateway.mjs", "supabase/scripts/enable-account-deletion-worker.sql", "tests/account-deletion-worker.test.mjs", "tests/e2e/mfa.html", "tests/e2e/mfa.spec.mjs", ".github/workflows/auth-e2e.yml"]) {
  if (!exists(required)) fail(`Missing required PWA file: ${required}`);
  else checked.push(required);
}

const index = fs.readFileSync(path.join(root, "index.html"), "utf8");
for (const match of index.matchAll(/(?:src|href)=["'](\/[^"'?#]+)(?:\?[^"']*)?["']/g)) {
  const asset = match[1];
  if (/\.(?:css|js|png|jpe?g|svg|webp|ico|woff2?|json)$/i.test(asset) && !exists(asset)) {
    fail(`index.html references missing local asset: ${asset}`);
  }
}

const manifest = JSON.parse(fs.readFileSync(path.join(root, "manifest.json"), "utf8"));
if (!manifest.name || !manifest.start_url || !Array.isArray(manifest.icons)) fail("manifest.json is missing required PWA metadata.");
for (const icon of manifest.icons) {
  if (!icon.src || !exists(icon.src)) fail(`PWA icon does not exist: ${icon.src}`);
}
checked.push("manifest.json and declared icons");

const featureHtml = fs.readFileSync(path.join(root, "features.html"), "utf8");
const articles = [...featureHtml.matchAll(/<article\b(?=[^>]*\bdata-feature\b)([^>]*)>/g)];
const featureIds = [];
const statuses = new Set(["Implemented", "In Progress", "Not Started"]);
const counts = Object.create(null);
for (const article of articles) {
  const attrs = article[1];
  const id = attrs.match(/\bid=["']feature-(\d+)["']/)?.[1];
  const status = attrs.match(/\bdata-status=["']([^"']+)["']/)?.[1];
  if (!id) fail("A tracked feature card is missing its stable feature-N id.");
  else featureIds.push(id);
  if (!statuses.has(status)) fail(`Unknown or missing feature status: ${status ?? "(missing)"}`);
  counts[status] = (counts[status] || 0) + 1;
}
if (articles.length === 0) fail("No tracked feature cards were found in features.html.");
if (new Set(featureIds).size !== featureIds.length) fail("Duplicate feature card IDs found in features.html.");
checked.push(`${articles.length} feature cards (Implemented ${counts["Implemented"] || 0}, In Progress ${counts["In Progress"] || 0}, Not Started ${counts["Not Started"] || 0})`);

function walk(dir) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if ([".git", "node_modules"].includes(entry.name)) continue;
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) walk(full);
    else if (entry.isFile() && (entry.name.endsWith(".js") || entry.name.endsWith(".mjs"))) {
      const source = fs.readFileSync(full, "utf8");
      const result = spawnSync(process.execPath, ["--check", "--input-type=module"], { input: source, encoding: "utf8" });
      if (result.status !== 0) fail(`JavaScript syntax error in ${path.relative(root, full)}: ${(result.stderr || result.stdout).trim().slice(-1500)}`);
      else checked.push(`syntax: ${path.relative(root, full)}`);
    }
  }
}
walk(root);

if (failures.length) {
  console.error("GEN Z VID repository validation FAILED");
  for (const failure of failures) console.error(`- ${failure}`);
  process.exitCode = 1;
} else {
  console.log("GEN Z VID repository validation PASSED");
  console.log(`Validated ${checked.length} checks/files.`);
  for (const item of checked) console.log(`- ${item}`);
}
