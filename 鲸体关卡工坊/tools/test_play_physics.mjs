import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { clone, edgeLinks, layoutRooms, roomsOverlap, TYPES, validate } from '../js/schema.js';
import { Play, PlayWorld, STEP } from '../js/play.js';

function entity(type, x, y, props = {}, { w, h, id } = {}) {
  const [, width, height, defaults] = TYPES[type];
  return {
    id: id ?? type,
    type,
    x,
    y,
    w: w ?? width,
    h: h ?? height,
    props: { ...defaults, ...props },
  };
}

function room({ cols = 36, rows = 24, floor = 20, material = 'S', entities, tiles = [] } = {}) {
  const terrain = Array.from({ length: rows }, () => Array(cols).fill('.'));
  if (floor !== null) terrain[floor].fill(material);
  for (const [x, y, tile] of tiles) terrain[y][x] = tile;
  return {
    id: 'test',
    cols,
    rows,
    decos: [],
    terrain: terrain.map((row) => row.join('')),
    entities: entities ?? [entity('spawn', 12, (floor ?? 10) - 1)],
  };
}

function steps(world, count, input = {}) {
  for (let frame = 0; frame < count; frame++) world.step(input);
}

function until(world, predicate, input = {}, limit = 180) {
  for (let i = 0; i < limit && !predicate(world); i++) world.step(input);
  assert.ok(predicate(world), '目标状态未达到：' + JSON.stringify(world.player));
}

function near(result, expected, tolerance = 0.02) {
  assert.ok(
    Math.abs(result - expected) <= tolerance,
    `实测 ${result}，预期 ${expected} ± ${tolerance}`,
  );
}

function jump(world, input = {}) {
  world.step({ ...input, jumpPressed: true, jump: true });
}

function fire(world, aim, input = {}) {
  world.step({ ...input, firePressed: true, aim });
}

function apex(world, input = {}) {
  until(world, (current) => current.hitstop === 0 && current.player.vy >= 0, input);
  return world.player.y;
}

test('普通跳约 3 格，松键截短，空中没有二段跳', () => {
  const full = new PlayWorld(room());
  const start = full.player.y;
  jump(full);
  steps(full, 4, { jump: true });
  jump(full);
  near(start - apex(full, { jump: true }), 3.04);

  const short = new PlayWorld(room());
  jump(short);
  steps(short, 4, { jump: true });
  assert.ok(start - apex(short) < 2);
});

test('90ms 土狼时间与 120ms 跳跃缓冲', () => {
  const tiles = Array.from({ length: 7 }, (_, i) => [i + 4, 13, 'S']);
  const ledge = room({ floor: 18, entities: [entity('spawn', 8, 12)], tiles });
  const coyote = new PlayWorld(ledge);
  until(coyote, (world) => !world.player.grounded, { x: 1 });
  steps(coyote, 3, { x: 1 });
  jump(coyote, { x: 1 });
  assert.ok(coyote.player.vy < -12);

  const tooLate = new PlayWorld(ledge);
  until(tooLate, (world) => !world.player.grounded, { x: 1 });
  steps(tooLate, 7, { x: 1 });
  jump(tooLate, { x: 1 });
  assert.ok(tooLate.player.vy > 0);

  const buffered = new PlayWorld(room({ entities: [entity('spawn', 8, 15)] }));
  until(buffered, (world) => world.player.y > 17.7);
  jump(buffered);
  until(buffered, (world) => world.player.vy < -12, { jump: true }, 8);
});

test('硬地 5 格 + 打空气 3 格，顿帧 2 帧并保留首次空气反冲', () => {
  const world = new PlayWorld(room({ material: 'H' }));
  const start = world.player.y;
  fire(world, 'down');
  assert.equal(world.hitstop, 2);
  assert.ok(world.player.airShot);
  steps(world, 2);
  assert.equal(world.player.y, start);
  near(start - apex(world), 5);
  fire(world, 'down');
  assert.equal(world.player.airShot, false);
  near(start - apex(world), 8);
  fire(world, 'down');
  assert.ok(world.player.vy >= 0);
  until(world, (state) => state.player.grounded);
  assert.ok(world.player.airShot);
});

