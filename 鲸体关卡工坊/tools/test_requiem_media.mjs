import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import test from 'node:test';
import { AudioPack, acts, cues } from '../js/audio-pack.js';
import { GamepadInput } from '../js/gamepad.js';
import { Adventure } from '../js/campaign-ui.js';
import { CampaignEngine } from '../js/campaign-engine.js';
import { loadArt, Scene } from '../js/campaign-scene.js';
import { Renderer } from '../js/renderer.js';
import {
  loadPixels,
  player,
  whale,
  wall,
  materialAt,
  icon,
} from '../js/pixel-art.js';
import { loadCopy, t, tr, toggleLocale, setLocale } from '../js/requiem-i18n.js';

const read = (path) => readFileSync(new URL('../' + path, import.meta.url));
const json = (path) => JSON.parse(read(path));
const media = 'assets/requiem/';
const manifest = json(media + 'pixel/pixel_manifest.json');
const project = json('samples/whale-requiem-full.whaleforge.json');

test('无 DOM、Image、用户手势或音频设备时可安全调用入口', async () => {
  await import('../js/app.js');
  await loadPixels();
  assert.deepEqual(await loadArt(), {});
  new Renderer().frame(0);
  new Scene().draw();
  const audio = new AudioPack();
  audio.setAct(4);
  audio.unlock();
  await audio.play('jump');
  await new Adventure(audio, {}).start(project);
  assert.equal(audio.context, undefined);
});

test('18 张 PNG、切片与 47 种八邻域掩码均有效', () => {
  const sheets = Object.values(manifest.sheets);
  assert.equal(sheets.length, 18);
  for (const sheet of sheets) {
    const file = read(media + 'pixel/' + sheet.image);
    assert.equal(file.toString('hex', 0, 8), '89504e470d0a1a0a');
    assert.deepEqual(
      [file.readUInt32BE(16), file.readUInt32BE(20)],
      sheet.size,
    );
    for (const track of Object.values(
      sheet.animations ?? sheet.groups ?? sheet.sprites ?? {},
    )) {
      for (const frame of Object.values(track.frames)) {
        const [x, y, w, h] = frame.rect;
        assert.ok(
          w > 0 &&
            h > 0 &&
            x >= 0 &&
            y >= 0 &&
            x + w <= sheet.size[0] &&
            y + h <= sheet.size[1],
          sheet.image,
        );
      }
    }
  }
  assert.equal(
    Object.keys(manifest.sheets.wall_2x2_autotile_sheet.mask_cells).length,
    47,
  );
});

test('渲染使用正确材质面板、动作行、护盾半心以及末端无出接点的尾鳍', async (t) => {
  t.mock.method(globalThis, 'fetch', async () => ({
    ok: true,
    json: async () => manifest,
  }));
  class ImageStub {
    set src(path) {
      this.path = path;
      queueMicrotask(() => this.onload());
    }
  }
  Object.defineProperty(globalThis, 'Image', {
    value: ImageStub,
    configurable: true,
  });
  t.after(() => delete globalThis.Image);
  await loadPixels();
  const calls = [];
  const c = {
    drawImage: (image, ...args) =>
      calls.push([image.path.split('/').pop(), ...args]),
    save() {},
    restore() {},
    scale() {},
    rotate() {},
    translate() {},
  };
  for (const [index, char] of ['H', 'S', 'H', 'S'].entries()) {
    const at = materialAt(
      (x, y) => (x === 0 && y === 0 ? char : '.'),
      index < 2 ? [] : [{ x: 0, y: 0, w: 1, h: 1 }],
    );
    wall(c, 0, 0, at);
    assert.deepEqual(calls.at(-1).slice(1, 3), [
      ((index % 2) * 10 + 3) * 16,
      Math.floor(index / 2) * 80,
    ]);
  }
  const p = { x: 0, y: 0, w: 1, h: 1, facing: 1, grounded: true, vx: 4 };
  player(c, p, 1);
  assert.deepEqual(calls.at(-1).slice(0, 3), ['hippo_base_sheet.png', 128, 32]);
  player(c, { ...p, cling: { axis: 'y' } }, 1);
  assert.deepEqual(calls.at(-1).slice(0, 5), [
    'octopus_hat_cling_sheet.png',
    43,
    0,
    8,
    6,
  ]);
  player(c, { ...p, inflated: true, w: 1.5, h: 1.5 }, 1);
  assert.deepEqual(calls.at(-1).slice(-2), [24, 24]);
  icon(c, 'health', 'shield_half', 0, 0);
  assert.deepEqual(calls.at(-1).slice(0, 3), ['hud_icons_sheet.png', 64, 0]);
  calls.length = 0;
  whale(c, { ...p, born: 0, stun: 0 }, 2);
  assert.equal(
    calls.filter(([name]) => name === 'whale_ghost_body_segments.png').length,
    4,
  );
  assert.equal(calls.at(-1)[0], 'whale_ghost_head_sheet.png');
});

