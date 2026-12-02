import {
  clone,
  containsCell,
  layoutRooms,
  roomAt,
  roomX,
  roomY,
  solidTile,
  TYPES,
} from './schema.js';

import { GamepadInput, aimVector } from './gamepad.js';
import physics from './physics.js';

const { movement, shrimp, puffer, octopus } = physics;
export const STEP = 1 / physics.simulationHz;
export const DIRECTIONS = { up: [0, -1], down: [0, 1], left: [-1, 0], right: [1, 0] };
const EPSILON = 1e-6;
const { gravity: GRAVITY, fallSpeed: FALL_SPEED, walkSpeed: WALK_SPEED } = movement;
const BLOCK_TYPES = new Set(['bone_box', 'salt_block']);
const ABILITIES = ['shrimp', 'puffer', 'octopus'];
const clamp = (value, min, max) => Math.max(min, Math.min(max, value));
const approach = (value, target, change) => value + clamp(target - value, -change, change);
const centerX = (box) => box.x + box.w / 2;
const centerY = (box) => box.y + box.h / 2;
const bottom = (box) => box.y + box.h;
const recoilProgress = (t) => 0.3 * t + 0.7 * (1 - (1 - t) ** 3);
const recoilSpeed = (t) => 0.3 + 2.1 * (1 - t) ** 2;

