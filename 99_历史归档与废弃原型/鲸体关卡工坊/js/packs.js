const memory = new Map();

function stored(id, value) {
  return new Promise((resolve, reject) => {
    let database;
    let transaction;
    let finished = false;
    const finish = (error, result) => {
      if (finished) return;
      finished = true;
      clearTimeout(timer);
      database?.close();
      if (error) reject(error);
      else resolve(result);
    };
    const timer = setTimeout(() => {
      if (transaction) {
        try {
          transaction.abort();
        } catch {
          // The browser can finish a transaction just before the timer runs.
        }
      }
      finish(new Error('素材缓存超时'));
    }, 250);

    try {
      const open = indexedDB.open('whaleforge-packs', 1);
      open.onupgradeneeded = () => open.result.createObjectStore('packs');
      open.onerror = () => finish(open.error);
      open.onblocked = () => finish(new Error('素材缓存被占用'));
      open.onsuccess = () => {
        database = open.result;
        if (finished) {
          database.close();
          return;
        }
        try {
          transaction = database.transaction(
            'packs',
            value === undefined ? 'readonly' : 'readwrite',
          );
          const store = transaction.objectStore('packs');
          const request = value === undefined ? store.get(id) : store.put(value, id);
          transaction.oncomplete = () => finish(null, request.result);
          transaction.onabort = () => finish(transaction.error || new Error('素材缓存中断'));
          transaction.onerror = () => finish(transaction.error || request.error);
        } catch (error) {
          finish(error);
        }
      };
    } catch (error) {
      finish(error);
    }
  });
}

const storageKey = (id) => 'whaleforge-pack:' + id;

async function readOverrides(id) {
  if (memory.has(id)) return memory.get(id);
  try {
    const fallback = localStorage.getItem(storageKey(id));
    if (fallback !== null) {
      const slots = JSON.parse(fallback);
      if (slots && typeof slots === 'object' && !Array.isArray(slots)) return slots;
    }
  } catch {
    // WebViews can deny storage access.
  }
  try {
    return await stored(id);
  } catch {
    return memory.get(id);
  }
}

async function saveOverrides(id, overrides) {
  memory.set(id, overrides);
  try {
    localStorage.setItem(storageKey(id), JSON.stringify(overrides));
  } catch {
    // Large images can exceed the localStorage quota.
  }
  try {
    await stored(id, overrides);
    if (memory.get(id) === overrides) localStorage.removeItem(storageKey(id));
  } catch {
    // Keep the localStorage or session copy when IndexedDB is unavailable.
  }
}

const image = (url, retries = 2) =>
  new Promise((resolve, reject) => {
    const attempt = (left) => {
      const img = new Image();
      img.onload = () => resolve(img);
      img.onerror = () => {
        if (left > 0 && !url.startsWith('data:')) {
          setTimeout(() => attempt(left - 1), 80);
        } else {
          reject(new Error('图片加载失败'));
        }
      };
      img.src = url;
    };
    attempt(retries);
  });

const LIBRARY = 'assets';
const legacyIds = ['ooo-study', 'whitebox', 'custom-whale'];
const pngPrefix = 'data:image/png;base64,iVBORw0KGgo';

export class AssetLibrary extends EventTarget {
  images = {};
  baseImages = {};
  overrides = {};
  syncedSlots = {};
  slotUpdates = Promise.resolve();

  async load() {
    const response = await fetch('assets/manifest.json');
    if (!response.ok) throw Error('无法读取素材库清单');
    this.manifest = await response.json();
    const paths = { atlas: this.manifest.atlas };
    for (const [key, slot] of Object.entries(this.manifest.slots)) paths[key] = slot.path;
    const entries = await Promise.all(
      Object.entries(paths).map(async ([key, path]) => [key, await image('assets/' + path)]),
    );
    this.baseImages = Object.fromEntries(entries);
    this.images = { ...this.baseImages };
    this.slotUpdates = this.readCached();
  }

  async readCached() {
    let slots = await readOverrides(LIBRARY);
    if (slots == null) {
      const legacy = await Promise.all(legacyIds.map(readOverrides));
      slots = Object.assign({}, ...legacy);
    }
    const cached = slots?.version === 1 && slots.overrides && slots.syncedSlots;
    this.apply(
      await this.decode(cached ? slots.overrides : slots),
      cached ? slots.syncedSlots : {},
    );
  }

  async decode(slots) {
    const entries = await Promise.all(
      Object.entries(slots).map(async ([key, url]) => {
        if (!Object.hasOwn(this.manifest.slots, key) || !url?.startsWith?.(pngPrefix)) return null;
        try {
          return [key, url, await image(url)];
        } catch {
          return null;
        }
      }),
    );
    return entries.filter(Boolean);
  }