test('软肉壁吸收射击，擦墙与滑落不恢复空中虾', () => {
  const tiles = Array.from({ length: 17 }, (_, y) => [8, y + 2, 'S']);
  const world = new PlayWorld(room({ tiles, entities: [entity('spawn', 9, 10)] }));
  fire(world, 'left');
  assert.equal(world.player.x, 9);
  assert.equal(world.hitstop, 0);
  assert.equal(world.player.airShot, true);
  assert.match(world.tip.text, /软肉壁/);

  steps(world, 8);
  fire(world, 'right', { x: -1 });
  assert.ok(!world.player.airShot);
  steps(world, 18, { x: -1 });
  assert.equal(world.player.x, 9);
  assert.ok(world.player.vy > 0 && !world.player.grounded && !world.player.airShot);
  fire(world, 'left');
  assert.ok(world.player.vy > 0);
  until(world, (state) => state.player.grounded);
  assert.ok(world.player.airShot);
});

test('双硬墙连续蹬墙上升，左右交替并保留空气反冲', () => {
  const tiles = Array.from({ length: 20 }, (_, y) => [
    [7, y, 'H'],
    [14, y, 'H'],
  ]).flat();
  const world = new PlayWorld(room({ floor: 21, tiles, entities: [entity('spawn', 8, 17)] }));
  const start = world.player.y;
  for (const aim of ['left', 'right', 'left']) {
    fire(world, aim);
    assert.equal(world.hitstop, 2);
    until(world, (state) => state.hitstop === 0 && !state.player.recoil);
    near(world.player.x, aim === 'left' ? 13 : 8);
    assert.ok(world.player.airShot);
  }
  assert.ok(start - world.player.y > 7);
});

test('手枪虾横向反冲爆发后缓出，低重力平飞后恢复下落', () => {
  const world = new PlayWorld(room({ entities: [entity('spawn', 12, 5)] }));
  const startY = world.player.y;
  const deltas = [];
  for (let tick = 0; tick < 11; tick++) {
    const x = world.player.x;
    world.step(tick === 0 ? { firePressed: true, aim: 'left' } : {});
    deltas.push(world.player.x - x);
    if (tick === 7) {
      assert.ok(world.player.y - startY < 0.04);
      assert.ok(world.player.vy < 0.5);
    }
  }
  assert.ok(deltas[0] > 0.55 && deltas[0] > deltas[4] && deltas[4] > deltas[8]);
  near(
    deltas.reduce((a, b) => a + b, 0),
    3,
    1e-8,
  );
  assert.equal(world.player.recoil, null);
  assert.equal(world.player.glide, 0);
  const vy = world.player.vy;
  world.step();
  near(world.player.vy - vy, 46 * STEP, 1e-8);
});

test('手枪虾 0.75 格盒扫掠命中偏离中线的目标，宽度外的目标仍落空', () => {
  function shoot(y) {
    const world = new PlayWorld(room({ tiles: [[9, 10, 'H']], entities: [entity('spawn', 8, y)] }));
    fire(world, 'right');
    return world;
  }
  assert.equal(shoot(9.14).hitstop, 2);
  const miss = shoot(9.12);
  assert.equal(miss.hitstop, 0);
  assert.equal(miss.player.airShot, false);
});

test('章鱼吸附距离为 0.42 格，超过范围继续下落', () => {
  function cling(x) {
    const tiles = Array.from({ length: 6 }, (_, y) => [7, y + 7, 'S']);
    const world = new PlayWorld(room({ tiles, entities: [entity('spawn', x, 9)] }));
    world.step({ tentacle: true });
    return world.player;
  }
  const attached = cling(8.419);
  assert.equal(attached.cling?.direction, -1);
  near(attached.x, 8, 1e-8);
  assert.equal(attached.vy, 0);
  const outside = cling(8.421);
  assert.equal(outside.cling, null);
  assert.ok(outside.vy > 0);
});

