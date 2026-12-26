import { ensureAal2 } from "./account-hardening.js?v=71c75e4b85dc6b3c";
export const PROFILE_VISIBILITIES = ["private", "channel_viewers"];

export const PROFILE_RELATIONSHIPS = [
  ["single", "Single"],
  ["in_relationship", "In a relationship"],
  ["married", "Married"],
  ["complicated", "It's complicated"],
];

export function validBirthday(month, day) {
  const m = Number(month), d = Number(day);
  if (!Number.isInteger(m) || !Number.isInteger(d) || m < 1 || m > 12 || d < 1) return false;
  return d <= new Date(Date.UTC(2024, m, 0)).getUTCDate();
}

export function createProfilePrivacyApi(client) {
  async function saveOwnedRow(table, channelId, ownerUid, insertValues, updateValues, returning) {
    const { data: updated, error: updateError } = await client.from(table)
      .update({ ...updateValues, updated_at: new Date().toISOString() })
      .eq("channel_id", channelId)
      .select(returning)
      .maybeSingle();
    if (updateError) throw updateError;
    if (updated) return updated;

    const { data: inserted, error: insertError } = await client.from(table)
      .insert({ channel_id: channelId, owner_uid: ownerUid, ...insertValues })
      .select(returning)
      .single();
    if (insertError) throw insertError;
    return inserted;
  }

  return {
    async load(channelId) {
      if (!channelId) throw new Error("Choose a channel to load profile privacy.");
      const [birthdayResult, relationshipResult] = await Promise.all([
        client.from("genzvid_profile_birthdays")
          .select("birth_month,birth_day,visibility")
          .eq("channel_id", channelId)
          .maybeSingle(),
        client.from("genzvid_profile_relationships")
          .select("relationship_status,visibility")
          .eq("channel_id", channelId)
          .maybeSingle(),
      ]);
      if (birthdayResult.error) throw birthdayResult.error;
      if (relationshipResult.error) throw relationshipResult.error;
      return { birthday: birthdayResult.data || null, relationship: relationshipResult.data || null };
    },
    async saveBirthday({ channelId, ownerUid, month, day, visibility }) {
      const m = Number(month);
      const d = Number(day);
      if (!channelId || !ownerUid || !validBirthday(m, d)) throw new Error("Enter a valid birthday month and day.");
      if (!PROFILE_VISIBILITIES.includes(visibility)) throw new Error("Choose a valid birthday visibility.");
      return saveOwnedRow(
        "genzvid_profile_birthdays", channelId, ownerUid,
        { birth_month: m, birth_day: d, visibility },
        { birth_month: m, birth_day: d, visibility },
        "birth_month,birth_day,visibility"
      );
    },
    async saveRelationship({ channelId, ownerUid, relationshipStatus, visibility }) {
      if (!channelId || !ownerUid || !PROFILE_RELATIONSHIPS.some(([value]) => value === relationshipStatus)) throw new Error("Choose a valid relationship status.");
      if (!PROFILE_VISIBILITIES.includes(visibility)) throw new Error("Choose a valid relationship visibility.");
      return saveOwnedRow(
        "genzvid_profile_relationships", channelId, ownerUid,
        { relationship_status: relationshipStatus, visibility },
        { relationship_status: relationshipStatus, visibility },
        "relationship_status,visibility"
      );
    },
  };
}

