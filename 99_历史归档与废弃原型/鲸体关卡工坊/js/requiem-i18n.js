let strings = {};
let legacy = {};
let languageNames = {};
const bySource = new Map();
export let locale = 'en';
export let missingLanguagePack = false;
const preference = 'whaleforge-locale';

async function dictionary(path, optional = false) {
  const response = await fetch(path);
  if (optional && response.status === 404) return null;
  if (!response.ok) throw Error(path + ': ' + response.status);
  return response.json();
}
export async function loadCopy() {
  if (typeof document === 'undefined') return;
  const [copy, pack, workshop] = await Promise.all([
    dictionary('js/requiem-copy.json'),
    dictionary('assets/requiem/i18n_8lang.json', true),
    dictionary('js/workshop-copy.json'),
  ]);
  // Older desktop updaters copy js/*.json but skip JSON under assets/requiem/.
  // Keep their update drawer usable so they can install the missing pack.
  missingLanguagePack = !pack;
  legacy = copy.phrases;
  strings = { ...copy.strings, ...(pack?.strings ?? workshop.legacy_strings) };
  languageNames = pack?.language_names ?? { en: 'English', zh_CN: '简体中文' };
  bySource.clear();
  for (const entry of Object.values(strings)) bySource.set(entry.zh_CN, entry);
  for (const [source, id] of Object.entries(pack?.phrase_keys ?? {})) bySource.set(source, strings[id]);
  for (const [source, entry] of Object.entries(workshop.phrases)) bySource.set(source, entry);
  const params = new URLSearchParams(globalThis.location?.search || '');
  const isEditorDefault =
    typeof globalThis.window?.LivingAtlasWidget?.send === 'function' ||
    params.get('mode') === 'edit';
  locale =
    isEditorDefault && Object.hasOwn(languageNames, 'zh_CN')
      ? 'zh_CN'
      : (pack?.default_locale ?? copy.default_locale);
  const queryLocale = params.get('lang');
  if (Object.hasOwn(languageNames, queryLocale)) locale = queryLocale;
  try {
    const saved = globalThis.window?.localStorage?.getItem(preference);
    if (Object.hasOwn(languageNames, saved)) locale = saved;
  } catch {}
}
export function setLocale(next) {
  if (!Object.hasOwn(languageNames, next)) return;
  locale = next;
  try {
    globalThis.window?.localStorage?.setItem(preference, locale);
  } catch {}
}
export function toggleLocale() {
  setLocale(locale === 'en' ? 'zh_CN' : 'en');
}
export function languageControls(root) {
  for (const select of root.querySelectorAll?.('[data-locale]') ?? []) {
    if (!select.options.length)
      for (const [value, name] of Object.entries(languageNames))
        select.add(new Option(name, value));
    select.value = locale;
    if (select.parentElement.classList.contains('locale-picker'))
      select.parentElement.dataset.code = locale.split('_')[0].toUpperCase();
    select.setAttribute('aria-label', t('ui.language'));
  }
}
export function tr(source, english) {
  if (locale === 'zh_CN') return source;
  return bySource.get(source)?.[locale] ?? english ??
    (Object.hasOwn(legacy, source) ? legacy[source] : source);
}
export function t(id, values = {}) {
  const entry = strings[id];
  return (entry?.[locale] ?? entry?.en ?? id).replace(
    /\{(\w+)\}/g,
    (token, key) => values[key] ?? token,
  );
}
// Overlay markup is rebuilt in its source language; never rewrite project data.
export function translateTree(root) {
  if (locale === 'zh_CN' || !root?.ownerDocument) return;
  const walker = root.ownerDocument.createTreeWalker(root, 4);
  while (walker.nextNode()) {
    const node = walker.currentNode, source = node.data.trim();
    if (bySource.has(source) || Object.hasOwn(legacy, source))
      node.data = node.data.replace(source, () => tr(source));
  }
}
