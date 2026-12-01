// Tile units, room-local coordinates, fixed 60 Hz. Uses the same swept collision,
// box, liquid, wind and character solver as the live workshop preview.
import { PlayWorld, STEP, teethGeometry } from './play.js';
import { initialBoard, operate, solved } from './instruments.js';
import physics from './physics.js';
export { STEP, teethGeometry };

const { movement, shrimp, octopus } = physics;
const skills = ['shrimp', 'puffer', 'octopus'];
const directions = [
  'right',
  'downRight',
  'down',
  'downLeft',
  'left',
  'upLeft',
  'up',
  'upRight',
];
const normals = [
  [1, 0],
  [1, 1],
  [0, 1],
  [-1, 1],
  [-1, 0],
  [-1, -1],
  [0, -1],
  [1, -1],
];
const unit = normals.map(([x, y]) => [
  x / Math.hypot(x, y),
  y / Math.hypot(x, y),
]);
const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
const cx = (b) => b.x + b.w / 2;
const cy = (b) => b.y + b.h / 2;
const bottom = (b) => b.y + b.h;
const touch = (a, b, pad = 0) =>
  a.x + a.w + pad > b.x &&
  b.x + b.w + pad > a.x &&
  bottom(a) + pad > b.y &&
  bottom(b) + pad > a.y;
const feetOn = (p, b) =>
  p.x + p.w > b.x + 0.02 &&
  p.x < b.x + b.w - 0.02 &&
  Math.abs(bottom(p) - b.y) < 0.06;
const copy = (value) => structuredClone(value);
const dynamicKeys = [
  'x',
  'y',
  'vy',
  'slide',
  'dissolve',
  'open',
  'timer',
  'rise',
  'targetRise',
  'removed',
  'active',
  'pressed',
  'latched',
  'crumble',
  'opened',
  'taken',
  'seen',
  'pull',
  'blocked',
  'discovered',
];
const playerFields = [
  'x',
  'y',
  'w',
  'h',
  'vx',
  'vy',
  'inflated',
  'facing',
  'airShot',
  'grounded',
  'puff',
  'puffVelocity',
  'coyote',
  'buffer',
  'jumpCut',
  'skillFlight',
  'hardLaunch',
  'shotCooldown',
  'downRecoil',
  'recoil',
  'glide',
  'trail',
  'pose',
  'clingCooldown',
  'mirrorContact',
  'rippleAt',
];
const activePhase = (e, t) =>
  !e.props.period ||
  (t / Math.max(0.2, e.props.period) + (e.props.phase || 0)) % 1 <
    (e.props.duty ?? 0.42);

export function aim8(dx, dy) {
  return directions[(Math.round(Math.atan2(dy, dx) / (Math.PI / 4)) + 8) % 8];
}

function vector(aim, facing) {
  if (Array.isArray(aim)) aim = aim8(...aim);
  if (typeof aim === 'object' && aim) aim = aim8(aim.x, aim.y);
  return unit[directions.indexOf(aim)] ?? [Math.sign(facing) || 1, 0];
}

// Intersect an aimed capsule's centerline with a padded box, in tile units.
function rayDistance(origin, dx, dy, b, pad, reach) {
  let near = 0,
    far = reach;
  for (const [key, size, d] of [
    ['x', 'w', dx],
    ['y', 'h', dy],
  ]) {
    const a = b[key] - pad - origin[key],
      z = b[key] + b[size] + pad - origin[key];
    if (!d) {
      if (a > 0 || z < 0) return Infinity;
      continue;
    }
    near = Math.max(near, Math.min(a / d, z / d));
    far = Math.min(far, Math.max(a / d, z / d));
    if (near > far) return Infinity;
  }
  return near;
}

export class CampaignEngine extends PlayWorld {
  constructor(project, { save, sound, roomId, abilities: overrides } = {}) {
    if (
      project.rooms.some(
        (r) => !Number.isInteger(r.act) || r.act < 1 || r.act > 6,
      )
    ) {
      project = {
        ...project,
        rooms: project.rooms.map((r) => ({
          ...r,
          act: Number.isInteger(r.act) && r.act >= 1 && r.act <= 6 ? r.act : 1,
        })),
      };
    }
    const id = project.campaign?.id ?? project.name ?? 'whale-requiem';
    const record = save?.version === 1 && save.campaign === id ? save : null;
    const start =
      project.rooms.find((r) => r.id === project.campaign?.startRoom) ??
      project.rooms[0];
    const current =
      project.rooms.find((r) => r.id === (roomId ?? record?.roomId)) ?? start;
    const abilities = Object.fromEntries(
      skills.map((s) => [
        s,
        Boolean(overrides?.[s] ?? record?.progress?.abilities?.[s]),
      ]),
    );
    super(current, { project, sound, abilities });
    this.campaignId = id;
    this.progress = {
      flags: {},
      knowledge: [],
      visited: [current.id],
      spirits: [],
      hearts: 3,
      completed: false,
      checkpoint: {
        roomId: start.id,
        spawnId: start.entities.find((e) => e.type === 'spawn')?.id,
      },
      ...copy(record?.progress ?? {}),
      abilities,
    };
    this.progress.stats ??= {
      falls: 0,
      hits: 0,
      resets: 0,
      deaths: 0,
      shots: 0,
    };
    this.progress.oranges ??= project.rooms.reduce(
      (count, r) =>
        count +
        r.entities.filter(
          (e) => e.type === 'orange' && this.progress.flags[r.id + '/' + e.id],
        ).length,
      0,
    );
    this.progress.rubbings ??= {};
    this.events = [];

    this.archived = copy(record?.rooms ?? {});
    this.time = Number(record?.time) || 0;
    this.go(current.id, record?.spawnId, record?.player);
    if (record?.player && this.fits(record.player)) {
      for (const field of playerFields)
        if (record.player[field] !== undefined)
          this.player[field] = copy(record.player[field]);
      this.puffed = this.player.inflated;
      const resume = record.resume ?? {};
      for (const field of [
        'maxDepth',
        'hitstop',
        'cargoTime',
        'altarContact',
        'exitLock',
        'lastWall',
      ])
        if (resume[field] !== undefined) this[field] = resume[field];
      this.cargo =
        this.blocks.find((b) => b.id === resume.cargoId && !b.removed) ?? null;
    }
    if (record?.safe && this.fits({ ...record.safe, w: 1, h: 1 }))
      this.safe = record.safe;
    if (record?.head && this.progress.flags.chase)
      this.head = copy(record.head);
    this.immune = record?.immune ?? 0;
    this.resonance = record?.resonance ?? null;
    this.events = [];
  }

