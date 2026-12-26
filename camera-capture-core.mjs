export function combineCapturedImage(existingFiles, capturedFile, { multiple = true, max = 10 } = {}) {
  if (!capturedFile || !String(capturedFile.type || "").startsWith("image/")) {
    throw new Error("Choose a photo captured by your camera.");
  }
  const existing = Array.from(existingFiles || []);
  const combined = multiple ? [...existing, capturedFile] : [capturedFile];
  if (combined.length > max) throw new Error(`Choose up to ${max} photos.`);
  return combined;
}
