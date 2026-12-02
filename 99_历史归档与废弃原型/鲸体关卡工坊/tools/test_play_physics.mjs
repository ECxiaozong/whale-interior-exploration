import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { layoutRooms, roomsOverlap, TYPES, validate } from '../js/schema.js';
import { CampaignEngine, aim8 } from '../js/campaign-engine.js';
import { solution } from './solve_instruments.mjs';
import { initialBoard, operate, solved } from '../js/instruments.js';
import { PlayWorld, STEP } from '../js/play.js';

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

function room({
  cols = 36,
  rows = 24,
  floor = 20,
  material = 'S',
  entities,
  tiles = [],
} = {}) {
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
  assert.ok(
    predicate(world),
    '目标状态未达到：' + JSON.stringify(world.player),
  );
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
  until(
    world,
    (current) => current.hitstop === 0 && current.player.vy >= 0,
    input,
  );
  return world.player.y;
}

const right = { x: 1 },
  left = { x: -1 };
test('旧工程按房间尺寸或总览位置补齐世界坐标，混合工程保留已摆好的房间', () => {
  const fixed = {
    ...room({ cols: 6, rows: 4, floor: 3 }),
    id: 'fixed',
    worldX: 0,
    worldY: 0,
  };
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
    placed.every(
      (item, i) =>
        !placed.slice(i + 1).some((other) => roomsOverlap(item, other)),
    ),
  );
  assert.equal(placed.at(-1), fixed);
  assert.equal(samePlace.worldX, undefined);
});

function offsetNeighbors() {
  const wall = (x, firstOpen) =>
    Array.from({ length: 13 }, (_, y) => [
      x,
      y,
      y >= firstOpen && y < firstOpen + 3 ? '.' : 'S',
    ]);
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
  const reference = new PlayWorld(
    room({ floor: 10, entities: [entity('spawn', 4, 9)] }),
  );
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
  const reference = new PlayWorld(
    room({ floor: 10, entities: [entity('spawn', 4, 9)] }),
  );
  const p = world.player;
  const inflated = { ...right, inflate: true };
  const drive = (input) => {
    world.step(input);
    reference.step(input);
  };
  for (let tick = 0; tick < 90 && p.x <= 6.1; tick++) drive(inflated);
  drive({ ...inflated, jump: true, jumpPressed: true });
  drive({ ...inflated, jump: true, firePressed: true, aim: 'left' });
  for (let tick = 0; tick < 10 && world.room === a; tick++)
    drive({ ...inflated, jump: true });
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

  const empty = new PlayWorld(
    room({ floor: null, entities: [entity('spawn', 0, 0)] }),
  );
  assert.equal(empty.sweep(empty.player, 'x', -1).distance, 0);
  assert.equal(empty.sweep(empty.player, 'y', -1).distance, 0);
  until(empty, () => empty.deathFrames > 0);
  steps(empty, 9);
  near(empty.player.y, 0);
});

const full = JSON.parse(
  readFileSync(
    new URL('../samples/whale-requiem-full.whaleforge.json', import.meta.url),
  ),
);
const all = { shrimp: true, puffer: true, octopus: true };
function simulation(options = {}, abilities = all) {
  const testRoom = room(options);
  return new CampaignEngine(
    { name: 'physics', rooms: [testRoom] },
    { abilities },
  );
}
function fixture(id) {
  return new CampaignEngine(full, { roomId: id, abilities: all });
}
function ground(world) {
  until(world, (g) => g.player.grounded);
}
function walkTo(world, x, input = {}) {
  const dir = Math.sign(x - world.player.x);
  until(
    world,
    (g) => dir * (x - g.player.x) <= 0.07,
    { x: dir, ...input },
    700,
  );
}

test('普通跳约三格、松键截短、空中无二段跳', () => {
  const w = simulation(),
    y = w.player.y;
  jump(w);
  steps(w, 4, { jump: true });
  jump(w);
  near(y - apex(w, { jump: true }), 3.04, 0.08);
  const short = simulation();
  jump(short);
  steps(short, 3, { jump: true });
  assert.ok(y - apex(short) < 2);
});