  apply(entries, syncedSlots = {}) {
    this.overrides = Object.fromEntries(entries.map(([key, url]) => [key, url]));
    this.syncedSlots = Object.fromEntries(
      Object.entries(syncedSlots).filter(([key]) => Object.hasOwn(this.overrides, key)),
    );
    this.images = {
      ...this.baseImages,
      ...Object.fromEntries(entries.map(([key, , img]) => [key, img])),
    };
    this.dispatchEvent(new Event('change'));
  }

  source(key) {
    return this.overrides[key] ? 'art' : this.manifest.slots[key]?.source;
  }

  update(work) {
    const next = this.slotUpdates.then(work);
    this.slotUpdates = next.catch(() => {});
    return next;
  }

  persist() {
    return saveOverrides(LIBRARY, {
      version: 1,
      overrides: this.overrides,
      syncedSlots: this.syncedSlots,
    });
  }

  async applyOverrides(slots, syncedSlots, errorMessage) {
    const entries = await this.decode(slots);
    if (entries.length !== Object.keys(slots).length) throw Error(errorMessage);
    this.apply(entries, syncedSlots);
    await this.persist();
  }

  setSlot(key, url) {
    return this.update(async () => {
      const slots = { ...this.overrides };
      const syncedSlots = { ...this.syncedSlots };
      if (url) slots[key] = url;
      else delete slots[key];
      if (url !== this.overrides[key]) delete syncedSlots[key];
      await this.applyOverrides(slots, syncedSlots, '图片无法读取，请换一张 PNG');
    });
  }

  pendingOverrides(scope) {
    return Object.fromEntries(
      Object.entries(this.overrides).filter(([key]) => this.syncedSlots[key] !== scope),
    );
  }

  mergeOverrides(incoming, { scope, preservePending = false } = {}) {
    return this.update(async () => {
      const slots = { ...this.overrides };
      const syncedSlots = { ...this.syncedSlots };
      const updated = [];
      for (const [key, url] of Object.entries(incoming)) {
        if (!Object.hasOwn(this.manifest.slots, key)) throw Error(`云端素材含无效槽位「${key}」`);
        if (
          preservePending &&
          Object.hasOwn(this.overrides, key) &&
          this.overrides[key] !== url &&
          this.syncedSlots[key] !== scope
        )
          continue;
        slots[key] = url;
        if (scope !== undefined) syncedSlots[key] = scope;
        else if (url !== this.overrides[key]) delete syncedSlots[key];
        updated.push(key);
      }
      if (updated.length) {
        await this.applyOverrides(slots, syncedSlots, '云端素材含无效槽位或 PNG');
      }
      return updated;
    });
  }

  markSynced(scope, uploaded) {
    return this.update(async () => {
      const syncedSlots = { ...this.syncedSlots };
      for (const [key, url] of Object.entries(uploaded)) {
        if (this.overrides[key] === url) syncedSlots[key] = scope;
      }
      this.syncedSlots = syncedSlots;
      this.dispatchEvent(new Event('change'));
      await this.persist();
    });
  }

  async replace(key, file) {
    if (!file || !Object.hasOwn(this.manifest.slots, key)) throw Error('请选择 PNG 图片');
    // The file extension and MIME hint can be wrong. Decode the PNG bytes themselves.
    const url = await new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => resolve(reader.result.replace(/^data:[^;]*;/, 'data:image/png;'));
      reader.onerror = () => reject(new Error('无法读取图片文件'));
      reader.readAsDataURL(file);
    });
    await this.setSlot(key, url);
  }

  reset(key) {
    return this.setSlot(key);
  }

  async export() {
    await this.slotUpdates;
    return { format: 'whaleforge-assets', version: 1, slots: this.overrides };
  }

  async import(data) {
    const legacy = data?.format === 'whaleforge-pack' && legacyIds.includes(data.base);
    if (
      (!legacy && data?.format !== 'whaleforge-assets') ||
      data.version !== 1 ||
      !data.slots ||
      typeof data.slots !== 'object' ||
      Array.isArray(data.slots)
    ) {
      throw Error('覆盖包格式无效');
    }
    const slots = legacy
      ? Object.fromEntries(Object.entries(data.slots).filter(([key]) => key in this.manifest.slots))
      : data.slots;
    return this.update(async () => {
      const syncedSlots = Object.fromEntries(
        Object.entries(this.syncedSlots).filter(([key]) => this.overrides[key] === slots[key]),
      );
      await this.applyOverrides(slots, syncedSlots, '覆盖包包含无效槽位或 PNG');
    });
  }
}
