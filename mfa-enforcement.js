export async function inspectMfaSession(client) {
  const [{ data: assurance, error: assuranceError }, { data: factors, error: factorError }] = await Promise.all([
    client.auth.mfa.getAuthenticatorAssuranceLevel(),
    client.auth.mfa.listFactors(),
  ]);
  if (assuranceError) throw assuranceError;
  if (factorError) throw factorError;
  const verified = [...(factors?.totp || []), ...(factors?.phone || [])]
    .filter((factor) => factor?.status === "verified");
  return {
    currentLevel: assurance?.currentLevel || "aal1",
    nextLevel: assurance?.nextLevel || "aal1",
    verifiedFactors: verified,
    required: verified.length > 0 && assurance?.currentLevel !== "aal2",
  };
}

export async function verifyMfaChallenge(client, factorId, code) {
  const token = String(code ?? "").trim();
  if (!factorId) throw new Error("Choose a verified authenticator.");
  if (!/^\d{6}$/.test(token)) throw new Error("Enter the current six-digit authenticator code.");
  const { data: challenge, error: challengeError } = await client.auth.mfa.challenge({ factorId });
  if (challengeError) throw challengeError;
  if (!challenge?.id) throw new Error("Could not create an authenticator challenge.");
  const { data, error } = await client.auth.mfa.verify({
    factorId,
    challengeId: challenge.id,
    code: token,
  });
  if (error) throw error;
  const { error: refreshError } = await client.auth.refreshSession();
  if (refreshError) throw refreshError;
  const state = await inspectMfaSession(client);
  if (state.currentLevel !== "aal2") throw new Error("The session did not reach AAL2. Try a fresh code.");
  return { data, state };
}

export function mountMfaChallenge(container, client, { onVerified = () => location.reload() } = {}) {
  const panel = document.createElement("section");
  panel.className = "mfa-login-gate";
  panel.setAttribute("aria-labelledby", "mfa-login-title");
  const title = document.createElement("h1");
  title.id = "mfa-login-title";
  title.textContent = "Verify your identity";
  const description = document.createElement("p");
  description.textContent = "This account has an authenticator enabled. Complete the second step before opening GEN Z VID.";
  const status = document.createElement("p");
  status.setAttribute("role", "status");
  status.setAttribute("aria-live", "polite");
  const form = document.createElement("form");
  const factorLabel = document.createElement("label");
  factorLabel.textContent = "Authenticator";
  const factorSelect = document.createElement("select");
  factorSelect.required = true;
  factorLabel.append(factorSelect);
  const codeLabel = document.createElement("label");
  codeLabel.textContent = "Six-digit code";
  const code = document.createElement("input");
  code.type = "text";
  code.inputMode = "numeric";
  code.autocomplete = "one-time-code";
  code.pattern = "[0-9]{6}";
  code.maxLength = 6;
  code.required = true;
  code.placeholder = "123456";
  codeLabel.append(code);
  const submit = document.createElement("button");
  submit.type = "submit";
  submit.textContent = "Verify and continue";
  form.append(factorLabel, codeLabel, submit);
  panel.append(title, description, status, form);
  container.replaceChildren(panel);
  let busy = false;
  let factorCount = 0;

  async function load() {
    submit.disabled = true;
    status.textContent = "Checking your authenticator…";
    try {
      const state = await inspectMfaSession(client);
      factorSelect.replaceChildren();
      for (const factor of state.verifiedFactors) {
        const option = document.createElement("option");
        option.value = factor.id;
        option.textContent = factor.friendly_name || (factor.factor_type === "phone" ? "Phone authenticator" : "Authenticator app");
        factorSelect.append(option);
      }
      factorCount = state.verifiedFactors.length;
      if (!state.required) {
        status.textContent = "Your session is verified. Continuing…";
        onVerified();
        return;
      }
      if (!factorCount) {
        status.textContent = "No verified factor is available. Contact support or use a backup authenticator registered on your account.";
        return;
      }
      status.textContent = "Enter the current code from your authenticator app.";
      submit.disabled = false;
      code.focus();
    } catch {
      status.textContent = "Security verification is unavailable. Your account remains locked; retry when connected.";
    }
  }

  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    if (busy || !form.reportValidity() || !factorCount) return;
    busy = true;
    submit.disabled = true;
    status.textContent = "Verifying…";
    try {
      await verifyMfaChallenge(client, factorSelect.value, code.value);
      status.textContent = "Verified. Opening your account…";
      onVerified();
    } catch (error) {
      status.textContent = error?.message || "The code was not accepted. Try the latest code.";
      code.select();
    } finally {
      busy = false;
      submit.disabled = false;
    }
  });
  load();
  return () => panel.remove();
}
