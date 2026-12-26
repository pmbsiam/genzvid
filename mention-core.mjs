export function extractMentionHandles(text) {
  const handles = new Set();
  const source = String(text ?? "").slice(0, 20000);
  const pattern = /(^|[^A-Za-z0-9._%+-])@([A-Za-z0-9_-]{3,40})(?![A-Za-z0-9_-])/g;
  for (const match of source.matchAll(pattern)) handles.add(match[2].toLowerCase());
  return [...handles];
}