  publish(type, fields = {}) {
    this.events.push({ type, ...fields });
  }

  know(id) {
    if (!id || this.progress.knowledge.includes(id)) return;
    this.progress.knowledge.push(id);
    this.publish('knowledge', { id });
  }

  key(e) {
    return this.room.id + '/' + e.id;
  }

  has(key) {
    return Boolean(this.abilities[key] || this.progress.flags[key]);
  }

  eligible(e) {
    const keys = e.props.requires ?? [];
    return (Array.isArray(keys) ? keys : [keys]).every((key) => this.has(key));
  }

  mark(e) {
    this.progress.flags[this.key(e)] = true;
    if (e.props.flag) this.progress.flags[e.props.flag] = true;
    this.know(e.props.knowledge);
    this.publish('save');
  }

  captureRoom(state) {
    return {
      terrain: [...state.terrain],
      entities: Object.fromEntries(
        state.entities.map((e) => [
          e.id,
          {
            ...Object.fromEntries(
              dynamicKeys
                .filter((k) => e[k] !== undefined)
                .map((k) => [k, copy(e[k])]),
            ),
            lit: e.props.lit,
            windActive: e.type === 'wind' ? e.props.active : undefined,
          },
        ]),
      ),
    };
  }

  snapshot() {
    const rooms = { ...this.archived };
    for (const state of this.roomStates.values())
      rooms[state.room.id] = this.captureRoom(state);
    const player = Object.fromEntries(
      playerFields
        .filter((k) => this.player[k] !== undefined)
        .map((k) => [k, this.player[k]]),
    );
    const resume = {
      maxDepth: this.maxDepth,
      hitstop: this.hitstop,
      cargoTime: this.cargoTime,
      cargoId: this.cargo?.id,
      altarContact: this.altarContact,
      exitLock: this.exitLock,
      lastWall: this.lastWall,
    };
    return copy({
      version: 1,
      campaign: this.campaignId,
      roomId: this.room.id,
      spawnId: this.spawn?.id,
      progress: this.progress,
      time: this.time,
      rooms,
      player,
      resume,
      head: this.head,
      safe: this.safe,
      immune: this.immune,
      resonance: this.resonance,
    });
  }

  restoreRoom(record) {
    if (
      record?.terrain?.length === this.room.rows &&
      record.terrain.every(
        (row) => typeof row === 'string' && row.length === this.room.cols,
      )
    ) {
      this.terrain.splice(0, this.terrain.length, ...record.terrain);
      this.refreshMirrors();
    }
    for (const e of this.entities) {
      const state = record?.entities?.[e.id];
      if (state) {
        for (const k of dynamicKeys)
          if (state[k] !== undefined) e[k] = copy(state[k]);
        if (state.lit !== undefined) e.props.lit = state.lit;
        if (state.windActive !== undefined) e.props.active = state.windActive;
      }
      if (!this.progress.flags[this.key(e)]) continue;
      switch (e.type) {
        case 'spirit':
        case 'spirit_echo':
        case 'orange':
        case 'lore':
          e.taken = true;
          break;
        case 'gate':
          e.latched = true;
          e.open = 1;
          break;
        case 'candle':
          e.props.lit = true;
          break;
        case 'exit':
          e.latched = true;
          break;
        case 'valve':
        case 'lever':
          e.opened = true;
          break;
        case 'heavy_anchor':
        case 'trapdoor':
        case 'bone_plug':
        case 'brain':
        case 'final_tooth':
          e.removed = true;
          break;
      }
    }
    for (const plug of this.entities.filter(
      (e) => e.removed && ['heavy_anchor', 'bone_plug'].includes(e.type),
    ))
      this.openWind(plug);
  }

  go(roomId, spawnId, position) {
    const room = this.rooms.find((r) => r.id === roomId);
    if (!room) return false;
    this.enterRoom(room, spawnId);
    this.restoreRoom(this.archived[roomId]);
    delete this.archived[roomId];
    this.respawn();
    if (position && this.fits({ x: position.x, y: position.y, w: 1, h: 1 }))
      Object.assign(this.player, { x: position.x, y: position.y });
    this.safe = { x: this.player.x, y: this.player.y };
    this.puffed = false;
    this.held = null;
    this.cargo = null;
    this.resonance = null;
    this.maxDepth = 0;
    this.lastWall = null;
    this.altarContact = null;
    this.effects = [];
    this.tip = null;
    this.transition = null;
    this.hitstop = 0;
    this.queuedJump = false;
    this.immune = 0.8;
    this.head = null;
    this.panel = null;
    this.startHead();
    if (!this.progress.visited.includes(roomId))
      this.progress.visited.push(roomId);
    this.publish('room', { roomId });
    this.publish('save');
    return true;
  }