export function mountProfilePrivacy(container, { client, getUser, getChannel, toast = () => {} }) {
  const section = document.createElement("section");
  section.className = "profile-privacy-panel";
  const title = document.createElement("h3");
  title.textContent = "Profile privacy";
  const intro = document.createElement("p");
  intro.textContent = "Choose whether your birthday and relationship status are private or visible to people who can view this channel. Your birth year is not collected.";
  const status = document.createElement("p");
  status.setAttribute("role", "status");
  status.setAttribute("aria-live", "polite");
  const mfaCode = document.createElement("input");
  mfaCode.inputMode = "numeric";
  mfaCode.autocomplete = "one-time-code";
  mfaCode.maxLength = 6;
  mfaCode.pattern = "[0-9]{6}";
  mfaCode.placeholder = "Authenticator code (only if MFA is enabled)";
  mfaCode.setAttribute("aria-label", "Authenticator code for profile privacy changes");
  const api = createProfilePrivacyApi(client);
  const birthdayForm = document.createElement("form");
  const birthdayTitle = document.createElement("h4");
  birthdayTitle.textContent = "Birthday";
  const month = select(Array.from({ length: 12 }, (_, i) => [String(i + 1), new Date(Date.UTC(2024, i, 1)).toLocaleString("en", { month: "long", timeZone: "UTC" })]));
  const day = select(Array.from({ length: 31 }, (_, i) => [String(i + 1), String(i + 1)]));
  const birthdayVisibility = select([["private", "Only me"], ["channel_viewers", "People who can view this channel"]]);
  const saveBirthday = document.createElement("button");
  saveBirthday.type = "submit";
  saveBirthday.textContent = "Save birthday";
  birthdayForm.append(birthdayTitle, field("Month", month), field("Day", day), field("Birthday visibility", birthdayVisibility), saveBirthday);

  const relationshipForm = document.createElement("form");
  const relationshipTitle = document.createElement("h4");
  relationshipTitle.textContent = "Relationship status";
  const relationship = select(PROFILE_RELATIONSHIPS);
  const relationshipVisibility = select([["private", "Only me"], ["channel_viewers", "People who can view this channel"]]);
  const saveRelationship = document.createElement("button");
  saveRelationship.type = "submit";
  saveRelationship.textContent = "Save relationship status";
  relationshipForm.append(relationshipTitle, field("Status", relationship), field("Status visibility", relationshipVisibility), saveRelationship);
  section.append(title, intro, status, mfaCode, birthdayForm, relationshipForm);
  container.append(section);

  const channelId = getChannel?.();
  const user = getUser?.();
  const canEdit = Boolean(channelId && user?.uid);
  for (const control of [mfaCode, month, day, birthdayVisibility, saveBirthday, relationship, relationshipVisibility, saveRelationship]) control.disabled = !canEdit;
  if (!canEdit) status.textContent = "Choose one of your channels and sign in to edit profile privacy.";
  else {
    status.textContent = "Loading saved profile privacy…";
    api.load(channelId).then(({ birthday, relationship: saved }) => {
      if (!section.isConnected) return;
      if (birthday) {
        month.value = String(birthday.birth_month);
        day.value = String(birthday.birth_day);
        birthdayVisibility.value = birthday.visibility;
      }
      if (saved) {
        relationship.value = saved.relationship_status;
        relationshipVisibility.value = saved.visibility;
      }
      status.textContent = "Your profile privacy settings are ready.";
    }).catch(() => { status.textContent = "Could not load profile privacy. Check your connection and retry."; });
  }

  birthdayForm.addEventListener("submit", async (event) => {
    event.preventDefault();
    if (!canEdit || saveBirthday.disabled) return;
    saveBirthday.disabled = true;
    try {
      await ensureAal2(client, { code: mfaCode.value });
      await api.saveBirthday({ channelId, ownerUid: user.uid, month: month.value, day: day.value, visibility: birthdayVisibility.value });
      mfaCode.value = "";
      toast("Birthday privacy saved.");
      status.textContent = "Birthday privacy saved.";
    } catch (error) {
      status.textContent = error?.message || "Birthday privacy could not be saved.";
    } finally { saveBirthday.disabled = false; }
  });
  relationshipForm.addEventListener("submit", async (event) => {
    event.preventDefault();
    if (!canEdit || saveRelationship.disabled) return;
    saveRelationship.disabled = true;
    try {
      await ensureAal2(client, { code: mfaCode.value });
      await api.saveRelationship({ channelId, ownerUid: user.uid, relationshipStatus: relationship.value, visibility: relationshipVisibility.value });
      mfaCode.value = "";
      toast("Relationship privacy saved.");
      status.textContent = "Relationship privacy saved.";
    } catch (error) {
      status.textContent = error?.message || "Relationship privacy could not be saved.";
    } finally { saveRelationship.disabled = false; }
  });
  return () => section.remove();
}
