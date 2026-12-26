import { combineCapturedImage } from "./camera-capture-core.mjs";

function installOn(form) {
  if (!(form instanceof HTMLFormElement) || form.dataset.cameraCaptureReady) return;
  const picker = form.querySelector('.publisher-drop input[type="file"]');
  const label = form.querySelector(".publisher-picker");
  if (!picker || !label || !/image\//i.test(picker.accept || "")) return;
  form.dataset.cameraCaptureReady = "true";

  const camera = document.createElement("input");
  camera.type = "file";
  camera.accept = "image/*";
  camera.setAttribute("capture", "environment");
  camera.setAttribute("aria-label", "Capture a photo with your camera");
  camera.hidden = true;

  const button = document.createElement("button");
  button.type = "button";
  button.className = "publisher-camera-capture";
  button.textContent = "Take photo";
  button.addEventListener("click", () => { if (!picker.disabled) camera.click(); });

  const status = form.querySelector(".publisher-status");
  camera.addEventListener("change", () => {
    const photo = camera.files?.[0];
    if (!photo) return;
    try {
      const files = combineCapturedImage(picker.files, photo, {
        multiple: picker.multiple,
        max: picker.multiple ? 10 : 1
      });
      if (typeof DataTransfer !== "function") throw new Error("This browser cannot add the captured photo to the upload queue. Use Choose from device instead.");
      const transfer = new DataTransfer();
      for (const file of files) transfer.items.add(file);
      picker.files = transfer.files;
      picker.dispatchEvent(new Event("change", { bubbles: true }));
      if (status) status.textContent = "Camera photo added to your upload selection.";
    } catch (error) {
      if (status) status.textContent = error.message || "Camera capture could not be added.";
    } finally {
      camera.value = "";
    }
  });
  label.after(button);
  form.append(camera);
}

function scan(root = document) {
  if (root instanceof HTMLFormElement) installOn(root);
  root.querySelectorAll?.("#create-content-form").forEach(installOn);
}

scan();
const observer = new MutationObserver(records => {
  for (const record of records) for (const node of record.addedNodes) {
    if (node.nodeType === 1) scan(node);
  }
});
observer.observe(document.body, { childList: true, subtree: true });
window.addEventListener("pagehide", () => observer.disconnect(), { once: true });
