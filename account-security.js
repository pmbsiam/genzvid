import { ensureAal2 } from "./account-hardening.js?v=71c75e4b85dc6b3c";
export function normalizeEmail(value) {
  const email = String(value ?? "").trim();
  const separator = email.lastIndexOf("@");
  return separator > 0 ? email.slice(0, separator) + "@" + email.slice(separator + 1).toLowerCase() : email;
}

export function isValidEmailOtp(value) {
  return /^\d{6}$/.test(String(value ?? "").trim());
}

export function listTotpFactors(data) {
  const all = Array.isArray(data?.all) ? data.all : Array.isArray(data?.totp) ? data.totp : [];
  return all.filter((factor) => factor?.factor_type === "totp" || factor?.factorType === "totp");
}

export async function loadTotpFactors(client) {
  const { data, error } = await client.auth.mfa.listFactors();
  if (error) throw error;
  return listTotpFactors(data);
}

export async function beginTotpEnrollment(client, friendlyName = "GEN Z VID authenticator") {
  const { data, error } = await client.auth.mfa.enroll({
    factorType: "totp",
    friendlyName,
  });
  if (error) throw error;
  if (!data?.id || !data?.totp?.qr_code || !data?.totp?.secret) {
    throw new Error("Supabase did not return a complete authenticator enrollment.");
  }
  return {
    id: data.id,
    qrCode: data.totp.qr_code,
    secret: data.totp.secret,
    uri: data.totp.uri || "",
  };
}

export async function verifyTotpEnrollment(client, factorId, code) {
  const token = String(code ?? "").trim();
  if (!factorId) throw new Error("Authenticator factor is missing.");
  if (!isValidEmailOtp(token)) throw new Error("Enter the six-digit authenticator code.");
  const { data: challenge, error: challengeError } = await client.auth.mfa.challenge({ factorId });
  if (challengeError) throw challengeError;
  if (!challenge?.id) throw new Error("Supabase did not create an authenticator challenge.");
  const { data, error } = await client.auth.mfa.verify({
    factorId,
    challengeId: challenge.id,
    code: token,
  });
  if (error) throw error;
  return data;
}

export async function removeTotpFactor(client, factorId) {
  if (!factorId) throw new Error("Authenticator factor is missing.");
  const { error } = await client.auth.mfa.unenroll({ factorId });
  if (error) throw error;
}