function keyboardPlay(t, rooms, roomId, spawnId) {
  globalThis.window = new EventTarget();
  globalThis.requestAnimationFrame = () => {};
  t.after(() => {
    delete globalThis.window;
    delete globalThis.requestAnimationFrame;
  });
  const app = {
    canvas: { focus() {} },
    updateUI() {},
    notify() {},
    project: { rooms },
    setRoom(id, spawn, { seamless = false } = {}) {
      this.roomId = id;
      this.room = rooms.find((room) => room.id === id);
      if (!seamless) play.reset(spawn);
    },
  };
  const play = new Play(app);
  play.active = true;
  app.setRoom(roomId, spawnId);
  play.frame(0);
  let frame = 0;
  return {
    play,
    key(code, down = true) {
      const event = new Event(down ? 'keydown' : 'keyup', { cancelable: true });
      Object.defineProperty(event, 'code', { value: code });
      assert.equal(window.dispatchEvent(event), !down);
    },
    advance() {
      play.frame((++frame * 1000) / 60);
    },
  };
}

test('同时按方向键时，W/S 的射击方向优先于后按的 A/D', (t) => {
  const settings = room({ entities: [entity('spawn', 12, 5)] });
  const keys = keyboardPlay(t, [settings], settings.id);
  for (const [vertical, horizontal, expected] of [
    ['KeyW', 'KeyD', 1],
    ['KeyS', 'KeyA', -1],
  ]) {
    keys.play.reset();
    keys.key(vertical);
    keys.key(horizontal);
    keys.key('KeyJ');
    keys.advance();
    const trace = keys.play.world.effects.find((effect) => effect.kind === 'trace');
    assert.equal(trace.x, trace.origin.x);
    assert.equal(Math.sign(trace.origin.y - trace.y), expected);
    keys.key('KeyJ', false);
    keys.key(horizontal, false);
    keys.key(vertical, false);
  }
});

test('河豚卡住一格坑口，收缩后穿过，叠加反冲严格 75%', () => {
  const tiles = Array.from({ length: 15 }, (_, x) => (x === 7 ? [] : [[x, 10, 'S']])).flat();
  const narrow = new PlayWorld(room({ tiles, entities: [entity('spawn', 7, 6)] }));
  steps(narrow, 95, { inflate: true });
  assert.equal(narrow.player.w, 1.5);
  assert.equal(narrow.player.h, 1.5);
  near(narrow.player.y + narrow.player.h, 10);
  assert.ok(narrow.player.grounded);
  steps(narrow, 24);
  assert.equal(narrow.player.w, 1);
  assert.ok(narrow.player.y > 10);

  for (const inflated of [false, true]) {
    const horizontal = new PlayWorld(room({ entities: [entity('spawn', 12, 5)] }));
    horizontal.resizePlayer(inflated);
    const startX = horizontal.player.x;
    fire(horizontal, 'left', { inflate: inflated });
    until(horizontal, (state) => !state.player.recoil, { inflate: inflated });
    near(horizontal.player.x - startX, inflated ? 2.25 : 3, 1e-8);

    const vertical = new PlayWorld(room({ material: 'H' }));
    vertical.resizePlayer(inflated);
    const startY = vertical.player.y;
    fire(vertical, 'down', { inflate: inflated });
    near(startY - apex(vertical, { inflate: inflated }), inflated ? 3.75 : 5);
  }
});

test('河豚无风下落上限为 28%，普通态可推箱而河豚推不动', () => {
  const tall = room({ rows: 80, floor: 75, entities: [entity('spawn', 8, 6)] });
  const normal = new PlayWorld(tall);
  const inflated = new PlayWorld(tall);
  steps(normal, 100);
  steps(inflated, 100, { inflate: true });
  near(inflated.player.vy / normal.player.vy, 0.28, 1e-8);

  const world = new PlayWorld(
    room({ entities: [entity('spawn', 5, 19), entity('bone_box', 7, 19)] }),
  );
  steps(world, 28, { x: 1, inflate: true });
  near(world.blocks[0].x, 7);
  steps(world, 28, { x: 1 });
  assert.ok(world.blocks[0].x > 8);
});

