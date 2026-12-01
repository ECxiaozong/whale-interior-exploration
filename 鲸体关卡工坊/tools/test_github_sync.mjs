import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { AssetLibrary } from '../js/packs.js';
import { buildRoomBundle, mergeRoomBundles } from '../js/rooms.js';
import {
  decodeBase64Utf8,
  DEFAULT_SYNC_CONFIG,
  encodeBase64Utf8,
  encodeGitHubPath,
  GitHubSyncClient,
  loadSyncConfig,
  saveSyncConfig,
} from '../js/sync.js';

const sample = JSON.parse(
  readFileSync(new URL('../samples/whale-starter.whaleforge.json', import.meta.url), 'utf8'),
);
const config = { ...DEFAULT_SYNC_CONFIG, branch: 'test/协作', author: '小鲸', token: 'mock-key' };
const base = config.basePath;
const repoPath = `/repos/${config.owner}/${config.repo}`;
const main = `${base}/samples/whale-starter.whaleforge.json`;
const roomPath = (id) => `${base}/rooms/${id}.room.json`;
const artManifest = `${base}/assets/manifest.json`;
const png =
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aVQIuAAAAAElFTkSuQmCC';
const dataUrl = 'data:image/png;base64,' + png;
const jsonResponse = (data, status = 200) => Response.json(data, { status });

function mockGitHub() {
  const files = new Map();
  const calls = [];
  let revision = 0;
  const mock = {
    calls,
    intercept: null,
    set(path, base64, options = {}) {
      const sha = 'rev-' + ++revision;
      files.set(path, { sha, base64, ...options });
      return sha;
    },
    setJson(path, project, options) {
      return mock.set(path, encodeBase64Utf8(JSON.stringify(project)), options);
    },
    getJson(path) {
      return JSON.parse(decodeBase64Utf8(files.get(path).base64));
    },
    fetch: async (input, options) => {
      const url = new URL(input);
      assert.equal(url.origin, 'https://api.github.com');
      assert.ok(url.pathname.startsWith(repoPath));
      assert.equal(options.headers.Authorization, 'Bearer mock-key');
      assert.equal(options.headers['X-GitHub-Api-Version'], '2022-11-28');
      assert.equal(options.cache, 'no-store');
      const { method, headers } = options;
      const path = decodeURIComponent(url.pathname.slice(repoPath.length));
      const body = options.body ? JSON.parse(options.body) : undefined;
      const call = { method, path, url, headers, body };
      calls.push(call);

      if (headers.Accept !== 'application/vnd.github+json') {
        assert.equal(headers.Accept, 'application/vnd.github.object+json');
      }
      const response = mock.intercept?.(call);
      if (response) return response;

      if (!path) {
        return jsonResponse({
          full_name: `${config.owner}/${config.repo}`,
          private: true,
          default_branch: 'main',
        });
      }
      if (path.startsWith('/git/blobs/')) {
        const file = [...files.values()].find(({ sha }) => sha === path.split('/').at(-1));
        return file ? jsonResponse({ content: file.base64 }) : jsonResponse({}, 404);
      }

      assert.ok(path.startsWith('/contents/'));
      const relative = path.slice('/contents/'.length);
      const file = files.get(relative);
      if (method === 'PUT') {
        assert.equal(body.branch, config.branch);
        assert.equal(headers['Content-Type'], 'application/json');
        if (body.sha !== file?.sha) return jsonResponse({}, 409);
        return jsonResponse(
          { content: { sha: mock.set(relative, body.content) } },
          file ? 200 : 201,
        );
      }
      assert.equal(method, 'GET');
      assert.equal(url.searchParams.get('ref'), config.branch);
      if (file) {
        if (file.needsObject && headers.Accept !== 'application/vnd.github.object+json') {
          return jsonResponse({ errors: [{ code: 'too_large' }] }, 403);
        }
        return jsonResponse({
          path: relative,
          sha: file.sha,
          content: file.blob ? '' : file.base64.replace(/.{60}/g, '$&\n'),
        });
      }
      const children = [...files.keys()]
        .filter((key) => key.startsWith(relative + '/'))
        .map((key) => key.slice(relative.length + 1).split('/'));
      if (!children.length) return jsonResponse({}, 404);
      return jsonResponse(children.map(([name, next]) => ({ type: next ? 'dir' : 'file', name })));
    },
  };
  mock.client = new GitHubSyncClient(config, mock.fetch);
  return mock;
}