// Intersect an aimed capsule's centerline with a padded box, in tile units.
export function rayDistance(origin, dx, dy, b, pad, reach) {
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

function spans(a, aSize, b, bSize) {
  return a + aSize > b + EPSILON && b + bSize > a + EPSILON;
}

function overlaps(a, b) {
  return spans(a.x, a.w, b.x, b.w) && spans(a.y, a.h, b.y, b.h);
}

export function teethGeometry(entity, time) {
  const period = Math.max(0.25, entity.props?.period ?? 2.4);
  const phase = (((time / period + (entity.props?.phase ?? 0)) % 1) + 1) % 1;
  const closure = Math.max(0, Math.cos(phase * Math.PI * 2));
  const openJaw = Math.min(0.2, entity.h * 0.16);
  const h = openJaw + (entity.h / 2 - openJaw) * closure;
  return [
    { x: entity.x, y: entity.y, w: entity.w, h },
    { x: entity.x, y: bottom(entity) - h, w: entity.w, h },
  ];
}

function spikeBounds(entity) {
  const { x, y, w, h } = entity;
  switch (entity.props.dir) {
    case 'down':
      return { x: x + w * 0.15, y, w: w * 0.7, h: h * 0.78 };
    case 'left':
      return { x: x + w * 0.22, y: y + h * 0.15, w: w * 0.78, h: h * 0.7 };
    case 'right':
      return { x, y: y + h * 0.15, w: w * 0.78, h: h * 0.7 };
    default:
      return { x: x + w * 0.15, y: y + h * 0.22, w: w * 0.7, h: h * 0.78 };
  }
}

export class PlayWorld {
  constructor(room, options = {}) {
    this.rooms = layoutRooms(options.project?.rooms ?? [room]);
    this.room = this.rooms.find(({ id }) => id === room.id) ?? room;
    this.sound = options.sound ?? (() => {});
    this.abilities = options.abilities ?? Object.fromEntries(ABILITIES.map((key) => [key, true]));
    this.reset(options);
  }

  stateFor(room) {
    if (this.roomStates.has(room)) return this.roomStates.get(room);
    const entities = room.entities.map((original) => {
      const entity = clone(original);
      const [, w, h, defaults] = TYPES[entity.type] ?? ['', 1, 1, {}];
      entity.w ??= w;
      entity.h ??= h;
      entity.props = { ...defaults, ...entity.props };
      entity.startY = entity.y;
      entity.vy = 0;
      entity.slide = null;
      entity.open = 0;
      entity.timer = 0;
      entity.dissolve = 0;
      entity.rise = 0;
      entity.targetRise = 0;
      if (entity.type === 'bone_plug') {
        entity.pull = 0;
        entity.shake = 0;
      }
      return entity;
    });
    const ofType = (type) => entities.filter((entity) => entity.type === type);
    const state = {
      room,
      terrain: [...room.terrain],
      entities,
      blocks: entities.filter((entity) => BLOCK_TYPES.has(entity.type)),
      acids: ofType('acid'),
      winds: ofType('wind'),
      platforms: ofType('float_platform'),
      plates: ofType('pressure_plate'),
      gates: ofType('gate'),
      exits: ofType('exit'),
      plugs: ofType('bone_plug'),
      mirrors: ofType('mirror_line'),
      mirrorTiles: new Map(),
      mirrorWinds: [],
      hazards: entities.filter((entity) => ['spike', 'teeth'].includes(entity.type)),
    };
    this.roomStates.set(room, state);
    this.refreshMirrors(state);
    return state;
  }

  enterRoom(room, spawnId) {
    Object.assign(this, this.stateFor(room));
    this.spawn = this.entities.find((entity) => entity.type === 'spawn' && entity.id === spawnId) ??
      this.entities.find((entity) => entity.type === 'spawn') ?? { x: 1, y: 1 };
  }

  reset({ spawnId, drop } = {}) {
    this.roomStates = new Map();
    this.enterRoom(this.room, spawnId);
    this.effects = [];
    this.time = 0;
    this.hitstop = 0;
    this.shake = 0;
    this.deathFrames = 0;
    this.queuedJump = false;
    this.fireBuffer = 0;
    this.queuedAim = null;
    this.tip = null;
    this.transition = null;
    this.respawn(drop);
  }

  respawn(drop) {
    const position = (drop && this.findDrop(drop)) || this.spawn;
    this.player = {
      x: position.x,
      y: position.y,
      w: 1,
      h: 1,
      vx: 0,
      vy: 0,
      grounded: false,
      facing: 1,
      coyote: 0,
      buffer: 0,
      jumpCut: false,
      airShot: true,
      shotCooldown: 0,
      inflated: false,
      puff: 1,
      puffVelocity: 0,
      pose: null,
      trail: [],
      glide: 0,
      rippleAt: 0,
      cling: null,
      clingCooldown: 0,
      recoil: null,
      mirrorContact: false,
    };
    const floor = this.sweep(this.player, 'y', 0.015);
    this.player.grounded = Boolean(floor.hit);
    this.player.mirrorContact = Boolean(floor.hit?.mirror);
    this.fireBuffer = 0;
    this.exitLock = this.exits.some((exit) => overlaps(exit, this.player));
  }

  findDrop(point) {
    const x = clamp(Math.floor(point.x), 0, this.room.cols - 1);
    const y = clamp(Math.floor(point.y), 0, this.room.rows - 1);
    for (let distance = 0; distance <= 4; distance++) {
      for (let dx = -distance; dx <= distance; dx++) {
        const dy = distance - Math.abs(dx);
        for (const sign of dy === 0 ? [1] : [-1, 1]) {
          const box = { x: x + dx, y: y + dy * sign, w: 1, h: 1 };
          if (this.fits(box)) return box;
        }
      }
    }
    return null;
  }

  refreshMirrors({ room, mirrorTiles, mirrorWinds, mirrors, terrain, winds } = this) {
    mirrorTiles.clear();
    mirrorWinds.length = 0;
    for (const line of mirrors) {
      const axis = line.y + 0.5;
      const left = Math.max(0, Math.floor(line.x));
      const right = Math.min(room.cols, Math.ceil(line.x + line.w));
      for (let y = Math.floor(axis) + 1; y < room.rows; y++) {
        const projectedY = Math.round(2 * axis - y - 1);
        if (projectedY < 0) break;
        for (let x = left; x < right; x++) {
          const tile = terrain[y]?.[x];
          if (solidTile(tile) || tile === '-') {
            const cells = mirrorTiles.get(projectedY) ?? new Set();
            cells.add(x);
            mirrorTiles.set(projectedY, cells);
          }
        }
      }
      for (const wind of winds) {
        const x = Math.max(line.x, wind.x);
        const w = Math.min(line.x + line.w, wind.x + wind.w) - x;
        const h = Math.min(bottom(wind) - axis, wind.h);
        if (w <= 0 || h <= 0) continue;
        const y = 2 * axis - bottom(wind);
        const dir = wind.props.dir;
        mirrorWinds.push({
          x,
          y,
          w,
          h,
          wind,
          dir: dir === 'up' ? 'down' : dir === 'down' ? 'up' : dir,
        });
      }
    }
  }

  *colliders(bounds, exclude, platforms = true, acrossRooms = exclude === this.player) {
    const minX = Math.floor(bounds.x - EPSILON);
    const maxX = Math.floor(bounds.x + bounds.w + EPSILON);
    const minY = Math.floor(bounds.y - EPSILON);
    const maxY = Math.floor(bottom(bounds) + EPSILON);
    const states = new Set([this]);
    for (let y = minY; y <= maxY; y++) {
      for (let x = minX; x <= maxX; x++) {
        const outside = x < 0 || x >= this.room.cols || y < 0 || y >= this.room.rows;
        const wx = roomX(this.room) + x;
        const wy = roomY(this.room) + y;
        const neighbor = outside && acrossRooms && roomAt(this.rooms, wx, wy);
        const state = neighbor ? this.stateFor(neighbor) : this;
        states.add(state);
        const col = wx - roomX(state.room);
        const row = wy - roomY(state.room);
        const tile =
          outside && !neighbor && (x < 0 || x >= this.room.cols || y < 0)
            ? 'S'
            : state.terrain[row]?.[col];
        if (solidTile(tile)) yield { x, y, w: 1, h: 1, tile, state, col, row };
        else if (platforms && tile === '-') yield { x, y, w: 1, h: 1, oneWay: true };
        else if (platforms && state.mirrorTiles.get(row)?.has(col)) {
          yield { x, y, w: 1, h: 1, oneWay: true, mirror: true };
        }
      }
    }
    for (const state of states) {
      const dx = roomX(state.room) - roomX(this.room);
      const dy = roomY(state.room) - roomY(this.room);
      for (const entity of this.entityColliders(state, exclude, platforms)) {
        yield state === this
          ? entity
          : { ...entity, x: entity.x + dx, y: entity.y + dy, remote: entity };
      }
    }
  }

  *entityColliders(state, exclude, platforms) {
    for (const entity of state.blocks) {
      if (entity !== exclude && !entity.removed && !entity.dissolve) yield entity;
    }
    for (const gate of state.gates) {
      if (gate.open < 1 - EPSILON) yield { ...gate, h: gate.h * (1 - gate.open) };
    }
    for (const plug of state.plugs) if (!plug.removed) yield plug;
    if (platforms) {
      for (const platform of state.platforms) yield { ...platform, oneWay: true, source: platform };
    }
  }

  fits(box, acrossRooms = false) {
    if (acrossRooms) {
      for (let y = Math.floor(box.y + EPSILON); y < Math.ceil(bottom(box) - EPSILON); y++) {
        for (let x = Math.floor(box.x + EPSILON); x < Math.ceil(box.x + box.w - EPSILON); x++) {
          if (!roomAt(this.rooms, roomX(this.room) + x, roomY(this.room) + y)) return false;
        }
      }
      return ![...this.colliders(box, this.player, false, true)].some((solid) =>
        overlaps(box, solid),
      );
    }
    return (
      box.x >= 0 &&
      box.y >= 0 &&
      box.x + box.w <= this.room.cols &&
      bottom(box) <= this.room.rows &&
      ![...this.colliders(box, null, false)].some((solid) => overlaps(box, solid))
    );
  }

  sweep(box, axis, delta, exclude = box) {
    if (Math.abs(delta) < EPSILON) return { distance: 0, hit: null };
    const vertical = axis === 'y';
    const across = vertical ? 'x' : 'y';
    const size = vertical ? 'h' : 'w';
    const otherSize = vertical ? 'w' : 'h';
    const forward = delta > 0;
    const bounds = {
      ...box,
      [axis]: box[axis] + Math.min(0, delta),
      [size]: box[size] + Math.abs(delta),
    };
    let distance = delta;
    let hit = null;
    for (const solid of this.colliders(bounds, exclude, vertical && forward)) {
      if (!spans(box[across], box[otherSize], solid[across], solid[otherSize])) continue;
      const gap = forward
        ? solid[axis] - (box[axis] + box[size])
        : solid[axis] + solid[size] - box[axis];
      if (
        forward
          ? gap >= -EPSILON && gap <= distance + EPSILON
          : gap <= EPSILON && gap >= distance - EPSILON
      ) {
        distance = forward ? Math.max(0, gap) : Math.min(0, gap);
        hit = solid;
      }
    }
    return { distance, hit };
  }

  move(box, axis, delta) {
    const result = this.sweep(box, axis, delta);
    box[axis] += result.distance;
    return result;
  }

  isPressed(plate, box) {
    const surface = bottom(plate);
    return (
      spans(plate.x + 0.08, plate.w - 0.16, box.x, box.w) && Math.abs(bottom(box) - surface) < 0.19
    );
  }

  updatePlates() {
    for (const plate of this.plates) {
      const wasPressed = plate.pressed;
      const previousTimer = plate.timer;
      plate.pressed =
        (!this.deathFrames && this.isPressed(plate, this.player)) ||
        this.blocks.some(
          (block) => block.type === 'bone_box' && !block.removed && this.isPressed(plate, block),
        );
      plate.timer = plate.pressed
        ? Math.max(0, plate.props.delay)
        : Math.max(0, plate.timer - STEP);
      plate.active = plate.pressed || plate.timer > EPSILON;
      if (plate.pressed && !wasPressed) this.sound('plate');
      if (
        !plate.pressed &&
        plate.timer > EPSILON &&
        Math.ceil(previousTimer * 4) !== Math.ceil(plate.timer * 4)
      )
        this.sound('tick');
    }
    for (const gate of this.gates) {
      const wasActive = gate.active;
      gate.active =
        this.plates.filter((plate) => plate.active && plate.props.channel === gate.props.channel)
          .length >= gate.props.requireCount;
      if (gate.active && !wasActive) this.sound('gate');
      const open = approach(gate.open, gate.active ? 1 : 0, STEP * 5);
      const closingShape = { ...gate, h: gate.h * (1 - open) };
      if (
        gate.active ||
        ![this.player, ...this.blocks].some(
          (box) => !box.removed && !box.dissolve && overlaps(box, closingShape),
        )
      ) {
        gate.open = open;
      }
    }
  }

  acidShape(entity) {
    return { x: entity.x, y: entity.startY - entity.rise, w: entity.w, h: entity.h + entity.rise };
  }

  moveBlock(block, axis, delta) {
    const p = this.player;
    const size = axis === 'x' ? 'w' : 'h';
    const across = axis === 'x' ? 'y' : 'x';
    const otherSize = axis === 'x' ? 'h' : 'w';
    const movement = this.sweep(block, axis, delta);
    if (spans(block[across], block[otherSize], p[across], p[otherSize])) {
      const gap = delta > 0 ? p[axis] - block[axis] - block[size] : p[axis] + p[size] - block[axis];
      if (
        delta > 0
          ? gap >= -EPSILON && gap < movement.distance
          : gap <= EPSILON && gap > movement.distance
      ) {
        movement.distance = delta > 0 ? Math.max(0, gap) : Math.min(0, gap);
        movement.hit = p;
      }
    }
    block[axis] += movement.distance;
    return movement;
  }

  updateBlocks() {
    for (const block of this.blocks) {
      if (block.removed) continue;
      if (block.dissolve > 0) {
        block.dissolve += STEP;
        if (block.dissolve >= 0.4) block.removed = true;
        continue;
      }
      const verticalSlide = block.slide?.axis === 'y';
      if (block.slide) {
        const { axis, remaining } = block.slide;
        const delta =
          Math.sign(remaining) * Math.min(Math.abs(remaining), STEP * shrimp.boneBoxSlideSpeed);
        const slide = this.moveBlock(block, axis, delta);
        block.slide.remaining -= slide.distance;
        if (slide.hit || Math.abs(block.slide.remaining) < EPSILON) block.slide = null;
      }
      if (verticalSlide) {
        block.vy = 0;
      } else {
        block.vy = Math.min(FALL_SPEED, block.vy + GRAVITY * STEP);
        const drop = this.moveBlock(block, 'y', block.vy * STEP);
        if (drop.hit) block.vy = 0;
      }
      if (block.y > this.room.rows + 2) block.removed = true;
      if (block.type !== 'salt_block') continue;
      const acid = this.acids.find(
        (entity) =>
          (!block.props.channel || block.props.channel === entity.props.channel) &&
          overlaps(block, this.acidShape(entity)),
      );
      if (acid) {
        block.dissolve = STEP;
        this.sound('dissolve');
        for (const basin of this.acids.filter(
          (entity) =>
            entity === acid || (acid.props.channel && entity.props.channel === acid.props.channel),
        )) {
          basin.targetRise = clamp(
            basin.targetRise + Math.max(0, basin.props.risePerSalt),
            0,
            basin.startY,
          );
        }
        this.effect('acidSplash', centerX(block), centerY(block), '#b8ffe1', 0.55);
      }
    }
  }

  updateLiquids() {
    for (const acid of this.acids) acid.rise = approach(acid.rise, acid.targetRise, STEP * 3.4);
    for (const platform of this.platforms) {
      const acids = this.acids.filter(
        (acid) => acid.props.channel && acid.props.channel === platform.props.channel,
      );
      const local = acids.filter((acid) => spans(acid.x, acid.w, platform.x, platform.w));
      const rise = Math.max(0, ...(local.length ? local : acids).map((acid) => acid.rise));
      const dy = Math.max(0, platform.startY - rise) - platform.y;
      if (Math.abs(dy) < EPSILON) continue;
      for (const box of [
        this.player,
        ...this.blocks.filter((item) => !item.removed && !item.dissolve),
      ]) {
        if (
          spans(box.x, box.w, platform.x, platform.w) &&
          bottom(box) <= platform.y + EPSILON &&
          bottom(box) >= platform.y + dy - EPSILON
        ) {
          this.move(box, 'y', platform.y + dy - bottom(box));
        }
      }
      platform.y += dy;
    }
  }

  resizePlayer(inflate) {
    const p = this.player;
    const size = inflate ? puffer.size : 1;
    if (size === p.w) return;
    const anchor = { x: centerX(p) - size / 2, y: bottom(p) - size, w: size, h: size };
    if (inflate) {
      // Prefer preserving foot height, then try a small ceiling or wall nudge.
      for (const dy of [0, 0.25, 0.5, -0.25]) {
        for (const dx of [0, -0.25, 0.25, -0.5, 0.5]) {
          const resized = { ...anchor, x: anchor.x + dx, y: anchor.y + dy };
          if (this.fits(resized, true)) {
            Object.assign(p, resized, { inflated: true });
            return;
          }
        }
      }
    } else {
      Object.assign(p, anchor, { inflated: false });
    }
  }

  findWall() {
    const p = this.player;
    for (const [axis, direction] of [
      ['x', -1],
      ['x', 1],
      ['y', -1],
    ]) {
      const gap = this.sweep(p, axis, direction * octopus.clingReach);
      if (gap.hit?.tile === 'S' || gap.hit?.tile === 'H') return { axis, direction, ...gap };
    }
    return null;
  }

  updatePlugs(held) {
    const p = this.player;
    for (const plug of this.plugs) {
      if (plug.removed) continue;
      plug.shake = Math.max(0, plug.shake - STEP);
      const reach = octopus.plugReach;
      const range = {
        x: plug.x - reach,
        y: plug.y - reach,
        w: plug.w + 2 * reach,
        h: plug.h + 2 * reach,
      };
      const pulling = plug.pull > 0;
      plug.pull = held && overlaps(range, p) ? plug.pull + STEP : 0;
      if (plug.pull > 0 && !pulling) this.sound('suction');
      if (plug.pull + EPSILON < octopus.plugHoldSeconds) continue;
      plug.removed = true;
      this.hitstop = 2;
      this.sound('unplug');
      this.effect('chips', centerX(plug), centerY(plug), '#ffdfb5');
      if (plug.props.channel) {
        for (const wind of this.winds) {
          if (wind.props.channel !== plug.props.channel) continue;
          wind.props.active = true;
          this.effect('flash', wind.x, wind.y, '#a8fff4', 0.45, { w: wind.w, h: wind.h });
        }
      }
    }
  }

  ray(dir) {
    const p = this.player;
    const [dx, dy] = dir;
    const reach = shrimp.reach;
    const origin = {
      x: centerX(p) + (dx * p.w) / 2,
      y: centerY(p) + (dy * p.h) / 2,
    };
    const half = shrimp.sweepWidth / 2;
    const bounds = {
      x: origin.x + Math.min(0, dx * reach) - (dy ? half : 0),
      y: origin.y + Math.min(0, dy * reach) - (dx ? half : 0),
      w: Math.abs(dx) * reach + (dy ? shrimp.sweepWidth : 0),
      h: Math.abs(dy) * reach + (dx ? shrimp.sweepWidth : 0),
    };
    const intersections = [];
    const targets = [
      ...this.colliders(bounds, p, false),
      ...this.entities.filter((entity) => entity.type === 'candle'),
    ];
    for (const target of targets) {
      if (dx && dy) {
        const distance = rayDistance(origin, dx, dy, target, half, reach);
        if (Number.isFinite(distance)) intersections.push({ target, distance });
        continue;
      }
      const across = dx ? 'y' : 'x';
      const size = dx ? 'h' : 'w';
      const axis = dx ? 'x' : 'y';
      const length = dx ? 'w' : 'h';
      const sign = dx || dy;
      if (!spans(origin[across] - half, shrimp.sweepWidth, target[across], target[size])) continue;
      const near = sign > 0 ? target[axis] : target[axis] + target[length];
      const far = sign > 0 ? target[axis] + target[length] : target[axis];
      const distance = (near - origin[axis]) * sign;
      if ((far - origin[axis]) * sign <= EPSILON || distance > reach + EPSILON) continue;
      intersections.push({ target, distance: Math.max(0, distance) });
    }
    intersections.sort((a, b) => a.distance - b.distance);
    let distance = reach;
    let hit = null;
    for (const intersection of intersections) {
      if (intersection.target.type === 'candle') {
        intersection.target.props.lit = true;
        continue;
      }
      ({ target: hit, distance } = intersection);
      break;
    }
    return { hit, x: origin.x + dx * distance, y: origin.y + dy * distance, origin };
  }

  effect(kind, x, y, color, duration = 0.32, extra = {}) {
    this.effects.push({ kind, x, y, color, age: 0, duration, ...extra });
  }

  showTip(text) {
    this.tip = { text, until: this.time + 1.5 };
  }

  startRecoil(p, distance, duration = shrimp.recoilSeconds) {
    p.recoil = { distance, duration, elapsed: 0 };
    p.vx = (recoilSpeed(0) * distance) / duration;
  }

  fire(aim) {
    const p = this.player;
    const [dx, dy] = aimVector(aim, p.facing);
    const { hit, x, y, origin } = this.ray([dx, dy]);
    const hard = hit?.tile === 'H' || hit?.type === 'bone_box' || hit?.type === 'gate';
    const soft = hit?.tile === 'S';
    p.shotCooldown = shrimp.cooldownSeconds;
    if (dx) p.facing = Math.sign(dx);
    const color = soft ? '#d49ae8' : hard ? '#e4ffff' : '#7cf7ef';
    this.effect('trace', x, y, color, 0.13, { origin });
    this.effect('ring', x, y, color, soft ? 0.28 : 0.36, { soft, hard: Boolean(hard), shot: true });
    p.pose = { kind: dx ? 'side' : 'vertical', until: this.time + 0.15 };
    this.effect('chips', x, y, color, 0.19);

    const brittle = hit?.tile === 'B';
    this.sound(
      brittle ? 'crack' : hard ? 'hard' : soft || hit?.type === 'bone_plug' ? 'soft' : 'air',
    );

    if (brittle) {
      const { state, col, row } = hit;
      const terrain = state.terrain;
      terrain[row] = terrain[row].slice(0, col) + '.' + terrain[row].slice(col + 1);
      this.refreshMirrors(state);
      this.effect('chips', hit.x + 0.5, hit.y + 0.5, '#f2af91');
    }
    const entity = hit?.remote ?? hit;
    if (entity?.type === 'bone_box' && !entity.slide) {
      entity.slide = { axis: dx ? 'x' : 'y', remaining: (dx || dy) * shrimp.boneBoxSlideTiles };
    }
    if (hit?.type === 'bone_plug') {
      entity.shake = 0.36;
      entity.shakeDir = [dx, dy];
      this.showTip('虾打不碎，需章鱼按住 L 拔出');
      return false;
    }
    if (soft) {
      this.showTip('软肉壁无法借力');
      return false;
    }
    if (!hard && !p.airShot && !p.grounded) return false;
    if (!hard) p.airShot = false;
    const distance =
      (hard ? shrimp.hardRecoilTiles : shrimp.airRecoilTiles) *
      (p.inflated ? shrimp.inflatedMultiplier : 1);
    if (hard) {
      this.hitstop = shrimp.hardHitstopFrames;
      this.shake = 0.19;
      this.effect('flash', hit.x, hit.y, '#f0ffff', 0.13, { w: hit.w, h: hit.h });
    }

    p.recoil = null;
    if (dx) this.startRecoil(p, -dx * distance);
    else p.vx = 0;
    p.glide = dx ? shrimp.glideSeconds : 0;
    p.trail = [this.trailSample(p)];
    p.downRecoil = dy === -1 ? distance : 0;
    p.vy = dy ? -dy * Math.sqrt(2 * GRAVITY * distance) : 0;
    // The upward component of a hard side kick makes successive wall kicks climb.
    if (dx && !dy && hard)
      p.vy = -Math.sqrt(
        2 * GRAVITY * shrimp.hardSideLiftTiles * (p.inflated ? shrimp.inflatedMultiplier : 1),
      );
    if (dx && p.cling && !hard) p.vy = -7;
    p.grounded = false;
    p.coyote = 0;
    p.jumpCut = false;
    p.skillFlight = true;
    p.cling = null;
    p.clingCooldown = octopus.shotReleaseCooldownSeconds;
    if (dy === 1) p.mirrorContact = false;
    return true;
  }

  trailSample(p) {
    return { x: p.x, y: p.y, w: p.w, h: p.h, facing: p.facing, puff: p.puff };
  }

  windAt(p) {
    let x = 0;
    let y = 0;
    const apply = (zone, wind, dir) => {
      if (wind.removed || wind.props.active === false || !overlaps(p, zone)) return;
      const direction = DIRECTIONS[dir] ?? DIRECTIONS.right;
      const strength = clamp(Number(wind.props.strength) || 0, 0, puffer.maxWindStrength);
      x += direction[0] * strength;
      y += direction[1] * strength;
    };
    for (const wind of this.winds) apply(wind, wind, wind.props.dir);
    for (const projection of this.mirrorWinds) apply(projection, projection.wind, projection.dir);
    return { x, y };
  }

  walk(p, dx, tentacle) {
    const direction = Math.sign(dx);
    if (direction === 0) return;
    const movement = this.sweep(p, 'x', dx);
    const hit = movement.hit;
    const canPush = !p.inflated && hit && BLOCK_TYPES.has(hit.type) && !hit.slide && !hit.remote;
    p.pushing = Boolean(canPush);
    if (canPush) {
      hit.x += this.sweep(hit, 'x', dx - movement.distance).distance;
    }
    const travel = this.move(p, 'x', dx);
    if (tentacle && !p.inflated && Math.abs(travel.distance) > EPSILON) {
      // Test the position before the walk, so retreating preserves the rope length.
      const previous = { ...p, x: p.x - travel.distance };
      const grab = this.sweep(previous, 'x', -direction * octopus.boxPullReach, p).hit;
      if (grab?.type === 'bone_box' && !grab.slide && !grab.remote) {
        const movement = this.sweep(grab, 'x', travel.distance).distance;
        grab.x += movement;
        p.pullBox = grab;
      }
    }
    if (travel.hit && Math.abs(travel.distance - dx) > EPSILON) p.vx = 0;
  }

  updatePlayer(input, jumpPressed) {
    const p = this.player;
    const horizontal = clamp(input.x ?? 0, -1, 1);
    const vertical = clamp(input.y ?? 0, -1, 1);
    const tentacle = this.abilities.octopus && input.tentacle;
    const wasGrounded = p.grounded;
    const wasMirrored = p.mirrorContact;
    const wasInflated = p.inflated;
    const wasClinging = p.cling;
    p.pullBox = null;
    p.pushing = false;
    const hat = Boolean(tentacle && !input.inflate);
    if (hat && !p.hatOn) {
      p.hatAt = this.time;
      this.sound('hat');
    }
    p.hatOn = hat;
    this.resizePlayer(this.abilities.puffer && input.inflate);
    p.puffVelocity =
      (p.puffVelocity + ((p.inflated ? puffer.size : 1) - p.puff) * 420 * STEP) *
      Math.exp(-(p.inflated ? 13 : 24) * STEP);
    p.puff += p.puffVelocity * STEP;
    if (p.inflated && !wasInflated) {
      this.effect('ring', centerX(p), centerY(p), '#a1ffe8', 0.28);
      this.effect('bubbles', centerX(p), centerY(p), '#b5ffeb', 0.32);
      p.inflatedAt = this.time;
      this.sound('puff');
    } else if (wasInflated && !p.inflated) this.sound('deflate');
    p.buffer = jumpPressed ? movement.jumpBufferSeconds : Math.max(0, p.buffer - STEP);
    p.coyote = p.grounded ? movement.coyoteSeconds : Math.max(0, p.coyote - STEP);
    p.clingCooldown = Math.max(0, p.clingCooldown - STEP);
    p.shotCooldown = Math.max(0, p.shotCooldown - STEP);

    p.cling =
      tentacle && !p.recoil && !p.downRecoil && p.clingCooldown <= EPSILON ? this.findWall() : null;
    if (p.cling && !wasClinging) this.sound('suction');
    if (p.cling?.axis === 'x') p.facing = p.cling.direction;
    const trigger = this.abilities.shrimp && this.fireBuffer > 0 && p.shotCooldown <= EPSILON;
    if (trigger) this.fireBuffer = 0;
    const fired = trigger && this.fire(this.queuedAim);
    if (fired && this.hitstop) return;
    if (trigger && !fired && p.cling) {
      if (p.cling.axis === 'x') this.startRecoil(p, -p.cling.direction * 0.4, 0.08);
      p.vy = p.cling.axis === 'x' ? -3 : 4;
      p.cling = null;
      p.clingCooldown = octopus.releaseCooldownSeconds;
    }
    if (fired) p.buffer = 0;
    if (p.buffer > 0 && (p.coyote > 0 || p.cling)) {
      if (p.cling?.axis === 'x') p.vx = -p.cling.direction * WALK_SPEED;
      const ceiling = p.cling?.axis === 'y';
      p.vy = (ceiling ? 1 : -1) * Math.sqrt(2 * GRAVITY * movement.jumpHeight);
      p.grounded = false;
      p.coyote = 0;
      p.buffer = 0;
      p.cling = null;
      p.clingCooldown = octopus.releaseCooldownSeconds;
      p.jumpCut = !ceiling;
      p.skillFlight = false;
      p.pose = { kind: 'vertical', until: this.time + 0.12 };
      this.sound('jump');
    }
    if (p.jumpCut && !input.jump && p.vy < 0) {
      p.vy *= movement.jumpCut;
      p.jumpCut = false;
    }

    if (p.cling) {
      p[p.cling.axis] += p.cling.distance;
      p.vx = 0;
      p.vy = 0;
      if (p.cling.axis === 'x') this.move(p, 'y', vertical * octopus.clingSpeed * STEP);
      else this.move(p, 'x', horizontal * octopus.clingSpeed * STEP);
      p.grounded = Boolean(this.sweep(p, 'y', 0.015).hit);
      if (p.grounded) p.airShot = true;
      p.mirrorContact = false;
      if ((p.cling.axis === 'x' ? vertical : horizontal) && this.time >= (p.nextClimb ?? 0)) {
        this.sound('climb');
        p.nextClimb = this.time + 0.32;
      }
      return;
    }

    const wind = p.inflated ? this.windAt(p) : { x: 0, y: 0 };
    if (horizontal && !fired) p.facing = horizontal;
    if (p.recoil) {
      const { distance, duration, elapsed } = p.recoil;
      const before = elapsed / duration;
      const after = Math.min(1, (elapsed + STEP) / duration);
      const travel = this.move(p, 'x', distance * (recoilProgress(after) - recoilProgress(before)));
      p.recoil.elapsed += STEP;
      p.vx = travel.hit ? 0 : (recoilSpeed(after) * distance) / duration;
      if (travel.hit || after === 1) p.recoil = null;
    } else {
      const target =
        horizontal * (p.inflated ? puffer.walkSpeed : WALK_SPEED) +
        wind.x * puffer.horizontalWindSpeed;
      p.vx = approach(p.vx, target, STEP * (wind.x || p.grounded ? 105 : 67));
      this.walk(p, p.vx * STEP, tentacle);
    }

    let gravity = p.inflated && p.vy >= 0 ? GRAVITY * puffer.fallGravityMultiplier : GRAVITY;
    if (!p.grounded && !p.skillFlight && Math.abs(p.vy) < movement.apexSpeed)
      gravity *= movement.apexGravityMultiplier;
    if (p.glide > 0) {
      const fraction = Math.min(1, p.glide / STEP);
      gravity *= 1 - fraction * (1 - shrimp.glideGravityMultiplier);
      p.glide = Math.max(0, p.glide - STEP);
    }
    const previous = p.vy;
    if (p.downRecoil > EPSILON) {
      p.vy = Math.max(0, p.vy - GRAVITY * STEP);
    } else if (wind.y) {
      p.vy = approach(
        p.vy,
        wind.y * puffer.verticalWindSpeed,
        STEP * puffer.verticalWindAcceleration,
      );
    } else {
      const limit = p.inflated ? FALL_SPEED * puffer.fallSpeedMultiplier : FALL_SPEED;
      if (p.vy > limit && p.inflated) {
        const excess = (p.vy - limit) * Math.exp(-38 * STEP);
        p.vy = limit + (excess < 0.12 ? 0 : excess);
      } else p.vy = Math.min(limit, p.vy + gravity * STEP);
    }
    let dy = (p.vy + previous) * 0.5 * STEP;
    if (p.downRecoil > EPSILON) {
      dy = p.vy <= EPSILON ? p.downRecoil : Math.min(dy, p.downRecoil);
      p.downRecoil = Math.max(0, p.downRecoil - dy);
    }
    const verticalTravel = this.move(p, 'y', dy);
    p.grounded = dy > 0 && Boolean(verticalTravel.hit);
    p.mirrorContact = p.grounded && Boolean(verticalTravel.hit.mirror);
    if (p.mirrorContact && (!wasMirrored || (Math.abs(p.vx) > 0.5 && this.time >= p.rippleAt))) {
      this.effect('ripple', centerX(p), bottom(p), '#adfff7', 0.38);
      p.rippleAt = this.time + 0.2;
    }
    if (verticalTravel.hit) {
      p.vy = 0;
      p.downRecoil = 0;
    }
    if (p.grounded) {
      if (horizontal && Math.abs(p.vx) > 0.4 && this.time >= (p.nextStep ?? 0)) {
        const floor = verticalTravel.hit;
        this.sound(
          p.pushing || p.pullBox ? 'push' : floor?.tile === 'S' ? 'stepFlesh' : 'stepBone',
        );
        p.nextStep = this.time + 0.31;
      }
      p.airShot = true;
      p.skillFlight = false;
      if (!wasGrounded && previous > 2.4) {
        p.pose = { kind: 'side', until: this.time + 0.12 };
        this.effect('dust', centerX(p), bottom(p), '#c9abbf', 0.21);
        p.landedAt = this.time;
        this.sound('land');
      }
    }
    if (p.trail.length) {
      if (p.skillFlight && (p.recoil || p.glide > 0 || this.time < (p.pose?.until ?? 0)))
        p.trail = [this.trailSample(p), ...p.trail].slice(0, 4);
      else p.trail.pop();
    }
    if (p.inflated && (wind.x || wind.y) && this.time >= (p.windTrailAt ?? 0)) {
      if (this.time >= (p.nextWind ?? 0)) {
        this.sound('wind');
        p.nextWind = this.time + 1.2;
      }
      const speed = Math.max(1, Math.hypot(p.vx, p.vy));
      this.effect(
        'stream',
        centerX(p) - (p.vx / speed) * 0.72,
        centerY(p) - (p.vy / speed) * 0.72,
        '#a0f5ef',
        0.27,
        { vx: p.vx / speed, vy: p.vy / speed },
      );
      p.windTrailAt = this.time + 0.045;
    }
  }

  crossRoomEdge() {
    const p = this.player;
    const from = this.room;
    const x = roomX(from) + centerX(p);
    const y = roomY(from) + centerY(p);
    if (containsCell(from, x, y)) return;
    const target = roomAt(this.rooms, x, y);
    if (!target) return;
    const state = this.stateFor(target);
    const dx = roomX(from) - roomX(target);
    const dy = roomY(from) - roomY(target);
    if (solidTile(state.terrain[Math.floor(centerY(p) + dy)]?.[Math.floor(centerX(p) + dx)]))
      return;
    const rebase = (point) => {
      point.x += dx;
      point.y += dy;
    };
    rebase(p);
    for (const point of p.trail) rebase(point);
    for (const effect of this.effects) {
      rebase(effect);
      if (effect.origin) rebase(effect.origin);
    }
    p.pullBox = null;
    this.enterRoom(target);
  }

  updateHazards() {
    const p = this.player;
    if (
      p.y > this.room.rows + 0.5 ||
      this.acids.some((acid) => overlaps(p, this.acidShape(acid))) ||
      this.hazards.some((hazard) =>
        hazard.type === 'spike'
          ? overlaps(p, spikeBounds(hazard))
          : teethGeometry(hazard, this.time).some((jaw) => overlaps(p, jaw)),
      )
    ) {
      this.deathFrames = 9;
      this.sound('death');
      return;
    }
    const exit = this.exits.find((entity) => overlaps(p, entity));
    if (!exit) this.exitLock = false;
    else if (!this.exitLock) {
      this.exitLock = true;
      this.sound('exit');
      this.transition = { room: exit.props.toRoom, spawnId: exit.props.toSpawnId };
    }
  }

  step(input = {}) {
    this.queuedJump ||= Boolean(input.jumpPressed);
    if (input.firePressed) {
      this.fireBuffer = shrimp.fireBufferSeconds;
      this.queuedAim =
        input.aim ??
        (input.y
          ? input.y < 0
            ? 'up'
            : 'down'
          : input.x
            ? input.x < 0
              ? 'left'
              : 'right'
            : this.player.facing < 0
              ? 'left'
              : 'right');
    }
    this.shake = Math.max(0, this.shake - STEP);
    for (const effect of this.effects) effect.age += STEP;
    this.effects = this.effects.filter((effect) => effect.age < effect.duration);
    if (this.hitstop > 0) {
      this.hitstop--;
      this.fireBuffer = Math.max(0, this.fireBuffer - STEP);
      return;
    }
    this.time += STEP;
    for (const jaw of this.hazards) {
      if (jaw.type !== 'teeth' || Math.abs(jaw.x - this.player.x) > 10) continue;
      const period = Math.max(0.25, jaw.props.period ?? 2.4);
      const cycle = Math.floor(this.time / period + (jaw.props.phase ?? 0));
      if (jaw.lastCycle !== undefined && cycle !== jaw.lastCycle) this.sound('snap');
      jaw.lastCycle = cycle;
    }
    if (this.tip && this.time >= this.tip.until) this.tip = null;
    this.updateBlocks();
    this.updateLiquids();
    if (this.deathFrames) {
      if (!--this.deathFrames) this.respawn();
    } else {
      this.updatePlayer(input, this.queuedJump);
      if (!this.hitstop) {
        this.crossRoomEdge();
        this.updatePlugs(this.abilities.octopus && input.tentacle);
        this.updateHazards();
      }
    }
    this.queuedJump = false;
    this.fireBuffer = Math.max(0, this.fireBuffer - STEP);
    this.updatePlates();
  }
}

const aimByKey = {
  KeyW: 'up',
  ArrowUp: 'up',
  KeyS: 'down',
  ArrowDown: 'down',
  KeyA: 'left',
  ArrowLeft: 'left',
  KeyD: 'right',
  ArrowRight: 'right',
};
const playKeys = new Set([...Object.keys(aimByKey), 'Space', 'KeyJ', 'KeyK', 'KeyL', 'KeyR']);

export class Play {
  constructor(app) {
    this.app = app;
    this.gamepad = new GamepadInput();
    this.active = false;
    this.abilities = Object.fromEntries(ABILITIES.map((key) => [key, true]));
    this.keys = new Set();
    this.pressed = new Set();
    this.lastFrame = null;
    this.accumulator = 0;
    window.addEventListener('keydown', (event) => this.keydown(event));
    window.addEventListener('keyup', (event) => this.keys.delete(event.code));
    window.addEventListener('blur', () => this.clearKeys());
    requestAnimationFrame((time) => this.frame(time));
  }

  clearKeys() {
    this.keys.clear();
    this.pressed.clear();
    this.shotAim = null;
    this.padInflated = false;
  }

  currentAim() {
    const aims = [...this.keys].reverse().map((code) => aimByKey[code]);
    return aims.find((aim) => aim === 'up' || aim === 'down') ?? aims.find(Boolean);
  }

  keydown(event) {
    if (event.metaKey || event.ctrlKey || event.altKey) return;
    const field = event.target.closest?.(
      'dialog, #syncDrawer, input, select, textarea, [contenteditable="true"]',
    );
    if (field) return;
    if (event.code === 'Tab' && !event.target.closest?.('.play-hud, #assetDrawer, #syncBtn')) {
      event.preventDefault();
      if (!event.repeat) {
        if (event.shiftKey && this.active) this.dropAtPointer();
        else this.toggle({ airDrop: event.shiftKey });
      }
      return;
    }
    if (!this.active || !playKeys.has(event.code)) return;
    this.app.sfx?.unlock();
    event.preventDefault();
    if (event.repeat || this.keys.has(event.code)) return;
    this.keys.add(event.code);
    this.pressed.add(event.code);
    if (event.code === 'KeyJ') this.shotAim = this.currentAim();
    if (event.code === 'KeyR') this.reset();
  }

  toggle({ airDrop = false } = {}) {
    if (!this.active && this.app.project?.campaign?.id === 'whale-requiem-full') {
      this.app.sfx?.unlock();
      this.app.openCampaign(true);
      return;
    }
    this.active = !this.active;
    this.clearKeys();
    this.app.editor?.cancelDrag();
    if (this.active) {
      this.app.sfx?.unlock();
      if (this.app.overview) this.app.setOverview(false);
      if (airDrop) this.dropAtPointer();
      else this.reset();
    }
    this.app.canvas.focus({ preventScroll: true });
    this.app.updateUI();
    if (this.app.atlasActive) this.app.fit();
    this.app.notify('mode', { mode: this.active ? 'play' : 'edit' });
  }

  dropAtPointer() {
    const { x, y, inside } = this.app.renderer.pointer;
    this.reset(null, inside ? { x: x / 16, y: y / 16 } : null);
  }

  reset(spawnId, drop) {
    this.padInflated = false;
    this.world = new PlayWorld(this.app.room, {
      abilities: this.abilities,
      project: this.app.project,
      spawnId,
      drop,
      sound: (name) => this.app.sfx?.play(name),
    });
    this.accumulator = 0;
    this.pressed.clear();
    this.app.ui?.updateHud();
  }

  frame(time) {
    const elapsed = this.lastFrame === null ? 0 : Math.min((time - this.lastFrame) / 1000, 0.1);
    this.lastFrame = time;
    if (this.active && this.world) {
      this.accumulator += elapsed;
      while (this.accumulator + EPSILON >= STEP) {
        this.accumulator -= STEP;
        const held = (...codes) => codes.some((code) => this.keys.has(code));
        const axis = (positive, negative) => Number(positive) - Number(negative);
        const pad = this.gamepad.read();
        if (pad.resetPressed) this.reset();
        if (pad.puffPressed) this.padInflated = !this.padInflated;
        this.world.step({
          x: axis(held('KeyD', 'ArrowRight'), held('KeyA', 'ArrowLeft')) || pad.x,
          y: axis(held('KeyS', 'ArrowDown'), held('KeyW', 'ArrowUp')) || pad.y,
          aim: pad.firePressed ? pad.aim : this.shotAim,
          jump: held('Space') || pad.jump,
          jumpPressed: this.pressed.has('Space') || pad.jumpPressed,
          firePressed: this.pressed.has('KeyJ') || pad.firePressed,
          inflate: held('KeyK') || this.padInflated,
          tentacle: held('KeyL') || pad.tentacle,
        });
        this.pressed.clear();
        const transition = this.world.transition;
        if (transition) {
          this.world.transition = null;
          this.app.setRoom(transition.room, transition.spawnId);
        } else if (this.world.room.id !== this.app.roomId && this.app.project) {
          this.app.setRoom(this.world.room.id, undefined, { seamless: true });
        }
      }
      this.app.ui?.updateHud();
    }
    requestAnimationFrame((next) => this.frame(next));
  }
}
