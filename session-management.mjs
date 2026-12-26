export async function signOutOtherSessions(auth) {
  if (!auth?.signOut) throw new Error("Authentication session manager is unavailable.");
  const { error } = await auth.signOut({ scope: "others" });
  if (error) throw error;
  return true;
}

export async function signOutLocalSession(auth) {
  if (!auth?.signOut) throw new Error("Authentication session manager is unavailable.");
  const { error } = await auth.signOut({ scope: "local" });
  if (error) throw error;
  return true;
}
