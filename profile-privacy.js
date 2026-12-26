import { ensureAal2 } from "./account-hardening.js?v=71c75e4b85dc6b3c";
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
  return {
    async load(channelId) {
      const [birthday, relationship] = await Promise.all([
        client.from("genzvid_profile_birthdays").select("birth_month,birth_day,visibility").eq("channel_id", channelId).maybeSingle(),
        client.from("genzvid_profile_relationships").select("relationship_status,visibility").eq("channel_id", channelId).maybeSingle(),
      ]);
      if (birthday.error) throw birthday.error;
      if (relationship.error) throw relationship.error;
      return { birthday: birthday.data, relationship: relationship.data };
    },
    async saveBirthday({ channelId, ownerUid, month, day, visibility }) {
      if (!validBirthday(month, day)) throw new Error("Choose a valid birthday month and day.");
      if (!["private", "channel_viewers"].includes(visibility)) throw new Error("Choose a valid birthday visibility.");
      const { data, error } = await client.from("genzvid_profile_birthdays")
        .upsert({ channel_id: channelId, owner_uid: ownerUid, birth_month: Number(month), birth_day: Number(day), visibility, updated_at: new Date().toISOString() }, { onConflict: "channel_id" })
        .select("birth_month,birth_day,visibility").single();
      if (error) throw error;
      return data;
    },
    async saveRelationship({ channelId, ownerUid, relationshipStatus, visibility }) {
      if (!PROFILE_RELATIONSHIPS.some(([value]) => value === relationshipStatus)) throw new Error("Choose a valid relationship status.");
      if (!["private", "channel_viewers"].includes(visibility)) throw new Error("Choose a valid relationship visibility.");
      const { data, error } = await client.from("genzvid_profile_relationships")
        .upsert({ channel_id: channelId, owner_uid: ownerUid, relationship_status: relationshipStatus, visibility, updated_at: new Date().toISOString() }, { onConflict: "channel_id" })
        .select("relationship_status,visibility").single();
      if (error) throw error;
      return data;
    },
  };
}

function field(labelText, control) {
  const label = document.createElement("label");
  label.append(document.createTextNode(labelText), control);
  return label;
}
function select(options) {
  const control = document.createElement("select");
  for (const [value, label] of options) {
    const option = document.createElement("option");
    option.value = value;
    option.textContent = label;
    control.append(option);
  }
  return control;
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