test('键鼠八向量化，相反方向反冲，硬击冻结两个物理帧', () => {
  for (let i = 0; i < 8; i++) {
    const angle = (i * Math.PI) / 4,
      dx = Math.cos(angle),
      dy = Math.sin(angle);
    const aim = aim8(dx, dy),
      w = simulation({ floor: null }),
      p = w.player;
    fire(w, aim);
    assert.ok(dx * p.vx + dy * p.vy < 0, aim);
    if (Math.abs(dx * dy) > 0.1) assert.ok(p.vx * dx < 0 && p.vy * dy < 0, aim);
  }
  const hard = simulation({ material: 'H' });
  fire(hard, 'down');
  assert.equal(hard.hitstop, 2);
  const y = hard.player.y;
  steps(hard, 2);
  assert.equal(hard.player.y, y);
  near(y - apex(hard), 5, 0.08);
  fire(hard, 'down');
  near(y - apex(hard), 8, 0.1);
  assert.ok(!hard.player.airShot);
});

test('软肉吸能，打空只有一次，命中范围受2.5格射线约束', () => {
  const w = simulation({ floor: null, tiles: [[14, 9, 'S']] });
  assert.equal(w.fire('right'), false);
  assert.ok(w.player.airShot);
  w.terrain[9] = w.terrain[9].replace('S', '.');
  assert.ok(w.fire('right'));
  assert.equal(w.fire('right'), false);
  const ray = simulation({
    floor: null,
    tiles: [
      [15, 9, 'H'],
      [12, 14, 'H'],
    ],
  });
  assert.equal(ray.ray([1, 0]).hit.tile, 'H');
  assert.equal(ray.ray([0, 1]).hit, null);
});

test('E 切换持续、窄口拒绝膨胀、河豚与虾叠加 75%，章鱼互斥', () => {
  const w = simulation({ floor: null, tiles: [[13, 10, 'H']] });
  w.step({ puffPressed: true, tentacle: true });
  steps(w, 3, { tentacle: true });
  assert.equal(w.player.w, 1.5);
  assert.equal(w.player.cling, null);
  w.fire('left');
  near(w.player.recoil.distance, 2.25);
  w.step({ puffPressed: true });
  assert.equal(w.player.w, 1);
  const narrow = simulation({
    tiles: [
      [12, 18, 'H'],
      [11, 18, 'H'],
      [13, 18, 'H'],
    ],
  });
  narrow.step({ puffPressed: true });
  assert.equal(narrow.player.w, 1);
  assert.equal(narrow.puffed, false);
});

test('河豚在无风区慢落，顺风加速、逆风可收身，三通的箱子实受改道风力', () => {
  const w = simulation({ floor: null });
  w.step({ puffPressed: true });
  steps(w, 33);
  assert.ok(w.player.vy > 0 && w.player.vy < 7);
  const fork = fixture('trachea');
  const box = fork.blocks[0],
    start = box.x;
  steps(fork, 40);
  near(start, box.x);
  walkTo(fork, 11);
  fork.step({ puffPressed: true });
  until(fork, () => fork.gates[0].latched, {}, 360);
  assert.ok(box.x > start + 5);
});

test('清水无伤，深槽起浮的出水高度大于浅槽', () => {
  function rise(depth) {
    const floor = 20,
      waterTop = floor - depth;
    const w = simulation({
      entities: [
        entity('spawn', 12, 19),
        entity('water', 6, waterTop, {}, { w: 20, h: depth }),
      ],
    });
    steps(w, 50);
    w.step({ puffPressed: true });
    until(w, (g) => !g.submerged(), {}, 360);
    const height = waterTop - apex(w);
    assert.equal(w.progress.hearts, 3);
    return height;
  }
  assert.ok(rise(9) > rise(3) + 1.5);
});