test('六幕、海岸尾声与 32 个独立 SFX 对应 39 个 Opus 文件，总量不超过 8 MB', () => {
  const names = [...acts, ...Object.values(cues)];
  assert.equal(new Set(names).size, 39);
  assert.equal(acts[6], '07_morning_shore_epilogue');
  const files = readdirSync(
    new URL('../' + media + 'audio/', import.meta.url),
  ).sort();
  assert.deepEqual(files, names.map((n) => n + '.ogg').sort());
  let total = 0;
  for (const file of files) {
    const bytes = read(media + 'audio/' + file);
    assert.equal(bytes.toString('ascii', 0, 4), 'OggS');
    assert.ok(bytes.subarray(0, 120).includes(Buffer.from('OpusHead')));
    total += bytes.length;
  }
  assert.ok(total <= 8_000_000);
});

test('异步换幕保留旧曲到新曲就绪，延迟返回的旧请求无法抢播', async () => {
  const a = new AudioPack(),
    requests = new Map(),
    played = [];
  a.context = { state: 'running' };
  a.buffer = (name) => new Promise((resolve) => requests.set(name, resolve));
  a.voice = (name, loop) => {
    assert.ok(loop);
    played.push(name);
    return {
      stop() {
        played.push('-' + name);
      },
    };
  };
  const ready = async (i) => {
    requests.get(acts[i - 1])(acts[i - 1]);
    await Promise.resolve();
  };
  a.setAct(1);
  await ready(1);
  a.setAct(2);
  a.setAct(3);
  await ready(2);
  assert.deepEqual(played, [acts[0]]);
  await ready(3);
  assert.deepEqual(played, [acts[0], acts[2], '-' + acts[0]]);
  a.setAct(3);
  a.setAct(0);
  assert.equal(played.at(-1), '-' + acts[2]);
});

test('橘子只计一次，旧存档由已领取标记还原数量；存档与半心受伤使用各自音效', () => {
  const sounds = [];
  const g = new CampaignEngine(project, { sound: (s) => sounds.push(s) });
  const room = project.rooms.find((r) =>
    r.entities.some((e) => e.type === 'orange'),
  );
  g.go(room.id);
  const orange = g.entities.find((e) => e.type === 'orange');
  Object.assign(g.player, { x: orange.x, y: orange.y });
  g.progress.hearts = 1;
  g.contacts();
  g.contacts();
  assert.equal(g.progress.oranges, 1);
  assert.equal(sounds.filter((n) => n === 'orange').length, 1);
  const save = g.snapshot();
  delete save.progress.oranges;
  assert.equal(new CampaignEngine(project, { save }).progress.oranges, 1);
  g.go('carapace');
  const altar = g.entities.find((e) => e.type === 'checkpoint');
  Object.assign(g.player, { x: altar.x, y: altar.y });
  g.contacts();
  assert.ok(sounds.includes('altar'));
  g.immune = 0;
  g.damage(0.5, 'spike', false);
  assert.equal(sounds.at(-1), 'poke');
});