test('盐块溶解后只抬升同频道液面与浮板，并托住站在板上的角色', () => {
  const settings = room({
    entities: [
      entity('spawn', 22, 15),
      entity('acid', 8, 16, { channel: 'salt', risePerSalt: 2 }),
      entity('acid', 20, 17, { channel: 'salt', risePerSalt: 2 }),
      entity('acid', 26, 16, { channel: 'other' }),
      entity('salt_block', 8, 12),
      entity('float_platform', 21, 16, { channel: 'salt' }),
      entity('float_platform', 26, 15, { channel: 'other' }),
    ],
  });
  const saved = clone(settings);
  const world = new PlayWorld(settings);
  until(world, (state) => state.blocks[0].dissolve > 0);
  assert.ok(world.acids[0].rise > 0 && world.acids[0].rise < 2);
  steps(world, 60);
  assert.ok(world.blocks[0].removed);
  assert.deepEqual(
    world.acids.map((acid) => acid.rise),
    [2, 2, 0],
  );
  assert.deepEqual(
    world.platforms.map((platform) => platform.y),
    [14, 15],
  );
  near(world.player.y, 13);
  world.reset();
  assert.equal(world.acids[0].rise, 0);
  assert.equal(world.platforms[0].y, 16);
  assert.equal(world.blocks[0].dissolve, 0);
  assert.deepEqual(settings, saved);
});

test('硬骨箱稳定滑 3 格，双压板延时开门，靠墙提前停', () => {
  const entities = [
    entity('spawn', 8, 19),
    entity('bone_box', 10, 19),
    entity('pressure_plate', 8, 19, {}, { id: 'a' }),
    entity('pressure_plate', 13, 19, {}, { id: 'b' }),
    entity('gate', 19, 17),
  ];
  const world = new PlayWorld(room({ entities }));
  world.step();
  assert.equal(world.gates[0].open, 0);
  fire(world, 'right');
  assert.equal(world.hitstop, 2);
  steps(world, 31);
  near(world.blocks[0].x, 13, 1e-8);
  assert.ok(world.plates.every((plate) => plate.active));
  assert.equal(world.plates[0].pressed, false);
  assert.ok(world.plates[0].timer < 1.5);
  assert.equal(world.gates[0].open, 1);
  steps(world, 100);
  assert.equal(world.plates[0].active, false);
  assert.equal(world.gates[0].open, 0);

  const blocked = new PlayWorld(room({ entities, tiles: [[12, 19, 'H']] }));
  fire(blocked, 'right');
  steps(blocked, 31);
  near(blocked.blocks[0].x, 11, 1e-8);
});

test('章鱼悬停、攀爬和蹬离，并从另一侧倒退拉箱', () => {
  const tiles = Array.from({ length: 14 }, (_, y) => [7, y + 2, 'S']);
  const world = new PlayWorld(room({ tiles, entities: [entity('spawn', 8, 9)] }));
  steps(world, 20, { tentacle: true });
  near(world.player.y, 9);
  steps(world, 15, { tentacle: true, y: -1 });
  near(world.player.y, 8.35);
  jump(world, { tentacle: true });
  steps(world, 5, { tentacle: true, jump: true });
  assert.ok(!world.player.cling && world.player.x > 8.2);

  const pull = new PlayWorld(
    room({ entities: [entity('spawn', 8, 19), entity('bone_box', 9, 19)] }),
  );
  steps(pull, 25, { x: -1, tentacle: true });
  assert.ok(pull.blocks[0].x < 7.5);
  near(pull.blocks[0].x - pull.player.x, 1);
});

test('虾击骨刺栓只晃动，章鱼蓄力 0.35 秒联通对应风道', () => {
  const entities = [
    entity('spawn', 8, 19),
    entity('bone_plug', 9, 18),
    entity('wind', 10, 11, { channel: 'W1', dir: 'up', active: false }, { h: 9 }),
    entity('wind', 20, 11, { channel: 'W2', dir: 'up', active: false }, { h: 9 }),
  ];
  const world = new PlayWorld(room({ entities }));
  fire(world, 'right');
  assert.ok(world.plugs[0].shake > 0 && !world.plugs[0].removed);
  assert.match(world.tip.text, /章鱼/);
  steps(world, 20, { tentacle: true });
  assert.equal(world.winds[0].props.active, false);
  world.step({ tentacle: true });
  assert.ok(world.plugs[0].removed);
  assert.deepEqual(
    world.winds.map((wind) => wind.props.active),
    [true, false],
  );
  world.reset();
  assert.equal(world.winds[0].props.active, false);
  assert.ok(!world.plugs[0].removed);
});