test('四种表面独立处理虾反冲与章鱼吸附，顶面可倒吊并横行', () => {
  for (const material of ['H', 'S'])
    for (const slick of [false, true]) {
      const w = simulation({
        tiles: [[13, 19, material]],
        entities: [
          entity('spawn', 12, 19),
          ...(slick
            ? [entity('slick', 13, 19, { hard: material === 'H' })]
            : []),
        ],
      });
      assert.equal(Boolean(w.findWall()), !slick);
      assert.equal(w.fire('right'), material === 'H');
    }
  const w = simulation({
    floor: null,
    tiles: [
      [12, 8, 'S'],
      [13, 8, 'S'],
    ],
  });
  w.step({ tentacle: true, x: 1 });
  assert.equal(w.player.cling.axis, 'y');
  assert.ok(w.player.x > 12);
});

test('贴身吸住重门或巨锚才可借后坐力掀拔，拔锚恢复对应气道', () => {
  for (const type of ['trapdoor', 'heavy_anchor']) {
    const w = simulation({
      entities: [
        entity('spawn', 12, 19),
        entity(type, 13, 19, { channel: 'duct' }),
        entity('wind', 20, 10, { channel: 'duct', dir: 'up', active: false }),
      ],
    });
    fire(w, 'right');
    assert.ok(!w.entities[1].removed);
    w.step({ resetPressed: true });
    steps(w, 12, { tentacle: true });
    assert.ok(!w.entities[1].removed);
    fire(w, 'left', { tentacle: true });
    assert.ok(w.entities[1].removed);
    assert.ok(w.progress.knowledge.includes('K17'));
    assert.ok(w.winds[0].props.active);
    w.step({ resetPressed: true });
    assert.ok(!w.entities[1].removed);
    assert.equal(w.winds[0].props.active, false);
  }
});

test('骨箱被射击滑三格，双板同时点亮，R 复位门、箱与压板', () => {
  const w = fixture('duet');
  walkTo(w, 14.85);
  steps(w, 12);
  const before = w.blocks[0].x;
  fire(w, 'right');
  until(w, (g) => g.gates[0].latched);
  steps(w, 30);
  near(w.blocks[0].x, before + 3);
  assert.ok(w.progress.knowledge.includes('K5'));
  w.step({ resetPressed: true });
  near(w.blocks[0].x, 16);
  assert.ok(!w.gates[0].latched);
});

test('盐块只抬升同频道的酸液与浮板，酸雨有间歇', () => {
  const w = fixture('brine');
  walkTo(w, 13.25);
  steps(w, 100);
  assert.ok(w.blocks[0].removed);
  assert.equal(w.acids[0].rise, 4);
  assert.equal(w.platforms[0].y, 15);
  assert.ok(w.progress.knowledge.includes('K9'));
  const rain = simulation({
    entities: [
      entity('spawn', 12, 19),
      entity('acid_rain', 14, 14, { period: 4, duty: 0.25 }, { w: 2, h: 6 }),
    ],
  });
  rain.time = 1.3;
  rain.immune = 0;
  walkTo(rain, 14);
  assert.equal(rain.progress.hearts, 3);
  rain.time = 4;
  rain.step();
  assert.equal(rain.progress.hearts, 2);
});

test('半心伤害、免酸、空坑无伤；受伤和无敌帧都不能换岸', () => {
  const w = simulation({
    entities: [entity('spawn', 12, 19), entity('spike', 15, 19)],
  });
  steps(w, 80);
  w.step({ puffPressed: true });
  until(w, (g) => g.progress.hearts < 3, { x: 1 });
  assert.equal(w.progress.hearts, 2.5);
  assert.ok(w.player.x < 15);
  steps(w, 23, { x: 1 });
  assert.ok(w.player.x < 15);
  const acid = simulation({
    entities: [
      entity('spawn', 12, 19),
      entity('acid', 15, 19, {}, { w: 8, h: 1 }),
    ],
  });
  steps(acid, 65);
  acid.step({ puffPressed: true });
  walkTo(acid, 19);
  assert.equal(acid.progress.hearts, 3);
  const pit = simulation({
    tiles: Array.from({ length: 9 }, (_, i) => [15 + i, 20, '.']),
  });
  walkTo(pit, 17);
  until(pit, (g) => g.progress.stats.falls > 0);
  assert.equal(pit.progress.hearts, 3);
  assert.ok(pit.player.x < 15);
});