test('51 房的原作房名、提示、遗迹与叙事可切换语言，兼容自定义名称', async (tcase) => {
  const pack = json('assets/requiem/i18n_8lang.json');
  tcase.mock.method(globalThis, 'fetch', async (path) => ({
    ok: true,
    json: async () => json(path),
  }));
  Object.defineProperty(globalThis, 'document', {
    value: {},
    configurable: true,
  });
  tcase.after(() => delete globalThis.document);
  await loadCopy();
  for (const r of project.rooms) {
    for (const value of [
      r.name,
      r.hint,
      r.instrument?.title,
      r.memoryHint,
      ...r.entities.filter((e) => e.type === 'lore').map((e) => e.props.text),
    ].filter(Boolean)) {
      assert.doesNotMatch(tr(value), /\p{Script=Han}/u, value);
    }
  }
  assert.equal(
    t('hud.health_value', { current: 2.5, max: 3 }),
    'Hearts: 2.5 / 3',
  );
  assert.equal(Object.keys(pack.strings).length, 416);
  const hints = project.rooms.filter((r) => r.hint);
  assert.equal(hints.length, 50);
  for (const language of pack.locales) {
    setLocale(language);
    for (const room of project.rooms) {
      assert.equal(tr(room.name), pack.strings['web.room.' + room.id + '.name'][language]);
      if (room.hint) assert.equal(tr(room.hint), pack.strings['web.room.' + room.id + '.hint'][language]);
      if (room.instrument)
        assert.equal(tr(room.instrument.title), pack.strings['web.relic.' + room.id + '.title'][language]);
    }
    for (const [phrase, key] of Object.entries(pack.phrase_keys))
      assert.equal(tr(phrase), pack.strings[key][language], phrase);
    assert.equal(tr('自定义房间'), '自定义房间');
    assert.equal(tr('toString'), 'toString');
  }
  setLocale('en');
  toggleLocale();
  assert.equal(tr('一线天光'), '一线天光');
  assert.equal(t('web.ui.start'), '开始');
});


test('手柄死区、双摇杆和单摇杆八向瞄准、按键边沿、断开与无权限降级', (tc) => {
  const input = new GamepadInput();
  const pad = { index: 0, axes: [0.24, -0.23, 0, 0], buttons: [] };
  let pads = [];
  const original = Object.getOwnPropertyDescriptor(globalThis, 'navigator');
  const navigator = {};
  Object.defineProperty(globalThis, 'navigator', { configurable: true, value: navigator });
  tc.after(() => original ? Object.defineProperty(globalThis, 'navigator', original) : delete globalThis.navigator);
  assert.deepEqual(input.read(), {});
  navigator.getGamepads = () => pads;
  assert.deepEqual(input.read(), {});
  pads = [null, pad];
  assert.equal(input.read().aim, undefined);
  for (const axes of [[2, 3], [0, 1]]) {
    for (const [i, direction] of ['right', 'downRight', 'down', 'downLeft', 'left', 'upLeft', 'up', 'upRight'].entries()) {
      pad.axes[axes[0]] = Math.cos(i * Math.PI / 4);
      pad.axes[axes[1]] = Math.sin(i * Math.PI / 4);
      assert.equal(input.read().aim, direction);
    }
    pad.axes.fill(0);
  }
  const press = (...ids) => { pad.buttons = []; for (const i of ids) pad.buttons[i] = { pressed: true }; };
  for (const [fire, puff, grip] of [[5, 1, 4], [7, 3, 6]]) {
    press(0, fire, puff, grip, 8, 12, 14);
    const first = input.read();
    assert.deepEqual([first.x, first.y, first.aim], [-1, -1, 'upLeft']);
    for (const field of ['jump', 'jumpPressed', 'firePressed', 'puffPressed', 'tentacle', 'resetPressed'])
      assert.equal(first[field], true, field);
    const held = input.read();
    for (const field of ['jumpPressed', 'firePressed', 'puffPressed', 'resetPressed'])
      assert.equal(held[field], false, field);
    assert.ok(held.jump && held.tentacle);
    pads = [];
    assert.deepEqual(input.read(), {});
    pads = [pad];
  }
  navigator.getGamepads = () => { throw Error('denied'); };
  assert.deepEqual(input.read(), {});
});