  resetRoom() {
    this.progress.stats.resets++;
    this.panel = null;
    const room = this.room;
    for (const e of room.entities) {
      if (
        ![
          'gate',
          'lever',
          'exit',
          'valve',
          'heavy_anchor',
          'trapdoor',
          'bone_plug',
          'candle',
        ].includes(e.type)
      )
        continue;
      delete this.progress.flags[room.id + '/' + e.id];
      if (e.props?.flag) delete this.progress.flags[e.props.flag];
    }
    this.roomStates.delete(room);
    delete this.archived[room.id];
    this.go(room.id, this.spawn.id);
    this.publish('reset');
  }

  // Campaign rooms connect through authored doors. Physical seams belong to the workshop sandbox.
  crossRoomEdge() {}
  *colliders(bounds, exclude, platforms = true) {
    yield* super.colliders(bounds, exclude, platforms, false);
  }

  *entityColliders(state, exclude, platforms) {
    for (const solid of super.entityColliders(state, exclude, platforms)) {
      if (solid !== this.cargo || exclude !== this.player) yield solid;
    }
    for (const e of state.entities) {
      if (e.removed || e === exclude) continue;
      switch (e.type) {
        case 'mirror_wall':
          yield { ...e, tile: 'H', mirror: true };
          break;
        case 'heavy_anchor':
        case 'trapdoor':
        case 'final_tooth':
          yield e;
          break;
        case 'valve':
          if (!e.opened) yield e;
          break;
        case 'mirror_platform':
        case 'moving_platform':
        case 'crumble_platform':
          if (platforms)
            yield {
              ...e,
              oneWay: true,
              mirror: e.type === 'mirror_platform',
              source: e,
            };
          break;
      }
    }
  }

  findWall() {
    for (const [axis, direction] of [
      ['x', -1],
      ['x', 1],
      ['y', -1],
    ]) {
      const gap = this.sweep(this.player, axis, direction * octopus.clingReach);
      if (!gap.hit || !['H', 'S'].includes(gap.hit.tile)) continue;
      if (this.entities.some((e) => e.type === 'slick' && touch(e, gap.hit)))
        continue;
      return { axis, direction, ...gap };
    }
    return null;
  }

  submerged(p = this.player) {
    return this.entities.find(
      (e) =>
        e.type === 'water' &&
        cx(p) >= e.x &&
        cx(p) < e.x + e.w &&
        cy(p) >= e.y &&
        cy(p) < bottom(e),
    );
  }

  openWind(e) {
    for (const w of this.winds)
      if (e.props.channel && w.props.channel === e.props.channel)
        w.props.active = true;
  }

  channelCount(channel) {
    if (!channel) return 0;
    return this.entities.filter(
      (e) =>
        e.props.channel === channel &&
        ((e.type === 'pressure_plate' && e.active) ||
          (e.type === 'candle' && e.props.lit) ||
          (['lever', 'valve'].includes(e.type) && e.opened) ||
          (['bone_plug', 'heavy_anchor', 'trapdoor'].includes(e.type) &&
            e.removed) ||
          (e.type === 'vent' && (e.blocked || e.latched)) ||
          (e.type === 'acid' && e.targetRise > 0)),
    ).length;
  }

  updatePlates() {
    // The workshop solver handles contact, plate release timers and anti-crush gate motion.
    const gates = this.gates;
    this.gates = [];
    super.updatePlates();
    this.gates = gates;
    for (const e of gates) {
      const channel = e.props.channel;
      let paired = true;
      if (e.props.impactWindow) {
        const shot = this.resonance,
          plates = this.plates.filter((p) => p.props.channel === channel);
        paired = false;
        if (shot && this.time - shot.at <= e.props.impactWindow) {
          const box = this.blocks.find((b) => b.id === shot.box);
          for (const plate of plates) {
            if (this.isPressed(plate, this.player)) shot.playerPlate = plate.id;
            if (box && this.isPressed(plate, box)) shot.boxPlate = plate.id;
          }
          paired =
            shot.playerPlate &&
            shot.boxPlate &&
            shot.playerPlate !== shot.boxPlate;
        }
      }
      const on =
        e.latched ||
        (paired &&
          this.eligible(e) &&
          (!channel ||
            this.channelCount(channel) >= (e.props.requireCount ?? 1)));
      if (on && !e.active) {
        this.sound('gate');
        if (
          this.plates.filter((p) => p.props.channel === channel && p.active)
            .length >= 2
        )
          this.know('K5');
        if (e.props.latch && !e.latched) {
          e.latched = true;
          this.mark(e);
        }
      }
      e.active = on;
      const next = clamp(e.open + (on ? 5 : -5) * STEP, 0, 1);
      if (
        on ||
        ![this.player, ...this.blocks].some(
          (b) => !b.removed && touch(b, { ...e, h: e.h * (1 - next) }),
        )
      )
        e.open = next;
    }
  }

  updatePlugs(held) {
    const before = this.plugs.filter((e) => !e.removed);
    super.updatePlugs(held && !this.player.inflated);
    for (const e of before)
      if (e.removed) {
        this.mark(e);
        this.know('K10');
      }
  }

