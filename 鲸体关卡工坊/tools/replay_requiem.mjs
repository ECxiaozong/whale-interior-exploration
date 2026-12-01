// Deterministic walkthrough. Only public input frames advance the adventure.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { CampaignEngine } from '../js/campaign-engine.js';
import { solution } from './solve_instruments.mjs';
import { validate } from '../js/schema.js';
const project = JSON.parse(
  readFileSync(
    new URL('../samples/whale-requiem-full.whaleforge.json', import.meta.url),
  ),
);
assert.deepEqual(validate(project), []);
const game = new CampaignEngine(project);
let puzzleInputs = 0,
  frames = 0,
  current = '',
  events = [],
  trace = [];
const p = () => game.player;
function frame(input = {}) {
  game.step(input);
  frames++;
  for (const event of game.events)
    if (event.type !== 'save') events.push(event.type);
}
function wait(count, input = {}) {
  for (let i = 0; i < count; i++) frame(input);
}
function until(predicate, input = {}, limit = 600) {
  for (let i = 0; i < limit; i++) {
    if (predicate()) return;
    frame(typeof input === 'function' ? input() : input);
  }
  assert.ok(
    predicate(),
    JSON.stringify({
      room: game.room.id,
      x: p().x,
      y: p().y,
      ground: p().grounded,
      hp: game.progress.hearts,
      steps: trace.slice(-4),
      items: game.entities
        .filter((e) =>
          [
            'gate',
            'pressure_plate',
            'bone_box',
            'lever',
            'candle',
            'salt_block',
            'acid',
          ].includes(e.type),
        )
        .map((e) => [
          e.type,
          e.x,
          e.y,
          e.active,
          e.opened,
          e.props.lit,
          e.targetRise,
        ]),
      events: events.slice(-12),
    }),
  );
}
function walk(x, input = {}) {
  trace.push(['walk', x, p().x, p().y]);
  const dir = Math.sign(x - p().x);
  until(() => dir * (x - p().x) <= 0.08 || game.room.id !== current, {
    x: dir,
    ...input,
  });
}
function settle(n = 12) {
  wait(n);
}
function jump(x, steps = 27) {
  trace.push(['jump', p().x, p().y]);
  frame({ x, jump: true, jumpPressed: true });
  wait(steps, { x, jump: true });
}
function fire(aim, extra = {}) {
  trace.push(['fire', aim, p().x, p().y]);
  frame({ aim, firePressed: true, ...extra });
}
function puff() {
  frame({ puffPressed: true });
}
function gate() {
  until(() => game.gates.every((g) => g.open > 0.98));
}
function over(x) {
  walk(x);
  jump(1, 37);
  wait(12, { x: 1 });
}
function instrument() {
  const panel = game.entities.find(
    (e) => e.type === 'mural' && !game.has(e.props.flag),
  );
  if (panel) {
    walk(panel.x + 0.4);
    until(() => game.panel, { interactPressed: true });
    for (const action of solution(game.room.instrument)) {
      assert.ok(game.panelAction(action));
      puzzleInputs++;
    }
    assert.ok(game.has(panel.props.flag));
  }
}
function finish(dir = 1) {
  instrument();
  until(() => game.room.id !== current, { x: dir }, 900);
}
function climb(x, h) {
  trace.push(['climb', h]);
  walk(x);
  until(() => p().y <= h, { tentacle: true, y: -1 }, 360);
}
function visit(id, traversal) {
  const parent = current;
  const entrance = game.exits.find((e) => e.props.toRoom === id);
  walk(entrance.x);
  frame({ interactPressed: true });
  assert.equal(game.room.id, id);
  current = id;
  traversal();
  assert.equal(game.room.id, parent);
  current = parent;
}
const collect = process.argv.includes('--all');
const routes = {
  daybreak() {
    finish();
  },
  ivory() {
    walk(8);
    until(() => game.time % 4.8 > 1.3 && game.time % 4.8 < 2);
    jump(1, 38);
    walk(20);
    until(
      () =>
        (game.time / 5.4 + 0.45) % 1 > 0.28 &&
        (game.time / 5.4 + 0.45) % 1 < 0.4,
    );
    jump(1, 42);
    finish();
  },
  skylight() {
    if (collect)
      visit('knuckle', () => {
        over(8.9);
        instrument();
        walk(13.1);
        jump(-1, 38);
        finish(-1);
      });
    finish();
  },
  tongue() {
    walk(20);
    gate();
    over(19.8);
    finish();
  },
  votive() {
    over(14.3);
    over(23.5);
    finish();
  },
  ballast() {
    walk(17);
    gate();
    walk(17);
    jump(1, 40);
    walk(31);
    jump(1, 38);
    walk(43.1);
    jump(1, 34);
    walk(48);
    until(() => p().grounded);
    jump(1, 35);
    finish();
  },
  carapace() {
    walk(22);
    fire('right');
    settle(20);
    finish();
  },
  wicks() {
    walk(9);
    fire('right');
    settle(22);
    walk(19);
    jump(1, 25);
    settle(30);
    walk(22);
    fire('right');
    gate();
    finish();
  },
  gunwale() {
    walk(6.8);
    jump(1, 32);
    until(() => p().grounded);
    jump(1, 28);
    until(() => p().grounded);
    walk(16.1);
    until(() => p().y > 13, { x: 1 });
    assert.ok(p().airShot);
    fire('left', { x: 1 });
    wait(38, { x: 1 });
    finish();
  },
  brine() {
    if (collect)
      visit('lantern', () => {
        walk(11);
        fire('right');
        wait(18);
        walk(17);
        jump(1, 23);
        until(() => p().grounded);
        walk(18.4);
        fire('right');
        gate();
        instrument();
        finish(-1);
      });
    walk(13.25);
    settle(85);
    until(() => game.acids[0].rise > 3.5);
    jump(1, 35);
    walk(20);
    until(() => p().grounded);
    jump(1, 33);
    finish();
  },
  duet() {
    walk(14.85);
    settle();
    fire('right');
    gate();
    walk(16);
    jump(1, 40);
    finish();
  },
  umbra() {
    if (collect)
      visit('orchard', () => {
        instrument();
        finish(-1);
      });
    walk(16);
    fire('right');
    gate();
    finish();
  },
  sluice() {
    over(8.9);
    walk(15);
    jump(1, 24);
    fire('left', { x: 1 });
    wait(38, { x: 1 });
    walk(25);
    until(
      () =>
        (game.time / 5 + 0.35) % 1 > 0.34 && (game.time / 5 + 0.35) % 1 < 0.48,
    );
    finish();
  },
  ossuary() {
    walk(8);
    fire('right');
    wait(24);
    walk(12);
    fire('right');
    wait(25);
    walk(20);
    until(() => game.time % 5 > 1.6 && game.time % 5 < 2.2);
    walk(34.3);
    jump(1, 28);
    fire('left');
    wait(42, { x: 1 });
    walk(49);
    fire('down');
    wait(30, { x: 1 });
    until(() => p().grounded);
    walk(53);
    fire('right');
    gate();
    finish();
  },
  bellows() {
    finish();
  },
  inbreath() {
    walk(11);
    puff();
    until(() => p().y < 4.9);
    walk(16);
    until(() => p().x >= 26, { x: 1 });
    puff();
    finish();
  },
  isthmus() {
    walk(10.85);
    puff();
    wait(8);
    puff();
    finish();
  },
  stillair() {
    over(5.9);
    walk(11.3);
    jump(1, 14);
    puff();
    wait(24, { x: 1 });
    fire('left', { x: 1 });
    wait(38, { x: 1 });
    finish();
  },
  cistern() {
    if (collect)
      visit('plumb', () => {
        walk(17);
        until(() => p().grounded);
        puff();
        until(() => p().y < 12);
        walk(21);
        puff();
        instrument();
        walk(10.4);
        until(() => p().grounded);
        puff();
        until(() => p().y < 13);
        walk(8);
        puff();
        finish(-1);
      });
    walk(7);
    jump(1, 30);
    until(() => p().grounded);
    puff();
    until(() => p().y < 13);
    walk(15);
    puff();
    wait(40);
    jump(1, 38);
    walk(26.5);
    until(() => p().grounded);
    puff();
    until(() => p().y < 8.6);
    walk(28);
    puff();
    finish();
  },
  trachea() {
    walk(11);
    puff();
    wait(8);
    puff();
    until(() => game.gates[0].latched, {}, 400);
    walk(21);
    jump(1, 38);
    finish();
  },
  reed() {
    visit('gill', () => {
      walk(12);
      puff();
      jump(1, 34);
      walk(24);
      puff();
      instrument();
      walk(23);
      settle(8);
      jump(-1, 29);
      fire('right', { x: -1 });
      wait(32, { x: -1 });
      until(() => p().grounded);
      jump(-1, 36);
      finish(-1);
    });
    walk(11);
    puff();
    jump(1, 30);
    wait(12, { x: 1 });
    puff();
    over(22);
    finish();
  },
  airlocks() {
    walk(8.9);
    puff();
    wait(6);
    puff();
    walk(26);
    puff();
    wait(6);
    puff();
    gate();
    walk(46.7);
    until(() => p().grounded);
    puff();
    until(() => p().y < 9);
    walk(52);
    until(() => p().grounded);
    jump(1, 35);
    walk(62);
    until(() => p().grounded);
    jump(1, 36);
    walk(67);
    puff();
    finish();
  },
  diastole() {
    climb(19, 7);
    walk(22, { jump: true });
    finish();
  },
  histology() {
    visit('coil', () => {
      climb(13, 6);
      walk(22);
      settle(40);
      walk(18);
      settle(10);
      fire('down');
      until(() => p().y < 10.5);
      fire('down');
      until(() => p().y < 8.45);
      until(() => game.gates[0].latched, { tentacle: true, x: -1 });
      instrument();
      walk(22);
      fire('down');
      until(() => p().y < 10.5);
      fire('down');
      until(() => p().grounded);
      jump(0, 18);
      fire('down');
      wait(32, { x: -1 });
      finish(-1);
    });
    climb(9, 12);
    walk(12);
    climb(15, 10);
    walk(19);
    settle(25);
    walk(21.8);
    fire('down');
    wait(25, { x: 1 });
    walk(26);
    puff();
    until(() => p().y < 7.7);
    walk(32);
    puff();
    finish();
  },
  systole() {
    walk(10);
    puff();
    jump(1, 18);
    fire('left', { x: 1 });
    wait(30, { x: 1 });
    walk(17);
    until(() => p().grounded, {});
    jump(1, 28);
    fire('left', { x: 1 });
    wait(25, { x: 1 });
    walk(26);
    until(() => p().grounded);
    puff();
    jump(1, 28);
    walk(29);
    until(() => game.time % 4 > 1.1 && game.time % 4 < 1.5);
    jump(1, 35);
    finish();
  },
  hatch() {
    walk(14);
    fire('up', { tentacle: true });
    wait(100);
    finish();
  },
  foreign() {
    if (collect)
      visit('mooring', () => {
        walk(9.95);
        fire('left', { tentacle: true });
        wait(27, { tentacle: true, x: 1 });
        walk(19.9);
        gate();
        jump(1, 35);
        instrument();
        walk(21);
        jump(-1, 35);
        fire('right');
        wait(28, { x: -1 });
        finish(-1);
      });
    walk(11.9);
    fire('left', { tentacle: true });
    wait(25);
    walk(17);
    puff();
    until(() => p().y < 4);
    walk(25);
    puff();
    finish();
  },
  socket() {
    walk(17.9);
    walk(13, { tentacle: true });
    gate();
    walk(15);
    jump(1, 36);
    climb(19, 12);
    walk(23);
    finish();
  },
  rafters() {
    climb(11, 8);
    walk(13);
    walk(28.1);
    settle(45);
    walk(23);
    fire('down');
    wait(10);
    until(() => p().y < 10.45);
    until(() => game.gates[0].latched, { tentacle: true, x: -1 }, 450);
    finish();
  },
  counterweight() {
    walk(14.95);
    fire('left', { tentacle: true });
    wait(25, { tentacle: true, x: 1 });
    walk(23);
    until(() => game.gates[0].latched);
    jump(1, 40);
    walk(42);
    wait(32, { tentacle: true });
    walk(47);
    puff();
    until(() => p().y < 5);
    walk(56);
    puff();
    walk(62.3);
    wait(45);
    walk(59);
    fire('down');
    until(() => p().y < 10.4);
    fire('down');
    until(() => p().y < 8.4);
    until(() => game.entities.some((e) => e.type === 'lever' && e.opened), {
      tentacle: true,
      x: -1,
    });
    finish();
  },
  lookingglass() {
    finish();
  },
  afterimage() {
    visit('regalia', () => {
      instrument();
      finish(-1);
    });
    walk(16);
    fire('right');
    gate();
    finish();
  },
  countercurrent() {
    walk(12);
    puff();
    until(() => p().y < 3);
    walk(20);
    until(() => p().grounded);
    jump(1, 35);
    walk(24);
    puff();
    finish();
  },
  palimpsest() {
    if (collect)
      visit('observatory', () => {
        walk(9);
        fire('right');
        wait(25);
        walk(16.9);
        puff();
        wait(6);
        puff();
        instrument();
        finish(-1);
      });
    walk(8);
    puff();
    wait(4);
    puff();
    climb(14, 5);
    walk(28);
    settle(55);
    walk(23);
    fire('down');
    wait(17);
    fire('down');
    until(() => p().y < 7.4);
    until(() => game.entities.some((e) => e.type === 'lever' && e.opened), {
      tentacle: true,
      x: -1,
    });
    wait(45);
    walk(24);
    fire('right');
    gate();
    finish();
  },
  negative() {
    walk(18);
    fire('right');
    wait(24);
    walk(17);
    jump(1, 24);
    until(() => p().x >= 19.9, { x: 1 });
    climb(20, 5);
    jump(1, 36);
    fire('left');
    wait(35, { x: 1 });
    climb(41, 3);
    walk(43);
    wait(5, { tentacle: true });
    walk(45);
    wait(35);
    walk(47);
    jump(1, 38);
    finish();
  },
  somnus() {
    walk(22);
    fire('right');
    wait(30);
    finish();
  },
  unwrite() {
    walk(20);
    jump(-1, 45);
    finish(-1);
  },
  lastbeat() {
    walk(27.3);
    jump(-1, 32);
    until(() => p().grounded);
    jump(-1, 34);
    until(() => p().grounded);
    jump(-1, 36);
    finish(-1);
  },
  brokenreed() {
    walk(27.5);
    jump(-1, 38);
    walk(21);
    puff();
    walk(9);
    puff();
    finish(-1);
  },
  drydock() {
    walk(23);
    jump(-1, 37);
    wait(25);
    fire('down');
    wait(25, { x: -1 });
    finish(-1);
  },
  lastshot() {
    finish(-1);
  },
  outlight() {
    walk(5.5);
    fire('left');
    assert.ok(!game.progress.completed);
    until(() => game.progress.completed, { x: -1 });
  },
};
const order = Object.keys(routes);
for (const id of order) {
  assert.equal(game.room.id, id);
  current = id;
  events = [];
  const start = frames;
  if (p().inflated) {
    puff();
    settle(18);
  }
  routes[id]();
  console.log(id, frames - start, 'frames', [...new Set(events)].join(','));
}
assert.ok(game.progress.completed);
assert.equal(game.progress.stats.deaths, 0);
assert.deepEqual(game.progress.spirits, ['shrimp', 'puffer', 'octopus']);
assert.ok(
  ['octopus', 'puffer', 'shrimp'].every(
    (s) => game.progress.flags['echo_' + s] && game.abilities[s],
  ),
);
if (collect) {
  assert.equal(game.progress.visited.length, project.rooms.length);
  assert.ok(
    project.rooms
      .filter((r) => r.instrument)
      .every((r) => game.has('rubbing_' + r.id)),
  );
}
console.log(
  'Ending reached with input only:',
  frames,
  'physics frames,',
  puzzleInputs,
  'instrument inputs,',
  game.progress.visited.length,
  'rooms.',
  game.progress.stats,
);
