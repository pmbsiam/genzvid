const RECOVERY_CODE_COUNT = 10;

export function normalizeRecoveryCode(value) {
  return String(value ?? "").replace(/-/g, "").replace(/\s/g, "").toUpperCase();
}

export async function hashRecoveryCode(value, cryptoProvider = globalThis.crypto) {
  const normalized = normalizeRecoveryCode(value);
  if (!/^[0-9A-F]{32}$/.test(normalized)) throw new Error("Enter a valid 32-character recovery code.");
  if (!cryptoProvider?.subtle?.digest) throw new Error("Secure hashing is unavailable in this browser.");
  const digest = await cryptoProvider.subtle.digest("SHA-256", new TextEncoder().encode(normalized));
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
}

export async function createRecoveryCodes(cryptoProvider = globalThis.crypto) {
  if (!cryptoProvider?.getRandomValues || !cryptoProvider?.subtle?.digest) {
    throw new Error("A secure random generator is required to create recovery codes.");
  }
  const codes = [];
  const hashes = [];
  const seen = new Set();
  while (codes.length < RECOVERY_CODE_COUNT) {
    const bytes = cryptoProvider.getRandomValues(new Uint8Array(16));
    const raw = Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("").toUpperCase();
    if (seen.has(raw)) continue;
    seen.add(raw);
    codes.push(raw.match(/.{1,4}/g).join("-"));
    hashes.push(await hashRecoveryCode(raw, cryptoProvider));
  }
  return { codes, hashes };
}

export async function ensureAal2(client, { code } = {}) {
  const { data: assurance, error: assuranceError } = await client.auth.mfa.getAuthenticatorAssuranceLevel();
  if (assuranceError) throw assuranceError;
  if (assurance?.currentLevel === "aal2") return assurance;
  if (assurance?.nextLevel !== "aal2") throw new Error("A verified authenticator is required before this action.");
  const { data: factorData, error: factorError } = await client.auth.mfa.listFactors();
  if (factorError) throw factorError;
  const factors = Array.isArray(factorData?.totp) ? factorData.totp : [];
  const factor = factors.find((item) => item.status === "verified");
  if (!factor) throw new Error("No verified authenticator is available for this account.");
  const token = String(code ?? "").trim();
  if (!/^\d{6}$/.test(token)) {
    const error = new Error("Enter the current six-digit authenticator code to continue.");
    error.code = "MFA_CHALLENGE_REQUIRED";
    throw error;
  }
  const { data: challenge, error: challengeError } = await client.auth.mfa.challenge({ factorId: factor.id });
  if (challengeError) throw challengeError;
  if (!challenge?.id) throw new Error("Authenticator challenge could not be created.");
  const { error: verifyError } = await client.auth.mfa.verify({ factorId: factor.id, challengeId: challenge.id, code: token });
  if (verifyError) throw verifyError;
  const { error: refreshError } = await client.auth.refreshSession();
  if (refreshError) throw refreshError;
  const { data: refreshed, error: refreshedError } = await client.auth.mfa.getAuthenticatorAssuranceLevel();
  if (refreshedError) throw refreshedError;
  if (refreshed?.currentLevel !== "aal2") throw new Error("Authenticator was verified, but the session has not reached AAL2.");
  return refreshed;
}

export async function saveRecoveryCodes(client, codes) {
  if (!Array.isArray(codes) || codes.length !== RECOVERY_CODE_COUNT) throw new Error("Exactly ten recovery codes are required.");
  const hashes = await Promise.all(codes.map((code) => hashRecoveryCode(code)));
  if (new Set(hashes).size !== RECOVERY_CODE_COUNT) throw new Error("Recovery code collision detected. Generate a new set.");
  const { data, error } = await client.rpc("genzvid_replace_recovery_codes", { p_hashes: hashes });
  if (error) throw error;
  if (Number(data) !== RECOVERY_CODE_COUNT) throw new Error("The server did not save all recovery codes.");
  return RECOVERY_CODE_COUNT;
}

export async function consumeRecoveryCode(client, code) {
  const hash = await hashRecoveryCode(code);
  const { data, error } = await client.rpc("genzvid_consume_recovery_code", { p_code_hash: hash });
  if (error) throw error;
  return data === true;
}


export function mountRecoveryCodes(container, { client, getUser, toast = () => {} }) {
  const panel = document.createElement("section");
  panel.className = "account-recovery-panel";
  const heading = document.createElement("h3");
  heading.textContent = "Recovery codes";
  const description = document.createElement("p");
  description.textContent = "Create ten one-time backup codes while your session has AAL2. Codes are shown once; only their SHA-256 hashes are stored.";
  const status = document.createElement("p");
  status.setAttribute("role", "status");
  status.setAttribute("aria-live", "polite");
  const totp = document.createElement("input");
  totp.inputMode = "numeric";
  totp.autocomplete = "one-time-code";
  totp.maxLength = 6;
  totp.pattern = "[0-9]{6}";
  totp.placeholder = "Current 6-digit authenticator code";
  totp.setAttribute("aria-label", "Current authenticator code");
  const generate = document.createElement("button");
  generate.type = "button";
  generate.textContent = "Generate / replace recovery codes";
  const codeList = document.createElement("ol");
  codeList.className = "account-recovery-code-list";
  const recovery = document.createElement("input");
  recovery.autocomplete = "off";
  recovery.spellcheck = false;
  recovery.placeholder = "Enter a one-time recovery code";
  recovery.setAttribute("aria-label", "One-time recovery code");
  const consume = document.createElement("button");
  consume.type = "button";
  consume.textContent = "Use recovery code";
  const consumeHelp = document.createElement("p");
  consumeHelp.textContent = "Using a recovery code consumes it once. It does not itself elevate the session to AAL2; register and verify a new authenticator afterwards.";
  panel.append(heading, description, status, totp, generate, codeList, recovery, consume, consumeHelp);
  container.append(panel);

  let busy = false;
  generate.addEventListener("click", async () => {
    if (busy || !getUser?.()?.uid) return;
    busy = true;
    generate.disabled = true;
    try {
      await ensureAal2(client, { code: totp.value });
      const result = await createRecoveryCodes();
      await saveRecoveryCodes(client, result.codes);
      codeList.replaceChildren();
      for (const code of result.codes) {
        const item = document.createElement("li");
        const value = document.createElement("code");
        value.textContent = code;
        item.append(value);
        codeList.append(item);
      }
      totp.value = "";
      status.textContent = "Ten recovery codes saved. Copy or print them now; they will not be shown again.";
      toast("Recovery codes generated. Store them somewhere safe.");
    } catch (error) {
      status.textContent = error?.message || "Recovery codes could not be generated.";
    } finally { busy = false; generate.disabled = false; }
  });

  consume.addEventListener("click", async () => {
    if (busy || !getUser?.()?.uid) return;
    busy = true;
    consume.disabled = true;
    try {
      const accepted = await consumeRecoveryCode(client, recovery.value);
      recovery.value = "";
      status.textContent = accepted
        ? "Recovery code accepted and consumed. Register and verify a new authenticator to restore AAL2."
        : "That recovery code is invalid or has already been used.";
    } catch (error) {
      status.textContent = error?.message || "Recovery code could not be checked.";
    } finally { busy = false; consume.disabled = false; }
  });
  return () => panel.remove();
}