export function mountSecuritySettings(container, { client, getUser, toast, confirm }) {
  const panel = document.createElement("section");
  panel.className = "account-security-panel";
  const heading = document.createElement("h3");
  heading.textContent = "Two-factor authentication";
  const description = document.createElement("p");
  description.textContent = "Connect an authenticator app such as Google Authenticator, 1Password or Apple Passwords. Your secret is shown only during setup.";
  const status = document.createElement("p");
  status.setAttribute("role", "status");
  status.setAttribute("aria-live", "polite");
  const factors = document.createElement("div");
  const mfaCode = document.createElement("input");
  mfaCode.inputMode = "numeric";
  mfaCode.autocomplete = "one-time-code";
  mfaCode.maxLength = 6;
  mfaCode.pattern = "[0-9]{6}";
  mfaCode.placeholder = "Current authenticator code for security changes";
  mfaCode.setAttribute("aria-label", "Current authenticator code");
  const actions = document.createElement("div");
  actions.className = "settings-action-row";
  const add = document.createElement("button");
  add.type = "button";
  add.textContent = "Set up authenticator";
  actions.append(add);
  panel.append(heading, description, status, mfaCode, factors, actions);
  container.append(panel);

  let enrollment = null;
  let busy = false;
  const currentUser = () => Boolean(getUser()?.uid);
  const setStatus = (message) => { status.textContent = message; };
  const button = (label, action) => {
    const control = document.createElement("button");
    control.type = "button";
    control.textContent = label;
    control.addEventListener("click", async () => {
      if (busy) return;
      busy = true;
      control.disabled = true;
      try { await action(); }
      catch (error) { setStatus(error?.message || "Security action failed. Please retry."); }
      finally { busy = false; control.disabled = false; }
    });
    return control;
  };

  async function refresh() {
    if (!currentUser()) return;
    setStatus("Loading authenticator settings…");
    try {
      const [items, assurance] = await Promise.all([
        loadTotpFactors(client),
        client.auth.mfa.getAuthenticatorAssuranceLevel?.(),
      ]);
      if (!panel.isConnected || !currentUser()) return;
      factors.replaceChildren();
      for (const factor of items) {
        const row = document.createElement("div");
        row.className = "account-security-factor";
        const label = document.createElement("span");
        label.textContent = (factor.friendly_name || "Authenticator app") + " · " + (factor.status || "unknown");
        row.append(label);
        if (factor.status === "verified") {
          row.append(button("Remove", async () => {
            if (!await confirm("Remove this authenticator from your account? You may lose the second factor on this account.")) return;
            await ensureAal2(client, { code: mfaCode.value });
            await removeTotpFactor(client, factor.id);
            mfaCode.value = "";
            enrollment = null;
            await refresh();
            toast("Authenticator removed.");
          }));
        } else {
          row.append(button("Remove pending setup", async () => {
            if (!await confirm("Cancel this incomplete authenticator setup?")) return;
            await removeTotpFactor(client, factor.id);
            enrollment = null;
            await refresh();
          }));
        }
        factors.append(row);
      }
      const level = assurance?.data?.currentLevel || "unknown";
      setStatus(items.some((item) => item.status === "verified")
        ? "Authenticator registered · current session assurance: " + level
        : "No verified authenticator is connected.");
      add.disabled = items.length >= 10;
      add.textContent = items.some((item) => item.status === "verified") ? "Add backup authenticator" : "Set up authenticator";
    } catch {
      setStatus("Authenticator settings could not be loaded. Check your connection and retry.");
    }
  }

  function showEnrollment(data) {
    const setup = document.createElement("div");
    setup.className = "account-security-enrollment";
    const title = document.createElement("h4");
    title.textContent = "Scan this QR code";
    const note = document.createElement("p");
    note.textContent = "Add GEN Z VID to your authenticator app, then enter the current six-digit code.";
    const qr = document.createElement("img");
    qr.alt = "Authenticator setup QR code";
    qr.width = 190;
    qr.height = 190;
    qr.referrerPolicy = "no-referrer";
    qr.src = /^data:image\/svg\+xml(?:;|,)/i.test(data.qrCode)
      ? data.qrCode
      : /^<svg[\s>]/i.test(data.qrCode)
        ? "data:image/svg+xml;charset=utf-8," + encodeURIComponent(data.qrCode)
        : "";
    const secretLabel = document.createElement("p");
    secretLabel.textContent = "Manual setup key (keep private):";
    const secret = document.createElement("code");
    secret.textContent = data.secret;
    const form = document.createElement("form");
    const input = document.createElement("input");
    input.type = "text";
    input.inputMode = "numeric";
    input.autocomplete = "one-time-code";
    input.pattern = "[0-9]{6}";
    input.maxLength = 6;
    input.required = true;
    input.setAttribute("aria-label", "Six-digit authenticator code");
    input.placeholder = "123456";
    const verify = document.createElement("button");
    verify.type = "submit";
    verify.textContent = "Verify and enable";
    const cancel = document.createElement("button");
    cancel.type = "button";
    cancel.textContent = "Cancel setup";
    cancel.addEventListener("click", async () => {
      if (busy) return;
      busy = true;
      cancel.disabled = true;
      try {
        await removeTotpFactor(client, data.id);
        enrollment = null;
        setup.remove();
        setStatus("Authenticator setup cancelled.");
        await refresh();
      } catch (error) {
        setStatus(error?.message || "Could not cancel authenticator setup.");
      } finally { busy = false; cancel.disabled = false; }
    });
    form.append(input, verify, cancel);
    form.addEventListener("submit", async (event) => {
      event.preventDefault();
      if (!form.reportValidity() || busy) return;
      busy = true;
      verify.disabled = true;
      try {
        await verifyTotpEnrollment(client, data.id, input.value);
        enrollment = null;
        setup.remove();
        await refresh();
        toast("Two-factor authenticator enabled.");
      } catch (error) {
        setStatus(error?.message || "Authenticator code was not accepted. Try the current code.");
      } finally { busy = false; verify.disabled = false; }
    });
    setup.append(title, note);
    if (qr.src) setup.append(qr);
    setup.append(secretLabel, secret, form);
    factors.replaceChildren(setup);
    setStatus("Authenticator setup is pending. Verify a code to enable it.");
  }

  add.addEventListener("click", async () => {
    if (busy || !currentUser()) return;
    busy = true;
    add.disabled = true;
    try {
      enrollment = await beginTotpEnrollment(client);
      if (!panel.isConnected || !currentUser()) return;
      showEnrollment(enrollment);
    } catch (error) {
      setStatus(error?.message || "Could not start authenticator setup.");
    } finally { busy = false; add.disabled = false; }
  });

  refresh();
  return () => panel.remove();
}

export async function sendEmailOtp(client, email) {
  const address = normalizeEmail(email);
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(address)) throw new Error("Enter a valid email address.");
  const { error } = await client.auth.signInWithOtp({
    email: address,
    options: { shouldCreateUser: false },
  });
  if (error) throw error;
}

export async function verifyEmailOtp(client, email, code, type = "email") {
  const address = normalizeEmail(email);
  const token = String(code ?? "").trim();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(address)) throw new Error("Enter a valid email address.");
  if (!isValidEmailOtp(token)) throw new Error("Enter the six-digit email code.");
  if (!["email", "signup"].includes(type)) throw new Error("Unsupported email verification type.");
  const { data, error } = await client.auth.verifyOtp({
    email: address,
    token,
    type,
  });
  if (error) throw error;
  return data;
}