test('镜面投影提供单向支点，反射竖直风向', () => {
  const world = new PlayWorld(
    room({
      tiles: [[8, 15, 'H']],
      entities: [
        entity('spawn', 8, 5),
        entity('mirror_line', 4, 12, {}, { w: 12 }),
        entity('wind', 11, 15, { dir: 'down' }, { w: 2, h: 3 }),
      ],
    }),
  );
  until(world, (state) => state.player.mirrorContact);
  near(world.player.y + 1, 9);
  assert.deepEqual(world.windAt({ x: 11, y: 8, w: 1, h: 1 }), { x: 0, y: -1 });
});

test('危险闪白 9 帧，破坏与点火留到手动重置', () => {
  const settings = room({
    tiles: [[11, 19, 'B']],
    entities: [entity('spawn', 9, 19), entity('candle', 10, 19), entity('spike', 14, 19)],
  });
  const world = new PlayWorld(settings);
  fire(world, 'right');
  assert.equal(world.terrain[19][11], '.');
  assert.ok(world.entities.find((item) => item.type === 'candle').props.lit);
  until(world, (state) => state.deathFrames === 9, { x: 1 });
  steps(world, 8);
  assert.equal(world.deathFrames, 1);
  steps(world, 1);
  assert.equal(world.deathFrames, 0);
  assert.equal(world.player.x, 9);
  assert.equal(world.terrain[19][11], '.');
  world.reset();
  assert.equal(world.terrain[19][11], 'B');
  assert.equal(world.entities.find((item) => item.type === 'candle').props.lit, false);
});

const sample = JSON.parse(
  readFileSync(new URL('../samples/whale-starter.whaleforge.json', import.meta.url)),
);
assert.deepEqual(validate(sample), []);
const [mouth, cliff, switches, wind, brain] = sample.rooms;
const enter = (room) => new PlayWorld(room, { project: sample });
const right = { x: 1 };
const left = { x: -1 };
const jumpHeld = { jump: true };
const jumpRight = { ...right, ...jumpHeld };
const jumpLeft = { ...left, ...jumpHeld };

function climbCliffBank(world) {
  until(world, () => world.player.x > 1.8, right);
  for (let step = 0; step < 2; step++) {
    jump(world, right);
    until(world, () => world.player.grounded, jumpRight);
  }
}

test('旧工程按房间尺寸或总览位置补齐世界坐标，混合工程保留已摆好的房间', () => {
  const fixed = { ...room({ cols: 6, rows: 4, floor: 3 }), id: 'fixed', worldX: 0, worldY: 0 };
  const samePlace = {
    ...room({ cols: 4, rows: 3, floor: 2 }),
    id: 'overlap',
    overview: { x: 0, y: 0 },
  };
  const upper = { ...samePlace, id: 'upper', overview: { x: -328, y: -242 } };
  const plain = { ...samePlace, id: 'plain', overview: undefined };
  const placed = layoutRooms([samePlace, upper, plain, fixed]);
  assert.deepEqual(
    placed.map(({ worldX, worldY }) => [worldX, worldY]),
    [
      [6, 0],
      [-8, -6],
      [10, 0],
      [0, 0],
    ],
  );
  assert.ok(
    placed.every((item, i) => !placed.slice(i + 1).some((other) => roomsOverlap(item, other))),
  );
  assert.equal(placed.at(-1), fixed);
  assert.equal(samePlace.worldX, undefined);
});

function offsetNeighbors() {
  const wall = (x, firstOpen) =>
    Array.from({ length: 13 }, (_, y) => [x, y, y >= firstOpen && y < firstOpen + 3 ? '.' : 'S']);
  return [
    {
      ...room({
        cols: 8,
        rows: 13,
        floor: 8,
        tiles: wall(7, 5),
        entities: [entity('spawn', 4, 7)],
      }),
      id: 'left',
      worldX: -5,
      worldY: -3,
    },
    {
      ...room({ cols: 8, rows: 13, floor: 10, tiles: wall(0, 7) }),
      id: 'right',
      worldX: 3,
      worldY: -5,
    },
  ];
}

