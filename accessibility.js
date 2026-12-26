import { accessibilityClassNames, normalizeAccessibilityPreferences } from "./accessibility-core.mjs";

const STORAGE_KEY = "genzvid.accessibility.v1";
const root = document.documentElement;

function readPreferences() {
  try {
    return normalizeAccessibilityPreferences(JSON.parse(localStorage.getItem(STORAGE_KEY) || "{}"));
  } catch {
    return normalizeAccessibilityPreferences();
  }
}

let preferences = readPreferences();
function applyPreferences() {
  root.style.setProperty("--a11y-text-scale", `${preferences.textScale / 100}`);
  root.classList.remove("a11y-high-contrast", "a11y-reduce-motion", "a11y-underline-links");
  root.classList.add(...accessibilityClassNames(preferences));
  try { localStorage.setItem(STORAGE_KEY, JSON.stringify(preferences)); } catch {}
}

function element(tag, text, attrs = {}) {
  const node = document.createElement(tag);
  if (text) node.textContent = text;
  for (const [key, value] of Object.entries(attrs)) node.setAttribute(key, value);
  return node;
}

function mountAccessibilityTools() {
  if (!document.body || document.querySelector("[data-a11y-tools]")) return;
  const skip = element("a", "Skip to main content", { class: "a11y-skip-link", href: "#main" });
  document.body.prepend(skip);

  const launcher = element("button", "Accessibility", {
    type: "button", class: "a11y-launcher", "aria-expanded": "false",
    "aria-controls": "a11y-panel", "aria-label": "Open accessibility settings"
  });
  const panel = element("section", null, {
    id: "a11y-panel", class: "a11y-panel", "aria-label": "Accessibility settings", hidden: ""
  });
  const heading = element("h2", "Accessibility settings");
  const scaleLabel = element("label", "Text size");
  const scale = element("input", null, { type: "range", min: "100", max: "140", step: "5", value: String(preferences.textScale), "aria-label": "Text size" });
  scaleLabel.append(scale);
  panel.append(heading, scaleLabel);

  const options = [
    ["highContrast", "High contrast"],
    ["reduceMotion", "Reduce motion"],
    ["underlineLinks", "Underline links"]
  ];
  for (const [key, label] of options) {
    const wrapper = element("label", label);
    const checkbox = element("input", null, { type: "checkbox" });
    checkbox.checked = preferences[key];
    checkbox.addEventListener("change", () => {
      preferences = normalizeAccessibilityPreferences({ ...preferences, [key]: checkbox.checked });
      applyPreferences();
    });
    wrapper.prepend(checkbox);
    panel.append(wrapper);
  }

  const reset = element("button", "Reset accessibility settings", { type: "button", class: "a11y-reset" });
  reset.addEventListener("click", () => {
    preferences = normalizeAccessibilityPreferences();
    scale.value = String(preferences.textScale);
    panel.querySelectorAll('input[type="checkbox"]').forEach((input, index) => {
      input.checked = preferences[options[index][0]];
    });
    applyPreferences();
  });
  scale.addEventListener("input", () => {
    preferences = normalizeAccessibilityPreferences({ ...preferences, textScale: Number(scale.value) });
    applyPreferences();
  });
  launcher.addEventListener("click", () => {
    const opening = panel.hidden;
    panel.hidden = !opening;
    launcher.setAttribute("aria-expanded", String(opening));
    if (opening) panel.querySelector("input")?.focus();
  });
  panel.append(reset);
  const tools = element("div", null, { "data-a11y-tools": "" });
  tools.append(launcher, panel);
  document.body.append(tools);

  const main = document.querySelector("#main");
  if (main) {
    if (!main.hasAttribute("tabindex")) main.setAttribute("tabindex", "-1");
    if (!main.hasAttribute("aria-label")) main.setAttribute("aria-label", "Main content");
  }
  const live = element("div", null, { class: "a11y-live", role: "status", "aria-live": "polite", "aria-atomic": "true" });
  document.body.append(live);
  let announceTimer;
  if (main && "MutationObserver" in window) {
    const observer = new MutationObserver(() => {
      clearTimeout(announceTimer);
      announceTimer = setTimeout(() => {
        const title = main.querySelector("h1,h2,[role=heading]");
        const message = title?.textContent?.trim();
        if (message) live.textContent = message.slice(0, 180);
      }, 250);
    });
    observer.observe(main, { childList: true, subtree: true });
    window.addEventListener("pagehide", () => { observer.disconnect(); clearTimeout(announceTimer); }, { once: true });
  }
}

applyPreferences();
if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", mountAccessibilityTools, { once: true });
else mountAccessibilityTools();