  resizePlayer(inflate) {
    if (inflate && !this.player.inflated) {
      const nearby = this.entities.filter(
        (e) => e.type === 'valve' && !e.opened && touch(this.player, e, 0.5),
      );
      const lift = this.blocks.filter(
        (e) => !e.removed && feetOn(e, this.player),
      );
      const old = lift.map((e) => e.y);
      nearby.forEach((e) => {
        e.opened = true;
      });
      lift.forEach((e) => {
        this.move(e, 'y', -0.5);
      });
      super.resizePlayer(true);
      if (this.player.inflated) {
        for (const e of nearby) {
          this.mark(e);
          this.know('K15');
        }
        if (lift.length) this.know('K15');
      } else {
        nearby.forEach((e) => {
          e.opened = false;
        });
        lift.forEach((e, i) => {
          e.y = old[i];
        });
      }
    } else super.resizePlayer(inflate);
  }

  windAt(p) {
    const result = super.windAt(p);
    for (const w of this.winds) {
      if (!touch(p, w) || w.props.active === false) continue;
      const [x, y] = vector(w.props.dir, 1);
      const strength = w.props.strength ?? 1;
      if (!activePhase(w, this.time)) {
        result.x -= x * strength;
        result.y -= y * strength;
      } else if (
        w.props.channel &&
        this.entities.some(
          (e) =>
            e.type === 'vent' &&
            (e.blocked || e.latched) &&
            e.props.channel === w.props.channel,
        )
      ) {
        result.x += x * strength;
        result.y += y * strength;
      }
    }
    return result;
  }

  updateLiquids() {
    super.updateLiquids();
    for (const e of this.acids) if (e.targetRise > 0) this.know('K9');
    for (const e of this.entities) {
      if (
        e.removed ||
        !['moving_platform', 'crumble_platform'].includes(e.type)
      )
        continue;
      const riders = [
        this.player,
        ...this.blocks.filter((b) => !b.removed),
      ].filter((b) => feetOn(b, e));
      if (
        (e.type === 'crumble_platform' || e.props.crumble) &&
        (riders.length || e.crumble)
      ) {
        e.crumble = (e.crumble || 0) + STEP;
        if (e.crumble >= (e.props.delay ?? 0.85)) {
          e.removed = true;
          continue;
        }
      }
      const distance =
        e.props.distance ?? (e.type === 'moving_platform' ? 3 : 0);
      if (!distance) continue;
      const axis = e.props.axis === 'y' ? 'y' : 'x';
      const original = this.room.entities.find((src) => src.id === e.id);
      const cycle =
        (this.time / Math.max(0.3, e.props.period ?? 4) +
          (e.props.phase ?? 0)) *
        2 *
        Math.PI;
      const delta =
        original[axis] + (1 - Math.cos(cycle)) * 0.5 * distance - e[axis];
      for (const b of riders) {
        const swept = this.sweep(b, axis, delta);
        b[axis] += swept.distance;
        if (
          b === this.player &&
          swept.hit &&
          axis === 'y' &&
          delta < 0 &&
          Math.abs(swept.distance - delta) > 0.005
        )
          this.revive();
      }
      e[axis] += delta;
    }
  }

  ray(dir) {
    const [dx, dy] = dir;
    const p = this.player,
      reach = 2.5,
      pad = 0.12;
    const offset = Math.min(
      dx ? (p.w * 0.5) / Math.abs(dx) : Infinity,
      dy ? (p.h * 0.5) / Math.abs(dy) : Infinity,
    );
    const origin = {
      x: cx(p) + dx * (offset + 0.01),
      y: cy(p) + dy * (offset + 0.01),
    };
    const bounds = {
      x: origin.x + Math.min(0, dx * reach) - pad,
      y: origin.y + Math.min(0, dy * reach) - pad,
      w: Math.abs(dx) * reach + 2 * pad,
      h: Math.abs(dy) * reach + 2 * pad,
    };
    const targets = [
      ...this.colliders(bounds, p, false),
      ...this.entities.filter(
        (e) =>
          !e.removed && ['candle', 'brain', 'final_tooth'].includes(e.type),
      ),
    ];
    // Mirror candles below a horizontal line project a second actionable flame above it.
    for (const line of this.mirrors) {
      for (const source of this.entities.filter(
        (e) =>
          e.type === 'candle' &&
          e.x >= line.x &&
          e.x < line.x + line.w &&
          e.y > line.y,
      )) {
        targets.push({
          ...source,
          y: 2 * (line.y + 0.5) - bottom(source),
          source,
          mirror: true,
        });
      }
    }
    const ordered = targets
      .map((target) => ({
        target,
        distance: rayDistance(origin, dx, dy, target, pad, reach),
      }))
      .filter(
        ({ target, distance }) =>
          Number.isFinite(distance) &&
          (cx(target) - cx(p)) * dx + (cy(target) - cy(p)) * dy > 0,
      )
      .sort(
        (a, b) =>
          a.distance - b.distance ||
          Number(b.target.type === 'candle') -
            Number(a.target.type === 'candle'),
      );
    let hit = null,
      distance = reach;
    for (const item of ordered) {
      if (item.target.type === 'candle') {
        const candle = item.target.source ?? item.target;
        if (!candle.props.lit) {
          candle.props.lit = true;
          this.sound('ignite');
          this.mark(candle);
          this.know('K12');
          if (item.target.mirror) this.know('K13');
        }
      } else {
        hit = item.target;
        distance = item.distance;
        break;
      }
    }
    return {
      hit,
      x: origin.x + dx * distance,
      y: origin.y + dy * distance,
      origin,
    };
  }