test('逐段编码中文路径，完整双向编码中文、emoji 和跨块边界的 UTF-8', () => {
  assert.equal(
    encodeGitHubPath(`${base}/samples/鲸鱼 #1🐋.json`),
    '%E9%B2%B8%E4%BD%93%E5%85%B3%E5%8D%A1%E5%B7%A5%E5%9D%8A/samples/%E9%B2%B8%E9%B1%BC%20%231%F0%9F%90%8B.json',
  );
  const original = '\uFEFF' + 'x'.repeat(0x6000 - 3 - 1) + '🐋鲸'.repeat(15000);
  const encoded = encodeBase64Utf8(original);
  assert.equal(encoded, Buffer.from(original, 'utf8').toString('base64'));
  assert.equal(decodeBase64Utf8(encoded.replace(/.{76}/g, '$&\r\n')), original);
  assert.equal(decodeBase64Utf8(encodeBase64Utf8('')), '');
});

function substituteGlobal(testContext, key, value) {
  const previous = Object.getOwnPropertyDescriptor(globalThis, key);
  Object.defineProperty(globalThis, key, { value, configurable: true });
  testContext.after(() =>
    previous ? Object.defineProperty(globalThis, key, previous) : delete globalThis[key],
  );
}

test('同步设置合并默认值、使用专用存储键并在存储受限时保留会话', (t) => {
  const store = new Map([['whaleforge-sync-config', '{"author":"美术"}']]);
  let blocked = false;
  substituteGlobal(t, 'localStorage', {
    getItem: (key) => store.get(key) ?? null,
    setItem(key, value) {
      if (blocked) throw Error('storage blocked');
      store.set(key, value);
    },
  });
  assert.deepEqual(loadSyncConfig(), { ...DEFAULT_SYNC_CONFIG, author: '美术' });
  saveSyncConfig({ ...config, ignored: true });
  assert.deepEqual(JSON.parse(store.get('whaleforge-sync-config')), config);
  blocked = true;
  const updated = saveSyncConfig({ ...config, token: 'session-only' });
  updated.author = 'changed outside storage';
  assert.deepEqual(loadSyncConfig(), { ...config, token: 'session-only' });
  assert.equal(JSON.parse(store.get('whaleforge-sync-config')).token, 'mock-key');
});

test('测试连接和友好错误映射', async () => {
  const api = mockGitHub();
  assert.deepEqual(await api.client.testConnection(), {
    ok: true,
    fullName: `${config.owner}/${config.repo}`,
    private: true,
    defaultBranch: 'main',
  });
  for (const [status, message] of [
    [401, '同步密钥无效或已过期，请重新填写团队密钥'],
    [403, '密钥权限不足（需要本仓库 Contents 读写权限）或触发频率限制'],
    [404, '未找到仓库或文件，请核对仓库名称与分支'],
    [409, '云端文件已被队友更新，请先点「拉取最新」后再提交'],
    [422, '云端文件已被队友更新，请先点「拉取最新」后再提交'],
  ]) {
    api.intercept = () => jsonResponse({}, status);
    await assert.rejects(api.client.testConnection(), { message });
  }
  api.intercept = () => {
    throw new TypeError('Network request failed');
  };
  await assert.rejects(api.client.testConnection(), {
    message: '无法连接 GitHub（请检查网络或代理），可使用下方「导出本地文件」兜底',
  });
});

test('拉取主工程、校验房间并补齐旧工程的世界坐标', async () => {
  const api = mockGitHub();
  const project = structuredClone(sample);
  delete project.rooms[0].worldX;
  delete project.rooms[0].worldY;
  const sha = api.setJson(main, project);
  const result = await api.client.pullMainProject();
  assert.equal(result.sha, sha);
  assert.ok(Number.isInteger(result.project.rooms[0].worldX));
  assert.ok(Number.isInteger(result.project.rooms[0].worldY));
  assert.deepEqual(result.project.rooms.slice(1), sample.rooms.slice(1));
  assert.ok(api.calls[0].url.pathname.endsWith(encodeGitHubPath(main)));
  api.setJson(main, { ...project, rooms: [] });
  await assert.rejects(api.client.pullMainProject(), /云端主工程：工程格式无效/);
  assert.equal(await api.client.getFile(`${base}/不存在.json`), null);
});