test('水平过缝并原路返回，位置和速度与无接缝地形一致', () => {
  const [a, b] = offsetNeighbors();
  const world = new PlayWorld(a, { project: { rooms: [a, b] } });
  const reference = new PlayWorld(room({ floor: 10, entities: [entity('spawn', 4, 9)] }));
  const player = world.player;
  const travel = (input, target) => {
    for (let tick = 0; tick < 90 && world.room !== target; tick++) {
      world.step(input);
      reference.step(input);
      near(world.room.worldX + player.x, a.worldX + reference.player.x, 1e-8);
      near(world.room.worldY + player.y, b.worldY + reference.player.y, 1e-8);
      near(player.vx, reference.player.vx, 1e-8);
      near(player.vy, reference.player.vy, 1e-8);
    }
    assert.equal(world.room, target);
    assert.equal(world.player, player);
    assert.equal(world.transition, null);
  };
  travel(right, b);
  near(player.y, 9);
  assert.ok(player.vx > 6);
  travel(left, a);
  near(player.y, 7);
  assert.ok(player.vx < -6);
});

test('空中膨胀反冲穿过缺口，保留虾光、速度和尾迹的世界位置', () => {
  const [a, b] = offsetNeighbors();
  const world = new PlayWorld(a, { project: { rooms: [a, b] } });
  const reference = new PlayWorld(room({ floor: 10, entities: [entity('spawn', 4, 9)] }));
  const p = world.player;
  const inflated = { ...right, inflate: true };
  const drive = (input) => {
    world.step(input);
    reference.step(input);
  };
  for (let tick = 0; tick < 90 && p.x <= 6.1; tick++) drive(inflated);
  drive({ ...inflated, jump: true, jumpPressed: true });
  drive({ ...inflated, jump: true, firePressed: true, aim: 'left' });
  for (let tick = 0; tick < 10 && world.room === a; tick++) drive({ ...inflated, jump: true });
  assert.equal(world.room, b);
  assert.ok(p.inflated && p.skillFlight && !p.airShot && p.recoil);
  assert.ok(p.vx > 0);
  near(p.x + 8, reference.player.x, 1e-8);
  near(p.y, reference.player.y, 1e-8);
  near(p.vx, reference.player.vx, 1e-8);
  near(p.vy, reference.player.vy, 1e-8);
  assert.ok(p.trail.length > 1);
  for (const [index, point] of p.trail.entries()) {
    near(point.x + 8, reference.player.trail[index].x, 1e-8);
    near(point.y, reference.player.trail[index].y, 1e-8);
  }
});

test('相邻房间封墙会挡住角色，地图外侧和顶部挡住角色，底部深渊重生', () => {
  const [a, b] = offsetNeighbors();
  b.terrain[9] = 'S' + b.terrain[9].slice(1);
  const wall = new PlayWorld(a, { project: { rooms: [a, b] } });
  steps(wall, 90, right);
  assert.equal(wall.room, a);
  near(wall.player.x, a.cols - wall.player.w, 1e-8);

  const empty = new PlayWorld(room({ floor: null, entities: [entity('spawn', 0, 0)] }));
  assert.equal(empty.sweep(empty.player, 'x', -1).distance, 0);
  assert.equal(empty.sweep(empty.player, 'y', -1).distance, 0);
  until(empty, () => empty.deathFrames > 0);
  steps(empty, 9);
  near(empty.player.y, 0);
});

