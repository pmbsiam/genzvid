export function getVerifiedMfaFactors(data) {
  return [...(Array.isArray(data?.totp) ? data.totp : []), ...(Array.isArray(data?.phone) ? data.phone : [])]
    .filter((factor) => factor.status === "verified" && factor.id && ["totp", "phone"].includes(factor.factor_type || (factor.phone ? "phone" : "totp")));
}

export async function startMfaChallenge(client, factorId) {
  if (!factorId) throw new Error("Choose a verified authentication factor.");
  const { data, error } = await client.auth.mfa.challenge({ factorId });
  if (error) throw error;
  if (!data?.id) throw new Error("The MFA challenge could not be started.");
  return data.id;
}

export async function verifyMfaLogin(client, { factorId, challengeId, code }) {
  const token = String(code ?? "").trim();
  if (!factorId || !challengeId) throw new Error("Start an authenticator challenge first.");
  if (!/^\d{6}$/.test(token)) throw new Error("Enter the six-digit verification code.");
  const { error } = await client.auth.mfa.verify({ factorId, challengeId, code: token });
  if (error) throw error;
  const { error: refreshError } = await client.auth.refreshSession();
  if (refreshError) throw refreshError;
  const { data, error: assuranceError } = await client.auth.mfa.getAuthenticatorAssuranceLevel();
  if (assuranceError) throw assuranceError;
  if (data?.currentLevel !== "aal2") throw new Error("Verification succeeded, but this session has not reached AAL2.");
  return data;
}

export function mountMfaLoginGate(container, client, onSuccess) {
  const section = document.createElement("section");
  section.className = "mfa-login-gate";
  const heading = document.createElement("h1");
  heading.textContent = "Verify it's you";
  const intro = document.createElement("p");
  intro.textContent = "This account has multi-factor authentication enabled. Verify a second factor to continue to GEN Z VID.";
  const status = document.createElement("p");
  status.setAttribute("role", "status");
  status.setAttribute("aria-live", "polite");
  const selectLabel = document.createElement("label");
  selectLabel.textContent = "Authentication method";
  const select = document.createElement("select");
  selectLabel.append(select);
  const input = document.createElement("input");
  input.inputMode = "numeric";
  input.autocomplete = "one-time-code";
  input.pattern = "[0-9]{6}";
  input.maxLength = 6;
  input.required = true;
  input.placeholder = "Six-digit code";
  input.setAttribute("aria-label", "Six-digit multi-factor code");
  const form = document.createElement("form");
  const submit = document.createElement("button");
  submit.type = "submit";
  submit.textContent = "Verify and continue";
  const resend = document.createElement("button");
  resend.type = "button";
  resend.textContent = "Send a new code";
  const signOut = document.createElement("button");
  signOut.type = "button";
  signOut.textContent = "Sign out";
  form.append(input, submit, resend);
  section.append(heading, intro, status, selectLabel, form, signOut);
  container.replaceChildren(section);
  let factors = [];
  let challengeId = "";
  let busy = false;

  async function challenge() {
    const factor = factors.find((item) => item.id === select.value);
    if (!factor) throw new Error("No verified MFA factor is available. Contact support to recover this account.");
    status.textContent = factor.factor_type === "phone" ? "Sending a verification code…" : "Preparing authenticator challenge…";
    challengeId = await startMfaChallenge(client, factor.id);
    input.value = "";
    status.textContent = factor.factor_type === "phone"
      ? "A verification code was sent to your registered phone."
      : "Open your authenticator app and enter its current six-digit code.";
    input.focus();
  }

  select.addEventListener("change", () => {
    if (busy) return;
    challenge().catch((error) => { status.textContent = error?.message || "Could not start MFA challenge."; });
  });
  resend.addEventListener("click", async () => {
    if (busy) return;
    busy = true;
    resend.disabled = true;
    try { await challenge(); }
    catch (error) { status.textContent = error?.message || "Could not resend MFA challenge."; }
    finally { busy = false; resend.disabled = false; }
  });
  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    if (busy || !form.reportValidity()) return;
    busy = true;
    submit.disabled = true;
    try {
      await verifyMfaLogin(client, { factorId: select.value, challengeId, code: input.value });
      status.textContent = "MFA verified. Opening your account…";
      await onSuccess?.();
    } catch (error) {
      status.textContent = error?.message || "The code was not accepted. Try again.";
    } finally { busy = false; submit.disabled = false; }
  });
  signOut.addEventListener("click", async () => {
    if (busy) return;
    busy = true;
    signOut.disabled = true;
    try {
      const { error } = await client.auth.signOut({ scope: "local" });
      if (error) throw error;
      location.reload();
    } catch (error) {
      status.textContent = error?.message || "Could not sign out.";
    } finally { busy = false; signOut.disabled = false; }
  });

  (async () => {
    try {
      const { data, error } = await client.auth.mfa.listFactors();
      if (error) throw error;
      factors = getVerifiedMfaFactors(data);
      if (!factors.length) {
        const unsupported = (data?.all ?? []).some((factor) => factor.status === "verified");
        throw new Error(unsupported ? "A verified factor is enrolled, but this app currently supports TOTP and phone verification only. Contact support to use another factor." : "No verified MFA factor was found. Contact support before retrying sign-in.");
      }
      for (const factor of factors) {
        const option = document.createElement("option");
        option.value = factor.id;
        option.textContent = factor.factor_type === "phone"
          ? "Phone " + (factor.phone || "ending in unavailable")
          : (factor.friendly_name || "Authenticator app");
        select.append(option);
      }
      await challenge();
    } catch (error) {
      status.textContent = error?.message || "MFA could not be initialized.";
      submit.disabled = true;
      resend.disabled = true;
    }
  })();
  return () => section.remove();
}