  fire(aim) {
    this.progress.stats.shots++;
    const p = this.player;
    const [dx, dy] = vector(aim, p.facing);
    const { hit, origin, x, y } = this.ray([dx, dy]);
    const heavy =
      this.held && ['heavy_anchor', 'trapdoor'].includes(this.held.type);
    const carry = this.held?.type === 'bone_box' ? this.held : null;
    const hard =
      heavy ||
      carry ||
      hit?.tile === 'H' ||
      [
        'bone_box',
        'gate',
        'brain',
        'final_tooth',
        'heavy_anchor',
        'trapdoor',
      ].includes(hit?.type);
    const soft =
      !heavy && !carry && (hit?.tile === 'S' || hit?.type === 'bone_plug');
    const tint = soft ? '#d49ae8' : hard ? '#e4ffff' : '#7cf7ef';
    p.shotCooldown = shrimp.cooldownSeconds;
    if (dx) p.facing = Math.sign(dx);
    p.pose = { kind: dx ? 'side' : 'vertical', until: this.time + 0.17 };
    this.effect('trace', x, y, tint, 0.16, { origin });
    this.effect('ring', x, y, tint, 0.32, {
      soft,
      hard: Boolean(hard),
      shot: true,
    });
    if (hit?.tile !== 'B')
      this.sound(
        soft ? 'soft' : hard ? 'hard' : this.submerged() ? 'waterShot' : 'air',
      );
    if (hit?.tile === 'B') {
      const { state, col, row } = hit;
      state.terrain[row] =
        state.terrain[row].slice(0, col) +
        '.' +
        state.terrain[row].slice(col + 1);
      this.refreshMirrors(state);
      this.effect('chips', x, y, '#f4ac84');
      this.sound('crack');
    }
    if (
      hit?.type === 'brain' &&
      skills.every((s) => this.abilities[s]) &&
      this.eligible(hit) &&
      (!hit.props.channel ||
        this.channelCount(hit.props.channel) >= (hit.props.requireCount ?? 1))
    ) {
      hit.removed = true;
      Object.assign(this.progress.flags, {
        brain: true,
        awakened: true,
        chase: true,
      });
      this.mark(hit);
      this.startHead();
      this.publish('awakened');
    }
    if (
      hit?.type === 'final_tooth' &&
      this.progress.flags.awakened &&
      this.eligible(hit)
    ) {
      hit.removed = true;
      this.mark(hit);
      this.effect('chips', x, y, '#ffe4ac', 0.7);
      this.publish('daylight');
    }
    if (heavy) {
      this.held.removed = true;
      this.mark(this.held);
      this.openWind(this.held);
      this.know('K17');
      this.sound('yank');
      this.effect('yank', cx(this.held), cy(this.held), '#ffecb5');
    }
    if (hit?.type === 'bone_box' && hit !== carry && !hit.slide) {
      const axis = Math.abs(dx) >= Math.abs(dy) ? 'x' : 'y';
      this.resonance = { at: this.time, box: hit.id };
      hit.slide = {
        axis,
        remaining: Math.sign(axis === 'x' ? dx : dy) * shrimp.boneBoxSlideTiles,
      };
    }
    if (heavy)
      this.effect('heave', this.held.x, this.held.y, '#fff1cb', 0.7, {
        item: this.held.type,
      });
    if (soft) {
      this.know('K2');
      return false;
    }
    if (!hard && !p.airShot && !p.grounded) return false;
    if (!hard) {
      if (!p.grounded) this.know('K1');
      if (p.hardLaunch && dy > 0.9) this.know('K3');
      p.airShot = false;
    }
    if (hard && hit?.tile === 'H') {
      this.know('K2');
      if (dx && this.lastWall === -Math.sign(dx) && !p.grounded)
        this.know('K4');
      if (dx) this.lastWall = Math.sign(dx);
    }
    if (hard && dy > 0.9) p.hardLaunch = true;
    if (hit?.mirror) this.know('K13');
    if (p.inflated && !p.grounded && dx) this.know('K6');
    if (carry) {
      this.cargo = carry;
      carry.slide = null;
      this.cargoTime = 0.65;
      p.pullBox = carry;
      this.know('K16');
    }
    const distance =
      (hard ? shrimp.hardRecoilTiles : shrimp.airRecoilTiles) *
      (p.inflated ? shrimp.inflatedMultiplier : 1) *
      (this.submerged() ? 0.65 : 1);
    p.recoil = null;
    p.vx = 0;
    p.downRecoil = 0;
    if (dx) {
      const duration = dy
        ? (2.4 * Math.abs(dx) * distance) /
          Math.sqrt(2 * movement.gravity * distance * Math.abs(dy))
        : shrimp.recoilSeconds;
      this.startRecoil(p, -dx * distance, duration);
    }
    p.vy = dy
      ? -Math.sign(dy) *
        Math.sqrt(2 * movement.gravity * distance * Math.abs(dy))
      : 0;
    if (dy < 0) p.downRecoil = distance * Math.abs(dy);
    if (carry && !dy) p.vy = -Math.sqrt(2 * movement.gravity * 0.8);
    if (hard && !dy && hit?.tile === 'H')
      p.vy = -Math.sqrt(2 * movement.gravity * shrimp.hardSideLiftTiles);
    if (p.cling && !hard && !dy) p.vy = -7;
    p.trail = [this.trailSample(p)];
    p.glide = dx && !dy ? shrimp.glideSeconds : 0;
    p.grounded = false;
    p.coyote = 0;
    p.jumpCut = false;
    p.skillFlight = true;
    p.cling = null;
    p.clingCooldown = octopus.shotReleaseCooldownSeconds;
    if (hard) {
      this.effect('flash', x, y, tint, 0.12);
      this.hitstop = 2;
      this.shake = 0.19;
    }
    return true;
  }