test('从口腔出生点按键通过五间示范房，沿五个缺口回到口腔高台', () => {
  const links = edgeLinks(sample.rooms);
  assert.equal(links.length, 5);
  assert.ok(links.every(({ start, end }) => end - start === 3));
  const world = enter(mouth);
  const p = world.player;
  const rooms = [world.room.id];
  const drive = world.step.bind(world);
  world.step = (input) => {
    const from = world.room;
    drive(input);
    if (from !== world.room) rooms.push(world.room.id);
    assert.equal(world.deathFrames, 0);
    assert.equal(world.transition, null);
    assert.equal(world.player, p);
  };

  steps(world, 15);
  until(world, () => world.room === cliff, right, 240);
  climbCliffBank(world);
  until(world, () => p.x > 10.15, right);
  assert.ok(!p.grounded && p.vy > 0 && p.airShot);
  fire(world, 'left');
  until(world, () => world.room === switches, right);

  until(world, () => p.x > 7.95, right);
  assert.ok(world.plates[0].pressed);
  fire(world, 'right');
  steps(world, 24);
  assert.ok(world.plates[0].active && world.plates[1].pressed);
  assert.equal(world.gates[0].open, 1);
  near(world.blocks[0].x, 13);
  until(world, () => p.x > 11.92, right);
  jump(world, right);
  until(world, () => p.x > 15.5, jumpRight);
  until(world, () => world.blocks[1].dissolve > 0, right);
  steps(world, 45);
  near(world.acids[0].rise, 1.5);
  near(world.platforms[0].y, 9.5);
  jump(world, right);
  until(world, () => p.x > 23.7, jumpRight);
  near(p.y + p.h, world.platforms[0].y);
  steps(world, 13);
  jump(world, right);
  until(world, () => p.x > 29 && p.grounded, jumpRight);
  jump(world);
  until(world, () => p.grounded, jumpHeld);
  until(world, () => p.x < 27.4, left);
  jump(world, left);
  until(world, () => p.x < 24.25, jumpLeft);
  until(world, () => p.grounded, jumpHeld);
  until(world, () => p.x < 22.9, left);
  steps(world, 6);
  jump(world);
  until(world, () => p.grounded, jumpHeld);
  until(world, () => p.x < 21.5, left);
  steps(world, 6);
  jump(world);
  until(world, () => world.room === wind, jumpHeld);
  assert.ok(p.vy < -14);
  until(world, () => p.grounded, jumpLeft);
  near(p.y, 13);

  jump(world);
  steps(world, 5, jumpHeld);
  until(world, () => p.x < 13.5, { ...jumpLeft, inflate: true });
  assert.ok(p.vx < -10);
  until(world, () => p.x < 6.3, left);
  until(world, () => world.plugs[0].removed, { ...left, tentacle: true });
  until(world, () => p.x < 5.4, left);
  until(world, () => p.y < 3.2, { inflate: true });
  until(world, () => world.room === brain, { ...left, inflate: true });
  assert.ok(p.inflated && p.vx < 0);
  until(world, () => p.mirrorContact, left);
  until(world, () => p.x < 3, left);
  steps(world, 6);
  until(world, () => world.room === mouth && p.grounded);
  near(p.y, 5);
  assert.ok(p.x >= 20 && p.x < 22);
  assert.deepEqual(
    rooms,
    [mouth, cliff, switches, wind, brain, mouth].map(({ id }) => id),
  );
});

test('风道起点平台可直接退回双开关，出生点之外的落点与速度保持连续', () => {
  const world = enter(wind);
  const p = world.player;
  until(world, () => world.room === switches, right);
  assert.ok(p.x > 21 && p.x < 24 && p.y < 0 && p.vx > 6 && p.vy > 10);
  until(world, () => p.grounded);
  near(p.y, 0);
  assert.equal(world.deathFrames, 0);
  assert.equal(world.transition, null);
});

test('大脑传送门仍可用键盘触发，落在口腔指定高台出生点', (t) => {
  const keys = keyboardPlay(t, sample.rooms, brain.id);
  const start = keys.play.world;
  keys.key('Space');
  for (let frame = 0; frame < 12; frame++) keys.advance();
  keys.key('KeyD');
  for (let frame = 0; frame < 30 && keys.play.world === start; frame++) keys.advance();
  const returned = keys.play.world;
  assert.equal(returned.room.id, mouth.id);
  assert.equal(returned.player.x, 17);
  assert.equal(returned.player.y, 5);
});

test('示范房反例：断崖不能靠普通跳，逆风吹回膨胀角色，闭合牙齿会伤人', () => {
  const second = enter(cliff);
  climbCliffBank(second);
  until(second, () => second.player.x >= 9, right);
  jump(second, right);
  until(second, () => second.deathFrames, jumpRight);
  assert.equal(second.transition, null);
  assert.equal(second.room, cliff);

  const fourth = new PlayWorld(wind, { drop: { x: 10, y: 13 } });
  steps(fourth, 18, { ...left, inflate: true });
  assert.ok(fourth.player.x > 11 && fourth.player.vx > 0);
  steps(fourth, 30, left);
  assert.ok(fourth.player.x < 10 && fourth.player.vx < 0);

  const first = new PlayWorld(mouth, { drop: { x: 7, y: 11 } });
  first.step();
  near(first.deathFrames * STEP, 0.15);
});