test('超过 1 MB 的 Contents 空内容使用 Blob，兼容 GitHub 要求对象媒体类型', async () => {
  const api = mockGitHub();
  const project = { ...sample, description: '鲸🫧'.repeat(155000) };
  assert.ok(Buffer.byteLength(JSON.stringify(project), 'utf8') > 1024 * 1024);
  for (const needsObject of [false, true]) {
    const sha = api.setJson(main, project, { blob: true, needsObject });
    const result = await api.client.pullMainProject();
    assert.deepEqual(result, { project, sha });
    assert.equal(api.calls.at(-1).path, `/git/blobs/${sha}`);
    if (needsObject)
      assert.equal(api.calls.at(-2).headers.Accept, 'application/vnd.github.object+json');
  }
});

test('提交本房时创建文件省略 SHA，更新同一文件带 SHA 和中文提交说明', async () => {
  const api = mockGitHub();
  const room = { ...sample.rooms[0], id: '房间_🫧' };
  const sha = await api.client.pushRoom(room, '加一道门 🔑');
  const create = api.calls.at(-1);
  assert.equal(create.path, '/contents/' + roomPath(room.id));
  assert.equal(Object.hasOwn(create.body, 'sha'), false);
  assert.equal(create.body.message, `[小鲸] 更新房间 ${room.name} (${room.id})：加一道门 🔑`);
  assert.equal(
    decodeBase64Utf8(create.body.content),
    JSON.stringify(buildRoomBundle(room), null, 2),
  );

  const updated = { ...room, name: '更新后的房间' };
  await api.client.pushRoom(updated);
  assert.equal(api.calls.at(-1).body.sha, sha);
  assert.deepEqual(api.getJson(roomPath(room.id)), buildRoomBundle(updated));
  const anonymous = new GitHubSyncClient({ ...config, author: '' }, api.fetch);
  await anonymous.pushRoom(room);
  assert.match(api.calls.at(-1).body.message, /^\[队友\] 更新房间 /);
});

test('列出并校验单房文件，与合并逻辑联动替换和新增房间', async () => {
  const api = mockGitHub();
  assert.deepEqual(await api.client.listRemoteRooms(), []);
  api.set(`${base}/rooms/README.md`, '');
  api.set(`${base}/rooms/nested.room.json/file.room.json`, '');
  const changed = { ...sample.rooms[0], name: '队友更新的口腔' };
  const newRoom = { ...sample.rooms[1], id: 'new_room', name: '新房间' };
  const changedSha = api.setJson(roomPath(changed.id), buildRoomBundle(changed));
  const newSha = api.setJson(roomPath(newRoom.id), buildRoomBundle(newRoom));
  const remote = await api.client.listRemoteRooms();
  assert.deepEqual(
    remote,
    [
      [changed, changedSha],
      [newRoom, newSha],
    ].map(([room, sha]) => ({
      fileName: room.id + '.room.json',
      path: roomPath(room.id),
      sha,
      bundle: buildRoomBundle(room),
      room,
    })),
  );
  const project = mergeRoomBundles(
    sample,
    remote.map(({ fileName, bundle }) => ({
      name: fileName,
      data: bundle,
    })),
  );
  assert.deepEqual(project.rooms, [changed, ...sample.rooms.slice(1), newRoom]);
  api.setJson(roomPath('broken'), buildRoomBundle({ ...newRoom, terrain: [] }));
  await assert.rejects(api.client.listRemoteRooms(), /broken\.room\.json：新房间 的地形网格无效/);
});