test('橘子回一心、祭坛回满、死亡回祭坛，R 不刷回复和能力', () => {
  const w = simulation(
    {
      entities: [
        entity('spawn', 12, 19),
        entity('orange', 14, 19),
        entity('checkpoint', 18, 18, { ability: 'shrimp' }),
      ],
    },
    {},
  );
  w.progress.hearts = 0.5;
  walkTo(w, 14);
  assert.equal(w.progress.hearts, 1.5);
  w.step({ resetPressed: true });
  walkTo(w, 14);
  assert.equal(w.progress.hearts, 1.5);
  walkTo(w, 18);
  assert.equal(w.progress.hearts, 3);
  assert.ok(w.abilities.shrimp);
  w.immune = 0;
  w.damage(3, 'head', true);
  assert.equal(w.progress.hearts, 3);
  assert.ok(w.player.x > 16);
  assert.equal(w.progress.stats.deaths, 1);
});

test('动台载人、踩碎踏板、拉杆与轻骨栓', () => {
  const w = simulation({
    floor: null,
    entities: [
      entity('spawn', 12, 10),
      entity(
        'moving_platform',
        11,
        11,
        { axis: 'x', distance: 3, period: 3 },
        { w: 4, h: 1 },
      ),
    ],
  });
  steps(w, 48);
  assert.ok(w.player.x > 13);
  const crumble = simulation({
    floor: null,
    entities: [
      entity('spawn', 12, 10),
      entity('crumble_platform', 11, 11, { delay: 0.3 }, { w: 4, h: 1 }),
    ],
  });
  steps(crumble, 23);
  assert.ok(crumble.entities[1].removed);
  const plug = simulation({
    entities: [
      entity('spawn', 12, 19),
      entity('bone_plug', 13, 19, { channel: 'a' }),
      entity('wind', 18, 11, { active: false, channel: 'a' }),
      entity('lever', 12, 18, { channel: 'b' }),
    ],
  });
  steps(plug, 30, { tentacle: true });
  assert.ok(plug.plugs[0].removed && plug.winds[0].props.active);
  assert.ok(plug.entities[3].opened);
});

test('镜中实桥和硬壁可落脚、借力，紫烛可从投影位置点亮', () => {
  const bridge = fixture('lookingglass');
  walkTo(bridge, 16);
  assert.ok(bridge.player.mirrorContact);
  const wall = fixture('negative');
  walkTo(wall, 18.4);
  fire(wall, 'right');
  assert.equal(wall.hitstop, 2);
  const lamp = fixture('afterimage');
  walkTo(lamp, 16);
  fire(lamp, 'right');
  assert.ok(lamp.entities.find((e) => e.type === 'candle').props.lit);
});

test('鲸魂只判头伤，分身不收走能力，击碎脑核当帧出现追兵', () => {
  const w = fixture('somnus');
  w.progress.flags.memory_5 = true;
  walkTo(w, 22);
  fire(w, 'right');
  assert.ok(w.head && w.progress.flags.chase);
  w.go('lastbeat');
  w.head.x = 27;
  w.head.y = 15;
  w.head.stun = 0;
  w.head.facing = -1;
  w.immune = 0;
  const hp = w.progress.hearts;
  w.updateHead();
  assert.equal(w.progress.hearts, hp);
  w.head.x = w.player.x;
  w.head.y = w.player.y;
  w.updateHead();
  assert.equal(w.progress.hearts, hp - 1);
  w.player.x = 19;
  w.player.y = 12;
  w.contacts();
  assert.ok(w.progress.flags.echo_octopus);
  assert.deepEqual(w.abilities, all);
});

test('完整存档恢复房间机关、形态、体力和壁画笔迹；本房试玩不改源工程', () => {
  const w = fixture('orchard');
  w.progress.hearts = 1.5;
  walkTo(w, 25);
  w.step({ interactPressed: true });
  assert.ok(w.panel);
  const action = solution(w.panel.board)[0];
  w.panelAction(action);
  w.panelAction({ undo: true });
  assert.equal(w.progress.rubbings.orchard.cells[action.cell], 0);
  w.panelAction(action);
  w.panelAction({ close: true });
  w.step({ puffPressed: true });
  const restored = new CampaignEngine(full, {
    save: JSON.parse(JSON.stringify(w.snapshot())),
  });
  assert.equal(restored.room.id, 'orchard');
  assert.deepEqual(restored.progress, w.progress);
  assert.equal(restored.player.inflated, true);
  near(restored.player.x, w.player.x);
  assert.ok(
    !full.rooms.find((r) => r.id === 'orchard').entities.some((e) => e.taken),
  );
});