  updatePlayer(input, jumpPressed) {
    const p = this.player;
    const old = { x: p.x, y: p.y };
    const water = this.submerged();
    const holding = input.tentacle && this.abilities.octopus && !input.inflate;
    this.held = holding
      ? this.entities
          .filter(
            (e) =>
              !e.removed &&
              ['heavy_anchor', 'trapdoor', 'bone_box', 'lever'].includes(
                e.type,
              ) &&
              touch(p, e, 0.48),
          )
          .sort(
            (a, b) =>
              Math.hypot(cx(p) - cx(a), cy(p) - cy(a)) -
              Math.hypot(cx(p) - cx(b), cy(p) - cy(b)),
          )[0]
      : null;
    if (this.held?.type === 'lever' && !this.held.opened) {
      this.held.opened = true;
      this.mark(this.held);
      this.openWind(this.held);
      this.sound('suction');
    }
    if (this.held && ['trapdoor', 'heavy_anchor'].includes(this.held.type))
      this.held.shake = 0.18;
    const vxInput = water
      ? input.inflate
        ? 0
        : (input.x || 0) * 0.57
      : input.x;
    if (water && !p.recoil && !p.downRecoil) {
      if (input.inflate) {
        // Speed builds over the actual submerged distance. Momentum carries out of the surface.
        p.vx = 0;
        this.maxDepth = Math.max(this.maxDepth, cy(p) - water.y);
        const launchSpeed = Math.sqrt(
          2 * movement.gravity * Math.min(10, 2.7 + this.maxDepth * 0.95),
        );
        p.vy = Math.max(
          -launchSpeed - movement.gravity * STEP,
          Math.min(1, p.vy) - 75 * STEP,
        );
      } else {
        this.maxDepth = 0;
        p.vy = clamp(p.vy + (input.y || 0) * 18 * STEP, -10, 5);
        if (jumpPressed && p.grounded) p.waterJump = true;
      }
    }
    super.updatePlayer(
      { ...input, x: vxInput, tentacle: holding },
      jumpPressed,
    );
    if (water && !p.inflated && p.waterJump && p.vy < 0) {
      p.vy *= 0.82;
      p.waterJump = false;
    }
    if (water && cy(p) < water.y && p.inflated && p.vy < 0) {
      this.sound('breach');
      this.effect('breach', cx(p), water.y, '#a6eafc');
      if (this.maxDepth >= 1) this.know('K8');
    }
    if (!water) this.maxDepth = 0;
    if (p.pullBox) this.know('K10');
    if (p.mirrorContact) this.know('K13');
    if (p.grounded) {
      this.lastWall = null;
      p.hardLaunch = false;
    }
    for (const e of this.entities) {
      if (e.type === 'vent') {
        e.blocked = p.inflated && touch(e, p, 0.14);
        if (e.blocked) {
          if (e.props.latch) e.latched = true;
          this.know('K7');
        }
      }
      if (e.type === 'slick' && p.inflated && touch(e, p, 0.65))
        this.know('K11');
    }
    const slipping =
      holding &&
      !p.cling &&
      this.entities.some((e) => e.type === 'slick' && touch(e, p, 0.12));
    if (slipping && !p.slipping) this.sound('slip');
    p.slipping = slipping;
    if (this.cargo) {
      const b = this.cargo;
      this.cargoTime -= STEP;
      if (!holding || this.cargoTime <= 0 || b.removed) {
        this.cargo = null;
        return;
      }
      const dx = p.x - old.x,
        dy = p.y - old.y;
      const tx = this.move(b, 'x', dx),
        ty = this.move(b, 'y', dy);
      b.vy = 0;
      // Stop the coupled motion at the first obstruction, keeping the box beside the player.
      if (
        Math.abs(tx.distance - dx) > 0.001 ||
        Math.abs(ty.distance - dy) > 0.001
      ) {
        p.x = old.x + tx.distance;
        p.y = old.y + ty.distance;
        this.cargo = null;
        p.recoil = null;
      } else p.pullBox = b;
    }
  }

  updateBlocks() {
    const box = this.cargo;
    if (box) this.blocks = this.blocks.filter((b) => b !== box);
    try {
      super.updateBlocks();
    } finally {
      if (box) this.blocks = this.roomStates.get(this.room).blocks;
    }
    for (const b of this.blocks) {
      if (b === box || b.removed || b.dissolve) continue;
      // Firmly blocked vents redirect the side branch onto nearby cargo.
      for (const wind of this.winds.filter(
        (w) => w.props.channel && w.props.active !== false && touch(w, b),
      )) {
        const plugged = this.entities.some(
          (e) =>
            e.type === 'vent' &&
            (e.blocked || e.latched) &&
            e.props.channel === wind.props.channel,
        );
        if (plugged && activePhase(wind, this.time)) {
          const [dx, dy] = vector(wind.props.dir, 1);
          this.moveBlock(b, 'x', dx * STEP * 4);
          this.moveBlock(b, 'y', dy * STEP * 5);
          if (dy < 0) b.vy = 0;
        }
      }
    }
  }

  moveBlock(block, axis, delta) {
    let impact = this.sweep(block, axis, delta);
    if (
      impact.hit?.tile === 'B' &&
      block.type === 'bone_box' &&
      (block.slide || block.vy > 9)
    ) {
      const { state, col, row } = impact.hit;
      state.terrain[row] =
        state.terrain[row].slice(0, col) +
        '.' +
        state.terrain[row].slice(col + 1);
      this.refreshMirrors(state);
      this.sound('crack');
    }
    return super.moveBlock(block, axis, delta);
  }