test('发布主工程在基线匹配时成功，拦截远端已变更和写入时的竞争', async () => {
  const api = mockGitHub();
  const original = api.setJson(main, sample);
  const project = { ...sample, name: '合并后的主工程' };
  const { sha } = await api.client.publishMainProject(project, {
    expectedSha: original,
    note: '完成汇总',
  });
  assert.notEqual(sha, original);
  assert.equal(api.calls.at(-1).body.sha, original);
  assert.equal(api.calls.at(-1).body.message, '[小鲸] 发布主工程：完成汇总');
  assert.deepEqual(api.getJson(main), project);

  const changed = api.setJson(main, { ...sample, name: '队友已发布' });
  const conflict = '云端主工程已有队友新发布，请先点「拉取最新」合并后再发布';
  await assert.rejects(api.client.publishMainProject(project, { expectedSha: sha }), {
    message: conflict,
  });
  assert.equal(api.calls.at(-1).method, 'GET');
  api.intercept = ({ method }) => (method === 'PUT' ? jsonResponse({}, 409) : undefined);
  await assert.rejects(api.client.publishMainProject(project, { expectedSha: changed }), {
    message: conflict,
  });
  api.intercept = null;
  await api.client.publishMainProject(project, { expectedSha: sha, force: true });
  assert.equal(api.calls.at(-1).body.sha, changed);
});

const manifest = {
  tileSize: 16,
  atlas: 'tileset.png',
  slots: {
    hero: { path: 'sprites/主角.png', label: '主角', source: 'ai' },
    gate: { path: 'sprites/gate.png', label: '机关门', source: 'ooo' },
  },
};

const asset = (key) => `${base}/assets/${manifest.slots[key].path}`;

test('上传 PNG 内容与 SHA，更新清单并保留队友同时写入的其他槽位', async () => {
  const api = mockGitHub();
  assert.deepEqual(await api.client.pushCustomAssets({ overrides: {} }), { uploaded: [] });
  assert.equal(api.calls.length, 0);
  api.setJson(artManifest, manifest);
  const pngSha = api.set(asset('hero'), 'b2xk');
  let changedManifestSha;
  api.intercept = ({ method, path }) => {
    if (method === 'PUT' && path === '/contents/' + artManifest && !changedManifestSha) {
      changedManifestSha = api.setJson(artManifest, {
        ...manifest,
        slots: { ...manifest.slots, gate: { ...manifest.slots.gate, source: 'art' } },
      });
      return jsonResponse({}, 409);
    }
  };
  const { uploaded } = await api.client.pushCustomAssets({ overrides: { hero: dataUrl } });
  assert.deepEqual(uploaded, ['hero']);
  const upload = api.calls.find(
    (call) => call.method === 'PUT' && call.path === '/contents/' + asset('hero'),
  );
  assert.equal(upload.body.content, png);
  assert.equal(upload.body.sha, pngSha);
  assert.equal(api.calls.at(-1).body.sha, changedManifestSha);
  assert.deepEqual(api.getJson(artManifest), {
    ...manifest,
    slots: {
      hero: { ...manifest.slots.hero, source: 'art' },
      gate: { ...manifest.slots.gate, source: 'art' },
    },
  });
});

test('部分素材上传失败时，成功槽位仍标为 art，重试跳过已上传的 PNG', async () => {
  const api = mockGitHub();
  api.setJson(artManifest, manifest);
  const overrides = { hero: dataUrl, gate: dataUrl };
  api.intercept = ({ method, path }) =>
    method === 'PUT' && path === '/contents/' + asset('gate') ? jsonResponse({}, 403) : undefined;
  await assert.rejects(api.client.pushCustomAssets({ overrides }), /密钥权限不足/);
  assert.equal(api.getJson(artManifest).slots.hero.source, 'art');
  assert.equal(api.getJson(artManifest).slots.gate.source, 'ooo');
  api.intercept = null;
  assert.deepEqual(await api.client.pushCustomAssets({ overrides }), {
    uploaded: ['hero', 'gate'],
  });
  assert.equal(
    api.calls.filter(
      ({ method, path }) => method === 'PUT' && path === '/contents/' + asset('hero'),
    ).length,
    1,
  );
});

