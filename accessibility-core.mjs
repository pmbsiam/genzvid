export const DEFAULT_ACCESSIBILITY_PREFERENCES = Object.freeze({
  textScale: 100,
  highContrast: false,
  reduceMotion: false,
  underlineLinks: false
});

export function normalizeAccessibilityPreferences(input = {}) {
  const rawScale = Number(input.textScale);
  const textScale = Number.isFinite(rawScale)
    ? Math.min(140, Math.max(100, Math.round(rawScale / 5) * 5))
    : DEFAULT_ACCESSIBILITY_PREFERENCES.textScale;
  return {
    textScale,
    highContrast: input.highContrast === true,
    reduceMotion: input.reduceMotion === true,
    underlineLinks: input.underlineLinks === true
  };
}

export function accessibilityClassNames(preferences) {
  const p = normalizeAccessibilityPreferences(preferences);
  return [
    p.highContrast && "a11y-high-contrast",
    p.reduceMotion && "a11y-reduce-motion",
    p.underlineLinks && "a11y-underline-links"
  ].filter(Boolean);
}
