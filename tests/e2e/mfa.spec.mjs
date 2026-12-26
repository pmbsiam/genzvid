import { chromium } from "playwright";
import * as OTPAuth from "otpauth";
import { createServer } from "node:http";
import { createReadStream, existsSync, statSync } from "node:fs";
import { extname, resolve, sep } from "node:path";

const required = ["E2E_SUPABASE_URL","E2E_SUPABASE_ANON_KEY","E2E_MFA_EMAIL","E2E_MFA_PASSWORD","E2E_TOTP_SECRET","E2E_RECOVERY_CODE"];
for (const key of required) if (!process.env[key]) throw new Error(`Missing required E2E secret: ${key}`);

const root = resolve(".");
const mime = { ".html":"text/html; charset=utf-8",".js":"text/javascript; charset=utf-8",".mjs":"text/javascript; charset=utf-8",".css":"text/css; charset=utf-8",".json":"application/json" };
const server = createServer((request,response) => {
  const pathname = decodeURIComponent(new URL(request.url,"http://127.0.0.1").pathname);
  const file = resolve(root, "." + pathname);
  if (!file.startsWith(root + sep) || !existsSync(file) || !statSync(file).isFile()) {
    response.writeHead(404); response.end("Not found"); return;
  }
  response.writeHead(200, { "Content-Type": mime[extname(file)] || "application/octet-stream", "Cache-Control":"no-store" });
  createReadStream(file).pipe(response);
});
await new Promise((resolveListen) => server.listen(4173,"127.0.0.1",resolveListen));
const browser = await chromium.launch({ headless: true });
const config = { url: process.env.E2E_SUPABASE_URL, key: process.env.E2E_SUPABASE_ANON_KEY };
const totpFor = (secret) => new OTPAuth.TOTP({
  issuer: "GEN Z VID E2E",
  label: process.env.E2E_MFA_EMAIL,
  algorithm: "SHA1",
  digits: 6,
  period: 30,
  secret: OTPAuth.Secret.fromBase32(secret.replace(/\\s/g,"").toUpperCase()),
});
async function openGate() {
  const context = await browser.newContext();
  const page = await context.newPage();
  await page.addInitScript((value) => { window.__E2E_CONFIG__ = value; }, config);
  await page.goto("http://127.0.0.1:4173/tests/e2e/mfa.html");
  await page.locator("#email").fill(process.env.E2E_MFA_EMAIL);
  await page.locator("#password").fill(process.env.E2E_MFA_PASSWORD);
  await page.getByRole("button", { name:"Sign in to test account" }).click();
  await page.waitForSelector(".mfa-login-gate", { timeout:30000 });
  return { context, page };
}
try {
  {
    const { context, page } = await openGate();
    await page.waitForFunction(() => /authenticator app|verification code was sent/i.test(document.querySelector(".mfa-login-gate [role=status]")?.textContent || ""), { timeout:30000 });
    const code = totpFor(process.env.E2E_TOTP_SECRET).generate();
    await page.getByLabel("Six-digit multi-factor code").fill(code);
    await page.getByRole("button", { name:"Verify and continue" }).click();
    await page.waitForFunction(() => document.body.dataset.result === "pass", { timeout:30000 });
    await context.close();
  }
  {
    const { context, page } = await openGate();
    await page.getByRole("button", { name:"Use recovery code and set up a new authenticator" }).click();
    const recovery = page.getByLabel("One-time recovery code");
    await recovery.fill(process.env.E2E_RECOVERY_CODE);
    await page.getByRole("button", { name:"Use recovery code and set up a new authenticator" }).click();
    await page.waitForFunction(() => {
      const code = document.querySelector(".mfa-login-gate code");
      return code && !code.hidden && code.textContent.includes("Manual setup key:");
    }, { timeout:30000 });
    const manualKey = (await page.locator(".mfa-login-gate code").textContent()).replace("Manual setup key:","").trim();
    const code = totpFor(manualKey).generate();
    await page.getByLabel("Six-digit multi-factor code").fill(code);
    await page.getByRole("button", { name:"Verify new authenticator" }).click();
    await page.waitForFunction(() => document.body.dataset.result === "pass", { timeout:30000 });
    await context.close();
  }
  process.stdout.write("PASS: live Supabase MFA challenge and one-time recovery/re-enrollment browser E2E completed.\n");
} finally {
  await browser.close();
  await new Promise((resolveClose) => server.close(resolveClose));
}