  startHead() {
    if (!this.progress.flags.chase || this.progress.completed) return;
    const marker = this.entities.find((e) => e.type === 'whale_head');
    if (
      !marker &&
      this.room.act !== 6 &&
      !this.entities.some((e) => e.type === 'brain' && e.removed)
    )
      return;
    const facing = marker?.props.dir === 'left' ? -1 : 1;
    this.head = {
      born: this.time,
      x: marker?.x ?? this.player.x - facing * 10,
      y: marker?.y ?? this.player.y - 1,
      w: marker?.w ?? 2.2,
      h: marker?.h ?? 1.7,
      facing,
      stun: this.room.act === 6 ? 0.85 : 1.1,
      speed: marker?.props.speed ?? 2.15,
    };
  }

  updateHead() {
    if (!this.head) return;
    const h = this.head,
      p = this.player;
    if (!h.roared) {
      h.roared = true;
      this.sound('roar');
    }
    if (h.stun > 0) {
      h.stun -= STEP;
      return;
    }
    const dx = cx(p) - cx(h),
      dy = cy(p) - cy(h);
    const d = Math.max(0.01, Math.hypot(dx, dy));
    if (Math.abs(dx) > 0.2) h.facing = Math.sign(dx);
    const pursuit = h.speed + clamp((d - 4) * 0.65, 0, 6);
    h.x += (dx / d) * pursuit * STEP;
    h.y += (dy / d) * pursuit * STEP;
    if (d < h.w + 1 && this.time >= (h.biteAt ?? -1) + 0.7)
      h.biteAt = this.time;
    if (touch(p, h) && this.damage(1, 'head', true) && this.head) {
      this.head.stun = 2.5;
      this.head.x -= h.facing * 2;
    }
  }

  backToSafety() {
    const safe = this.safe;
    this.respawn();
    if (safe && this.fits({ ...safe, w: 1, h: 1 }))
      Object.assign(this.player, safe);
    this.puffed = false;
    this.cargo = null;
    this.held = null;
    this.player.grounded = Boolean(this.sweep(this.player, 'y', 0.04).hit);
    this.immune = 1.15;
  }

  revive() {
    this.progress.stats.deaths++;
    const point = this.progress.checkpoint;
    this.roomStates.delete(this.room);
    delete this.archived[this.room.id];
    this.progress.hearts = 3;
    this.go(
      point.roomId,
      point.spawnId,
      Number.isFinite(point.x) ? point : null,
    );
    this.sound('death');
    this.publish('revive');
  }

  damage(amount, cause, rewind) {
    if (this.immune > 0 || !amount) return false;
    this.progress.stats.hits++;
    this.progress.hearts = Math.max(0, this.progress.hearts - amount);
    this.immune = 1.15;
    this.effect(
      cause === 'acid' ? 'acidSplash' : 'hurt',
      cx(this.player),
      cy(this.player),
      '#ffb5b8',
    );
    this.publish('damage', { amount, cause });
    this.sound(cause === 'spike' && amount === 0.5 ? 'poke' : 'hurt');
    if (!this.progress.hearts) this.revive();
    else if (rewind) this.backToSafety();
    else {
      this.player.vy = -6;
      this.player.vx = -this.player.facing * 5;
    }
    this.publish('save');
    return true;
  }

  contacts() {
    const p = this.player;
    const altar = this.entities.find(
      (e) => e.type === 'checkpoint' && touch(e, p),
    );
    for (const e of this.entities) {
      if (e.removed || !touch(e, p) || !this.eligible(e)) continue;
      switch (e.type) {
        case 'checkpoint':
          if (this.altarContact !== e.id && altar === e) {
            this.progress.hearts = 3;
            this.progress.checkpoint = {
              roomId: this.room.id,
              spawnId: this.spawn.id,
              x: p.x,
              y: p.y,
            };
            this.mark(e);
            this.sound('altar');
            this.effect(
              e.props.state === 'corrupt' ? 'corrupt' : 'save',
              cx(e),
              cy(e),
              '#ddffdc',
            );
            this.publish('checkpoint', { id: e.id });
            if (e.props.ability) this.grant(e);
          }
          break;
        case 'spirit':
          if (!e.taken) {
            e.taken = true;
            this.grant(e);
            this.mark(e);
          }
          break;
        case 'orange':
          if (!e.taken && this.progress.hearts < 3) {
            e.taken = true;
            this.progress.hearts = Math.min(3, this.progress.hearts + 1);
            this.mark(e);
            this.progress.oranges++;
            this.sound('orange');
            this.effect('heal', cx(p), cy(p), '#ffe09a');
            this.publish('heal', { amount: 1 });
          }
          break;
        case 'fake_wall':
          this.know('K14');
          e.discovered = true;
          break;
        case 'mural':
          if (
            this.command.interactPressed &&
            !this.has(e.props.flag) &&
            this.room.instrument
          ) {
            this.panel = {
              entity: e,
              board: this.room.instrument,
              history: [],
            };
            this.progress.rubbings[this.room.id] ??= initialBoard(
              this.room.instrument,
            );
            this.publish('mural', { id: e.id });
          }
          break;
        case 'lore':
          if (!e.taken) {
            e.taken = true;
            this.mark(e);
            this.publish('lore', { id: e.id, text: e.props.text });
          }
          break;
        case 'spirit_echo':
          if (
            !e.taken &&
            this.progress.flags.chase &&
            this.abilities[e.props.ability]
          ) {
            e.taken = true;
            this.progress.flags['echo_' + e.props.ability] = true;
            this.mark(e);
            this.publish('echo', { ability: e.props.ability });
            if (this.head) this.head.stun = 5;
          }
          break;
        case 'tongue':
          if (
            !this.progress.flags.awakened &&
            (p.vx < 0 || this.command.x < 0)
          ) {
            this.move(p, 'x', 0.17);
            p.vx = 6;
          }
          break;
      }
    }
    this.altarContact = altar?.id;
  }