test('全工程实体、房间边界、有效出口以及21张遗迹均可由可见线索求解', () => {
  assert.deepEqual(validate(full), []);
  assert.ok(full.rooms.length >= 40);
  assert.equal(new Set(full.rooms.map((r) => r.act)).size, 6);
  for (const [i, r] of full.rooms.entries()) {
    assert.ok(
      full.rooms.slice(i + 1).every((other) => !roomsOverlap(r, other)),
    );
    if (!r.instrument) continue;
    const state = initialBoard(r.instrument);
    assert.equal(solved(r.instrument, state), false, r.id);
    for (const action of solution(r.instrument))
      assert.ok(operate(r.instrument, state, action));
    assert.ok(solved(r.instrument, state), r.id);
  }
});

test('祭坛前的按键不会提前赋予任何灵体能力', () => {
  const g = new CampaignEngine(full);
  const at = g.player.x;
  g.step({ firePressed: true, aim: 'left', puffPressed: true, tentacle: true });
  assert.deepEqual(g.abilities, {
    shrimp: false,
    puffer: false,
    octopus: false,
  });
  assert.equal(g.player.w, 1);
  near(g.player.x, at);
  assert.equal(g.progress.stats.shots, 0);
});

test('K16 横向带箱飞过浅沟；松开吸盘的普通推箱会沉底', () => {
  const carry = fixture('counterweight');
  walkTo(carry, 14.95);
  fire(carry, 'left', { tentacle: true });
  steps(carry, 27, { tentacle: true, x: 1 });
  walkTo(carry, 23);
  until(carry, () => carry.gates[0].latched);
  assert.ok(
    carry.progress.knowledge.includes('K16') && carry.blocks[0].x >= 21,
  );
  const push = fixture('counterweight');
  steps(push, 280, { x: 1 });
  assert.ok(push.blocks[0].removed);
  assert.ok(!push.gates[0].latched);
});

test('双响门需要同一发冲击分别把箱和角色送上两板', () => {
  const g = fixture('duet');
  walkTo(g, 18.5);
  walkTo(g, 10.6);
  assert.ok(!g.gates[0].latched);
  g.step({ resetPressed: true });
  walkTo(g, 14.85);
  steps(g, 12);
  fire(g, 'right');
  until(g, () => g.gates[0].latched);
  assert.notEqual(g.resonance.playerPlate, g.resonance.boxPlate);
});

test('硬击顿帧和半空反冲存读后逐帧一致', () => {
  const g = fixture('histology');
  walkTo(g, 8.9);
  fire(g, 'right');
  assert.equal(g.hitstop, 2);
  const loaded = new CampaignEngine(full, { save: g.snapshot() });
  for (let i = 0; i < 30; i++) {
    g.step({ x: 1 });
    loaded.step({ x: 1 });
    near(g.player.x, loaded.player.x, 1e-7);
    near(g.player.y, loaded.player.y, 1e-7);
    assert.equal(g.player.airShot, loaded.player.airShot);
    assert.equal(loaded.hitstop, g.hitstop);
  }
});

test('击碎出口门牙后要实际越过鲸口，才触发结局', () => {
  const g = fixture('outlight');
  Object.assign(g.progress.flags, {
    awakened: true,
    echo_shrimp: true,
    echo_puffer: true,
    echo_octopus: true,
  });
  walkTo(g, 5.4);
  fire(g, 'left');
  assert.equal(g.progress.completed, false);
  assert.ok(g.entities.find((e) => e.type === 'final_tooth').removed);
  until(g, () => g.progress.completed, { x: -1 }, 180);
  assert.ok(g.player.x + g.player.w <= 2);
});
