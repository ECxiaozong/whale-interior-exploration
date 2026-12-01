import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { roomFile } from '../js/rooms.js';
import { Renderer } from '../js/renderer.js';

const protocol = 'atlas-widget-v1';
const read = (file) => JSON.parse(readFileSync(new URL('../' + file, import.meta.url)));
const sample = read('samples/whale-starter.whaleforge.json');
const png = 'data:image/png;base64,iVBORw0KGgo=';

class Element {
  attributes = new Map();
  dataset = {};
  style = {};
  classes = new Set();
  classList = {
    add: (...names) => names.forEach((name) => this.classes.add(name)),
    toggle: (name, enabled) => (enabled ? this.classes.add(name) : this.classes.delete(name)),
  };
  clientWidth = 800;
  clientHeight = 600;
  getContext = () => ({ drawImage() {}, scale() {}, fillRect() {} });
  toDataURL = (type) => {
    assert.ok(type === undefined || type === 'image/png');
    return png;
  };
  addEventListener() {}
  querySelectorAll() {
    return [];
  }
  setAttribute(name, value) {
    this.attributes.set(name, value);
  }
  getAttribute(name) {
    return this.attributes.get(name);
  }
  click() {
    return this.onclick?.();
  }
  focus() {}
}

test('Atlas 握手、两种消息入口、保存按钮和快捷键回写画板', async (t) => {
  const elements = new Map();
  const $ = (id) => {
    if (id.includes(' ')) return null;
    if (!elements.has(id)) elements.set(id, new Element());
    return elements.get(id);
  };
  $('#assetDrawer').hidden = true;
  const document = {
    body: new Element(),
    documentElement: new Element(),
    querySelector: $,
    createElement: () => new Element(),
  };
  const window = new EventTarget();
  const legacy = [];
  window.parent = { postMessage: (message) => legacy.push(message) };
  const sent = [];
  let fromBridge;
  let ready;
  const started = new Promise((resolve) => {
    ready = resolve;
  });
  window.LivingAtlasWidget = {
    version: protocol,
    onMessage(handler) {
      fromBridge = handler;
    },
    send(message) {
      sent.push(message);
      if (message.type === 'ready') ready();
    },
  };
  for (const [key, value] of Object.entries({
    document,
    window,
    location: { search: '' },
    localStorage: { getItem: () => null },
    requestAnimationFrame() {},
    fetch: async (file) => ({ ok: true, json: async () => read(file) }),
    Image: class {
      width = 32;
      height = 16;
      set src(_) {
        queueMicrotask(() => this.onload());
      }
    },
  })) {
    const original = Object.getOwnPropertyDescriptor(globalThis, key);
    Object.defineProperty(globalThis, key, { configurable: true, value });
    t.after(() =>
      original ? Object.defineProperty(globalThis, key, original) : delete globalThis[key],
    );
  }
  await import('../js/app.js');
  await started;
  const app = window.whaleForge;
  t.after(() => {
    clearTimeout(app.timer);
    clearTimeout(app.toastTimer);
  });
  assert.equal(read('manifest.json').widget.protocol, protocol);
  assert.deepEqual(sent, [{ protocol, type: 'ready' }]);
  assert.equal(legacy[0].event, 'ready');

  const project = { ...sample, name: '画板工程' };
  fromBridge({
    protocol,
    type: 'init',
    file: { content: JSON.stringify(project) },
    params: { room: 'room_05_brain', mode: 'play' },
  });
  assert.equal(app.project.name, project.name);
  assert.ok(document.body.classes.has('embed'));
  assert.equal(app.play.world.room.id, 'room_05_brain');

  const post = (data, source = window.parent) => {
    const event = new Event('message');
    Object.assign(event, { data, source });
    return window.dispatchEvent(event);
  };
  const init = {
    protocol,
    type: 'init',
    content: { ...project, name: '来自父窗口' },
    params: { room: 'room_01_mouth', mode: 'edit' },
  };
  post(init);
  assert.equal(app.project.name, '来自父窗口');
  assert.equal(app.play.active, false);
  assert.equal(app.roomId, 'room_01_mouth');
  post({ ...init, content: project }, window);
  assert.equal(app.project.name, '来自父窗口');

  const art = [];
  app.renderer.roomArt = (context, ...args) => {
    assert.equal(context.imageSmoothingEnabled, false);
    art.push(args);
  };
  app.selected = { id: 'selection' };
  await $('#save').click();
  const expectedThumbsByRoom = Object.fromEntries(app.project.rooms.map((r) => [r.id, png]));
  assert.deepEqual(sent.at(-1), {
    protocol,
    type: 'save',
    content: JSON.stringify(app.project, null, 2),
    thumbnailDataUrl: png,
    thumbnailsByRoom: expectedThumbsByRoom,
    params: { room: 'room_01_mouth', mode: 'edit' },
  });
  assert.equal(art.length, app.project.rooms.length);
  assert.deepEqual(art[0], [app.room, 0.8]);
  fromBridge({ protocol, type: 'saved', ok: true });
  assert.equal($('#toast').textContent, '已保存回画板');

  // --- Living Atlas v2 Layer 1 + Layer 2 + Layer 3 验证 ---
  const manifest = read('manifest.json');
  assert.deepEqual(manifest.widget.inline, {
    supported: true,
    actionLabel: '直接试玩',
    minWidth: 360,
    minHeight: 220,
  });

  // Layer 1: presentation='inline' + hostTheme + 默认进入 play
  fromBridge({
    protocol,
    type: 'init',
    presentation: 'inline',
    hostTheme: { mode: 'light', accent: '#2563eb' },
    cardKey: 'card_mouth',
    cardKeysByRoom: { room_01_mouth: 'card_mouth', room_05_brain: 'card_brain' },
    content: JSON.stringify(project),
    params: { room: 'room_01_mouth' },
    marks: [
      { id: 'm1', kind: 'question', note: '口腔牙齿节拍再慢一点', target_title: '01 口腔', resolved: false },
      { id: 'm2', kind: 'approved', note: '风道通过', target_title: '04 风道', resolved: true },
    ],
  });
  assert.ok(document.body.classes.has('atlas-inline'));
  assert.ok(document.body.classes.has('atlas-theme-light'));
  assert.equal(document.body.dataset.hostTheme, 'light');
  assert.equal(app.play.active, true);
  assert.equal($('#atlasMarksBtn').hidden, true);

  // Layer 2: save 同时携带 thumbnailsByRoom 与 thumbnailsByKey
  await $('#save').click();
  assert.deepEqual(sent.at(-1).thumbnailsByKey, {
    card_mouth: png,
    card_brain: png,
  });
  assert.equal(Object.keys(sent.at(-1).thumbnailsByRoom).length, project.rooms.length);

  // 切回 expanded / modal 后显示批注按钮，测试 Layer 3 resolveMark + markResolved
  fromBridge({
    protocol,
    type: 'init',
    presentation: 'modal',
    hostTheme: 'dark',
    content: JSON.stringify(project),
    params: { room: 'room_01_mouth', mode: 'edit' },
    marks: [
      { id: 'm1', kind: 'question', note: '口腔牙齿节拍再慢一点', target_title: '01 口腔', resolved: false },
    ],
  });
  assert.ok(!document.body.classes.has('atlas-inline'));
  assert.ok(!document.body.classes.has('atlas-theme-light'));
  assert.equal($('#atlasMarksBtn').hidden, false);
  assert.equal($('#atlasMarksCount').textContent, '1');
  await app.atlasV2.resolveMark('m1', '已放慢牙齿节拍');
  assert.deepEqual(sent.at(-1), {
    protocol,
    type: 'resolveMark',
    markId: 'm1',
    resolution: '已放慢牙齿节拍',
  });
  fromBridge({ protocol, type: 'markResolved', markId: 'm1', ok: true });
  assert.equal($('#atlasMarksCount').textContent, '0');
  assert.equal($('#atlasMarksCount').hidden, true);

  // Layer 3 (v0.26.3): createMark 带坐标锚点 + markCreated 回执 + focusTarget.match 字符串坐标定位
  await app.atlasV2.createMark('这里断崖略宽', 'risk', { room: 'room_02_cliff', x: 14, y: 9 });
  assert.deepEqual(sent.at(-1), {
    protocol,
    type: 'createMark',
    kind: 'risk',
    text: '这里断崖略宽',
    anchor: { room: 'room_02_cliff', x: 14, y: 9 },
  });
  fromBridge({
    protocol,
    type: 'markCreated',
    ok: true,
    mark: {
      id: 'm3',
      kind: 'risk',
      text: '这里断崖略宽',
      resolved: false,
      anchor: { room: 'room_02_cliff', x: '14', y: '9' },
    },
  });
  assert.equal($('#atlasMarksCount').textContent, '1');

  // Layer 2: 工坊切房主动上报 roomChanged；宿主 focusTarget.match 静默定位且选中实体/坐标
  const sentBeforeRoom = sent.length;
  app.setRoom('room_02_cliff');
  assert.equal(sent.length, sentBeforeRoom + 1);
  assert.equal(sent.at(-1).type, 'roomChanged');
  assert.equal(sent.at(-1).room, 'room_02_cliff');

  const sentBeforeFocus = sent.length;
  const targetEntity = project.rooms[4].entities[0];
  fromBridge({
    protocol,
    type: 'focusTarget',
    match: { room: 'room_05_brain', x: '12', y: '6', entityId: targetEntity.id },
  });
  assert.equal(app.roomId, 'room_05_brain');
  assert.equal(app.selected.id, targetEntity.id);
  assert.equal(sent.length, sentBeforeFocus);

  fromBridge({
    ...init,
    content: JSON.stringify(project),
    params: { mode: 'play', room: 'room_05_brain' },
  });
  const shortcut = new Event('keydown', { cancelable: true });
  Object.assign(shortcut, { ctrlKey: true, key: 's' });
  assert.equal(window.dispatchEvent(shortcut), false);
  assert.deepEqual(sent.at(-1).params, { room: 'room_05_brain', mode: 'play' });
  fromBridge({ protocol, type: 'saved', ok: false });
  assert.equal($('#toast').textContent, '保存失败，请重试');

  app.play.toggle();
  const untouched = app.project.rooms[1];
  const replacement = { ...app.room, name: '合并更新' };
  const addition = { ...app.room, id: 'new_room', name: '合并新房' };
  const file = (room) => ({
    name: room.id + '.room.json',
    text: async () => JSON.stringify(roomFile(room)),
  });
  const merge = (...files) => $('#fileRooms').onchange({ target: { files } });
  await merge(file(replacement), { name: 'bad.room.json', text: async () => '{}' });
  assert.equal(app.room.name, project.rooms[4].name);
  assert.equal(app.history.undoStack.length, 0);
  await merge(file(replacement), file(addition));
  assert.equal(app.project.rooms[1], untouched);
  assert.equal(app.room.name, replacement.name);
  assert.deepEqual(app.project.rooms.at(-1), addition);
  $('#undo').click();
  assert.deepEqual(app.project, project);
  $('#redo').click();
  assert.deepEqual(app.project.rooms.at(-1), addition);
});

test('牙齿绘制只使用上下透明精灵', () => {
  const teeth = sample.rooms[0].entities.find(({ type }) => type === 'teeth');
  const top = { width: 32, height: 16 };
  const bottom = { width: 32, height: 16 };
  const renderer = { app: { packs: { images: { teeth_down: top, teeth_up: bottom } } } };
  const images = [];
  const context = {
    save() {},
    beginPath() {},
    rect() {},
    clip() {},
    drawImage: (image) => images.push(image),
    restore() {},
  };
  Renderer.prototype.teeth.call(renderer, context, teeth, 0);
  assert.deepEqual(images, [top, bottom]);
});