  grant(e) {
    const ability = e.props.ability;
    if (!skills.includes(ability) || this.abilities[ability]) return;
    this.abilities[ability] = true;
    if (!this.progress.spirits.includes(ability))
      this.progress.spirits.push(ability);
    this.publish('ability', { ability });
  }

  updateHazards() {
    const p = this.player;
    this.immune = Math.max(0, this.immune - STEP);
    if (p.y > this.room.rows + 0.5) {
      this.progress.stats.falls++;
      this.backToSafety();
      this.publish('fall');
      return;
    }
    const acid =
      this.acids.some((e) => touch(p, this.acidShape(e))) ||
      this.entities.some(
        (e) =>
          e.type === 'acid_rain' && activePhase(e, this.time) && touch(p, e),
      );
    const teeth = this.hazards.find(
      (e) =>
        e.type === 'teeth' &&
        teethGeometry(e, this.time).some((jaw) => touch(p, jaw)),
    );
    const spike = this.hazards.find(
      (e) =>
        e.type === 'spike' &&
        touch(p, { x: e.x + 0.1, y: e.y + 0.16, w: e.w - 0.2, h: e.h - 0.16 }),
    );
    const danger =
      acid && !p.inflated ? 'acid' : teeth ? 'teeth' : spike ? 'spike' : null;
    if (danger) {
      if (!this.damage(p.inflated ? 0.5 : 1, danger, true)) this.backToSafety();
      return;
    }
    if (
      p.grounded &&
      !acid &&
      !teeth &&
      !spike &&
      !this.submerged() &&
      !this.headContact() &&
      !this.entities.some((e) => e.type === 'acid_rain' && touch(p, e))
    ) {
      const surface = this.sweep(p, 'y', 0.03).hit;
      const footing = this.sweep(
        { x: cx(p) - 0.14, y: p.y, w: 0.28, h: p.h },
        'y',
        0.03,
      ).hit;
      if (footing && surface && !surface.source && !surface.type)
        this.safe = { x: cx(p) - 0.5, y: bottom(p) - 1 };
    }
    this.contacts();
    this.updateHead();
    if (p !== this.player || this.progress.completed) return;
    const tooth = this.entities.find(
      (e) => e.type === 'final_tooth' && e.removed,
    );
    if (tooth && p.x + p.w <= tooth.x && this.progress.flags.awakened) {
      this.progress.completed = true;
      this.head = null;
      this.publish('save');
      this.publish('ending');
      return;
    }
    const exit = this.exits.find(
      (e) => touch(p, e) && (!e.props.manual || this.command.interactPressed),
    );
    if (!exit) this.exitLock = false;
    else if (!this.exitLock && this.eligible(exit)) {
      const { channel, requireCount } = exit.props;
      if (
        !exit.latched &&
        channel &&
        this.channelCount(channel) < (requireCount ?? 1)
      )
        return;
      if (channel && !exit.latched) {
        exit.latched = true;
        this.mark(exit);
      }
      this.know(exit.props.knowledge);
      this.exitLock = true;
      const motion = {
        vx: p.vx,
        vy: p.vy,
        airShot: p.airShot,
        facing: p.facing,
        grounded: p.grounded,
      };
      const lift = clamp(bottom(p) - bottom(exit), -3, 0),
        inflated = p.inflated;
      const oldAct = this.room.act;
      if (!this.go(exit.props.toRoom, exit.props.toSpawnId)) return;
      if (!exit.props.manual && oldAct === this.room.act) {
        const candidate = { ...this.player, y: this.player.y + lift };
        if (this.fits(candidate)) this.player.y = candidate.y;
        Object.assign(this.player, motion);
        if (inflated) {
          this.resizePlayer(true);
          this.puffed = this.player.inflated;
        }
      }
    }
  }

  headContact() {
    return this.head && touch(this.player, this.head);
  }

  panelAction(action) {
    if (!this.panel) return false;
    const { board, entity, history } = this.panel,
      key = this.room.id;
    const state = this.progress.rubbings[key];
    if (action.close) {
      this.panel = null;
      return true;
    }
    if (action.undo) {
      if (!history.length) return false;
      this.progress.rubbings[key] = history.pop();
    } else {
      const before = copy(state);
      if (action.restart) this.progress.rubbings[key] = initialBoard(board);
      else if (!operate(board, state, action)) return false;
      history.push(before);
      if (history.length > 300) history.shift();
    }
    if (solved(board, this.progress.rubbings[key])) {
      if (this.room.optional)
        this.progress.flags['memory_' + this.room.act] = true;
      this.mark(entity);
      this.panel = null;
      this.publish('restored', { title: board.title });
      this.sound('gate');
    }
    this.publish('save');
    return true;
  }

  step(input = {}) {
    this.events = [];
    this.command = input;
    if (this.progress.completed || this.panel) return;
    if (input.resetPressed) {
      this.resetRoom();
      return;
    }
    if (input.puffPressed && this.abilities.puffer) this.puffed = !this.puffed;
    const frozen = this.hitstop > 0;
    super.step({
      ...input,
      inflate: this.puffed,
      tentacle: Boolean(input.tentacle && !this.puffed),
    });
    // A denied expansion is local to the requested spot. Release the toggle so that walking
    // out of a narrow tunnel cannot unexpectedly inflate the player.
    if (!frozen && !this.hitstop && this.puffed && !this.player.inflated)
      this.puffed = false;
  }
}
