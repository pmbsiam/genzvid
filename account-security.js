export function normalizeEmail(value) {
  return String(value ?? "").trim().toLowerCase();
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