test('同步素材默认只下载 art，也可下载全部槽位，将干净的 data URL 注入素材库', async () => {
  const api = mockGitHub();
  const art = {
    ...manifest,
    slots: { ...manifest.slots, hero: { ...manifest.slots.hero, source: 'art' } },
  };
  api.setJson(artManifest, art);
  api.set(asset('hero'), png);
  api.set(asset('gate'), png);
  const packs = {
    overrides: { custom: dataUrl },
    mergeOverrides(incoming) {
      Object.assign(this.overrides, incoming);
    },
  };
  assert.deepEqual(await api.client.pullRemoteAssets(packs), { updated: ['hero'], manifest: art });
  assert.deepEqual(packs.overrides, { custom: dataUrl, hero: dataUrl });
  assert.deepEqual(await api.client.pullRemoteAssets(packs, { onlyArt: false }), {
    updated: ['hero', 'gate'],
    manifest: art,
  });
  assert.equal(packs.overrides.gate, dataUrl);
});

test('素材库合并远端素材，持久化同步标记并为本地未上传版本保留同槽编辑', async (t) => {
  const local = dataUrl + 'YQ==';
  const store = new Map([['whaleforge-pack:assets', JSON.stringify({ hero: local })]]);
  substituteGlobal(t, 'indexedDB', undefined);
  substituteGlobal(t, 'localStorage', {
    getItem: (key) => store.get(key) ?? null,
    setItem: (key, value) => store.set(key, value),
  });
  substituteGlobal(
    t,
    'Image',
    class {
      set src(_) {
        queueMicrotask(() => this.onload());
      }
    },
  );
  const packs = new AssetLibrary();
  packs.manifest = manifest;
  const scope = 'team-repo';
  await packs.readCached();
  assert.deepEqual(packs.pendingOverrides(scope), { hero: local });
  let changes = 0;
  packs.addEventListener('change', () => changes++);
  await packs.setSlot('hero', local);
  assert.deepEqual(
    await packs.mergeOverrides({ hero: dataUrl, gate: dataUrl }, { scope, preservePending: true }),
    ['gate'],
  );
  assert.equal(changes, 2);
  assert.deepEqual(packs.pendingOverrides(scope), { hero: local });
  assert.deepEqual((await packs.export()).slots, { hero: local, gate: dataUrl });

  await packs.markSynced(scope, { hero: local });
  const restored = new AssetLibrary();
  restored.manifest = manifest;
  await restored.readCached();
  assert.deepEqual(restored.pendingOverrides(scope), {});
  await restored.reset('hero');
  assert.deepEqual(restored.overrides, { gate: dataUrl });
  await restored.import({ format: 'whaleforge-assets', version: 1, slots: { hero: local } });
  assert.deepEqual(restored.pendingOverrides(scope), { hero: local });
});

