let copy = { strings: {}, phrases: {} };
export let locale = 'en';
const preference = 'whaleforge-locale';

export async function loadCopy() {
  if (typeof document === 'undefined') return;
  const response = await fetch('js/requiem-copy.json');
  if (!response.ok) throw Error('UI dictionary: ' + response.status);
  copy = await response.json();
  locale = copy.default_locale;
  try {
    const saved = globalThis.window?.localStorage?.getItem(preference);
    if (['en', 'zh_CN'].includes(saved)) locale = saved;
  } catch {}
}
export function toggleLocale() {
  locale = locale === 'en' ? 'zh_CN' : 'en';
  try {
    globalThis.window?.localStorage?.setItem(preference, locale);
  } catch {}
}
export const tr = (source, english) =>
  locale === 'en'
    ? (english ??
      (Object.hasOwn(copy.phrases, source) ? copy.phrases[source] : source))
    : source;
export function t(id, values = {}) {
  const entry = copy.strings[id];
  return (entry?.[locale] ?? entry?.en ?? id).replace(
    /\{(\w+)\}/g,
    (token, key) => values[key] ?? token,
  );
}
// Only localize known display text. Project files, custom room names and save keys retain their values.
export function translateTree(root) {
  if (locale !== 'en' || !root?.ownerDocument) return;
  const walker = root.ownerDocument.createTreeWalker(root, 4);
  while (walker.nextNode()) {
    const node = walker.currentNode,
      trimmed = node.data.trim();
    if (trimmed && Object.hasOwn(copy.phrases, trimmed))
      node.data = node.data.replace(trimmed, copy.phrases[trimmed]);
  }
}
