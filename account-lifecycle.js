export function mountAccountLifecycle(container, { client, getUser, toast = () => {} }) {
  const section = document.createElement("section");
  section.className = "account-lifecycle-panel";
  const heading = document.createElement("h2");
  heading.textContent = "Account status";
  const status = document.createElement("p");
  status.setAttribute("role", "status");
  status.setAttribute("aria-live", "polite");
  const confirmation = document.createElement("input");
  confirmation.autocomplete = "off";
  confirmation.spellcheck = false;
  confirmation.placeholder = "Type the exact confirmation phrase";
  confirmation.setAttribute("aria-label", "Account action confirmation phrase");
  const actions = document.createElement("div");
  actions.className = "account-lifecycle-actions";
  section.append(heading, status, confirmation, actions);
  container.replaceChildren(section);

  let currentStatus = "active";
  let busy = false;
  const button = (label, action, phrase) => {
    const control = document.createElement("button");
    control.type = "button";
    control.textContent = label;
    control.addEventListener("click", async () => {
      if (busy) return;
      if (phrase && confirmation.value.trim() !== phrase) {
        status.textContent = "Type " + phrase + " exactly to confirm this action.";
        confirmation.focus();
        return;
      }
      busy = true;
      control.disabled = true;
      try {
        const { data, error } = await client.functions.invoke("genzvid-account-lifecycle", {
          body: { action, ...(phrase ? { confirmation: phrase } : {}) },
        });
        if (error) throw error;
        if (data?.error) throw new Error(data.error);
        currentStatus = data?.status || currentStatus;
        confirmation.value = "";
        await refresh();
        toast(data?.message || "Account status updated.");
        if (action === "deactivate") await client.auth.signOut({ scope: "local" });
        if (action === "reactivate") location.reload();
      } catch (error) {
        status.textContent = error?.message || "Account action failed. Please retry.";
      } finally {
        busy = false;
        control.disabled = false;
      }
    });
    return control;
  };

  async function refresh() {
    const user = getUser?.();
    if (!user?.uid) {
      status.textContent = "Sign in to manage your account status.";
      actions.replaceChildren();
      confirmation.hidden = true;
      return;
    }
    confirmation.hidden = false;
    status.textContent = "Loading account status…";
    const { data, error } = await client.from("genzvid_account_lifecycle")
      .select("status,scheduled_deletion_at").eq("user_id", user.uid).maybeSingle();
    if (error) {
      status.textContent = "Account status could not be loaded: " + error.message;
      return;
    }
    currentStatus = data?.status || "active";
    actions.replaceChildren();
    if (currentStatus === "deactivated") {
      status.textContent = "This account is deactivated. Your authenticated app data is blocked until you reactivate.";
      actions.append(button("Reactivate account", "reactivate"));
      return;
    }
    if (currentStatus === "deletion_requested") {
      const scheduled = data?.scheduled_deletion_at ? new Date(data.scheduled_deletion_at).toLocaleString() : "not scheduled";
      status.textContent = "Deletion request recorded for " + scheduled + ". A 30-day grace period applies. Automated permanent data purging is not enabled yet; this is a pending request, not completed deletion.";
      actions.append(button("Cancel deletion request", "cancel_deletion"));
      return;
    }
    status.textContent = "Your account is active. Deactivation blocks authenticated app data; deletion requests remain cancellable during the grace period.";
    actions.append(
      button("Deactivate account", "deactivate", "DEACTIVATE MY ACCOUNT"),
      button("Request permanent deletion", "request_deletion", "DELETE MY ACCOUNT")
    );
  }

  refresh();
  return () => section.remove();
}