test('工坊抽屉互斥和 Esc 关闭，拉取与合并可撤销，发布需确认且检查 SHA', async (t) => {
  const elements = new Map();
  const element = (id) => {
    if (!elements.has(id)) elements.set(id, new MockElement());
    return elements.get(id);
  };
  class MockElement {
    attributes = new Map();
    dataset = {};
    style = {};
    hidden = false;
    children = [];
    classList = { add() {}, toggle() {} };
    clientWidth = 800;
    clientHeight = 600;
    addEventListener() {}
    scrollIntoView() {}
    querySelectorAll() {
      return [];
    }
    setAttribute(key, value) {
      this.attributes.set(key, value);
    }
    focus() {
      document.activeElement = this;
    }
    contains(child) {
      return child === this || this.children.some((item) => item.contains(child));
    }
    append(...children) {
      this.children.push(...children);
    }
    replaceChildren(...children) {
      this.children = children;
    }
    click() {
      if (!this.disabled) return this.onclick?.();
    }
    getContext() {
      return { drawImage() {}, scale() {}, fillRect() {} };
    }
    toDataURL() {
      return dataUrl;
    }
  }

  const getElement = (selector) => element(selector.replace(/^#/, ''));
  const document = {
    body: new MockElement(),
    documentElement: new MockElement(),
    getElementById: getElement,
    querySelector: getElement,
    createElement: () => new MockElement(),
  };
  const window = new EventTarget();
  let resolveReady;
  const ready = new Promise((resolve) => {
    resolveReady = resolve;
  });
  window.parent = { postMessage: ({ event }) => event === 'ready' && resolveReady() };
  const api = mockGitHub();
  const mainProject = { ...sample, name: '云端工程' };
  api.setJson(main, mainProject);
  const replacement = { ...sample.rooms[0], name: '队友提交的口腔' };
  api.setJson(roomPath(replacement.id), buildRoomBundle(replacement));
  api.setJson(artManifest, { ...manifest, slots: {} });

  element('assetDrawer').hidden = true;
  element('syncDrawer').hidden = true;
  element('syncDrawer').append(element('closeSyncDrawer'));
  element('syncConfig').append(element('syncSaveConfig'));
  element('syncConfig').elements = { namedItem: (name) => element('field:' + name) };
  const dialog = element('syncPublishDialog');
  dialog.showModal = () => (dialog.open = true);
  dialog.close = (value) => {
    dialog.open = false;
    dialog.returnValue = value;
    return dialog.onclose();
  };

  const store = new Map();
  for (const [key, value] of Object.entries({
    document,
    window,
    location: { search: '?open=samples/whale-starter.whaleforge.json' },
    localStorage: {
      getItem: (key) => store.get(key) ?? null,
      setItem: (key, value) => store.set(key, value),
    },
    indexedDB: undefined,
    FormData: class {
      *[Symbol.iterator]() {
        yield* Object.entries(config);
      }
    },
    requestAnimationFrame() {},
    Image: class {
      width = 32;
      height = 16;
      set src(_) {
        queueMicrotask(() => this.onload());
      }
    },
    fetch: async (file, options) => {
      if (file.startsWith('https://')) return api.fetch(file, options);
      return jsonResponse(JSON.parse(readFileSync(new URL('../' + file, import.meta.url), 'utf8')));
    },
  })) {
    substituteGlobal(t, key, value);
  }
  saveSyncConfig(DEFAULT_SYNC_CONFIG);
  await import('../js/app.js');
  await ready;
  const app = window.whaleForge;
  t.after(() => clearTimeout(app.timer));

  element('assetsBtn').click();
  assert.equal(element('assetDrawer').hidden, false);
  element('syncBtn').click();
  assert.equal(element('assetDrawer').hidden, true);
  assert.equal(element('syncDrawer').hidden, false);
  assert.equal(element('syncDot').hidden, true);
  assert.equal(element('syncConfig').hidden, false);

  await element('syncConfig').onsubmit({ preventDefault() {} });
  assert.equal(element('syncDot').hidden, false);
  assert.equal(element('syncConfig').hidden, true);
  assert.equal(
    element('syncConnectionText').textContent,
    '已连接 · 小鲸 · whale-interior-exploration',
  );
  assert.equal(element('syncRoomName').textContent, sample.rooms[0].name);
  await element('syncPull').click();
  assert.equal(app.project.name, mainProject.name);
  assert.equal(app.history.undoStack.length, 1);

  const [roomOption] = element('syncRoomList').children;
  const [checkbox, , badge] = roomOption.children[0].children;
  assert.equal(badge.textContent, '替换');
  checkbox.checked = true;
  checkbox.onchange();
  element('syncMerge').click();
  assert.equal(app.room.name, replacement.name);
  const undo = () => {
    const event = new Event('keydown', { cancelable: true });
    Object.assign(event, { key: 'z', metaKey: true });
    window.dispatchEvent(event);
  };
  undo();
  assert.equal(app.room.name, sample.rooms[0].name);
  undo();
  assert.equal(app.project.name, sample.name);

  const writes = () => api.calls.filter(({ method }) => method === 'PUT').length;
  element('syncPublish').click();
  assert.equal(dialog.open, true);
  await dialog.close('cancel');
  assert.equal(writes(), 0);
  api.setJson(main, { ...mainProject, name: '队友新发布' });
  element('syncPublish').click();
  await dialog.close('publish');
  assert.equal(writes(), 0);
  assert.match(element('syncStatus').textContent, /云端主工程已有队友新发布/);

  const escape = new Event('keydown', { cancelable: true });
  Object.assign(escape, { key: 'Escape' });
  window.dispatchEvent(escape);
  assert.equal(element('syncDrawer').hidden, true);
  assert.equal(document.activeElement, element('syncBtn'));
});
