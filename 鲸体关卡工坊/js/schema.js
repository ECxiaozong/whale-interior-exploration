import { CAMPAIGN_TYPES } from './campaign-schema.js';
export const TERRAIN = { '.': '空地', S: '软肉壁', H: '硬骨壁', '-': '单向台', B: '脆岩' };
export const TYPES = {
  ...CAMPAIGN_TYPES,
  spawn: ['出生点', 1, 1, {}],
  exit: ['出口', 1, 2, { toRoom: '', toSpawnId: '', label: '' }],
  checkpoint: ['存档点', 1, 2, { state: 'benign' }],
  spike: ['尖刺', 1, 1, { dir: 'up' }],
  acid: ['消化液', 4, 2, { risePerSalt: 2, channel: 'A1' }],
  wind: ['风道', 4, 3, { dir: 'right', strength: 1, active: true, channel: '' }],
  bone_box: ['硬骨箱', 1, 1, {}],
  salt_block: ['可溶盐块', 1, 1, { channel: '' }],
  float_platform: ['漂浮板', 3, 1, { channel: 'A1' }],
  pressure_plate: ['延时压板', 1, 1, { channel: 'G1', delay: 1.5 }],
  gate: ['机关门', 1, 3, { channel: 'G1', requireCount: 2 }],
  bone_plug: ['骨刺栓', 1, 2, { channel: 'W1' }],
  candle: ['祭坛蜡烛', 1, 1, { lit: false }],
  teeth: ['合闭牙齿', 2, 2, { period: 2.4, phase: 0 }],
  mirror_line: ['镜像轴', 1, 1, {}],
};
export const DECOS = {
  bg_eye: '背景巨眼',
  deco_torch: '火把',
  deco_candle: '蜡烛',
  deco_mushroom: '蘑菇',
  deco_vine: '藤蔓',
  deco_lamp: '吊灯',
  deco_bone: '骨骼',
};
export const clone = (x) => structuredClone(x);
export const solidTile = (tile) => tile === 'S' || tile === 'H' || tile === 'B';
export const roomX = (room) => room.worldX ?? 0;
export const roomY = (room) => room.worldY ?? 0;
export const roomRight = (room) => roomX(room) + room.cols;
export const roomBottom = (room) => roomY(room) + room.rows;

export function containsCell(room, x, y) {
  return x >= roomX(room) && x < roomRight(room) && y >= roomY(room) && y < roomBottom(room);
}

export function roomAt(rooms, x, y) {
  return rooms.find((room) => containsCell(room, x, y));
}

export function roomsOverlap(a, b) {
  return (
    roomX(a) < roomRight(b) &&
    roomRight(a) > roomX(b) &&
    roomY(a) < roomBottom(b) &&
    roomBottom(a) > roomY(b)
  );
}

export function layoutRooms(rooms) {
  const positioned = rooms.filter(
    (room) => Number.isInteger(room.worldX) && Number.isInteger(room.worldY),
  );
  if (positioned.length === rooms.length) return rooms;
  const columnWidth = Math.max(...rooms.map((room) => room.cols)) + 2;
  const rowHeight = Math.max(...rooms.map((room) => room.rows)) + 2;
  return rooms.map((room) => {
    if (Number.isInteger(room.worldX) && Number.isInteger(room.worldY)) return room;
    const legacy = room.overview;
    const right = positioned.length ? Math.max(...positioned.map(roomRight)) : 0;
    const placed = {
      ...room,
      // Legacy overview positions measured thumbnail cards spaced 328 × 242 pixels apart.
      worldX:
        room.worldX ??
        (Number.isFinite(legacy?.x) ? Math.round((legacy.x * columnWidth) / 328) : right),
      worldY:
        room.worldY ?? (Number.isFinite(legacy?.y) ? Math.round((legacy.y * rowHeight) / 242) : 0),
    };
    while (positioned.some((other) => roomsOverlap(placed, other))) {
      placed.worldX = Math.max(
        ...positioned.filter((other) => roomsOverlap(placed, other)).map(roomRight),
      );
    }
    positioned.push(placed);
    return placed;
  });
}

export function withWorldLayout(project) {
  const rooms = layoutRooms(project.rooms);
  return rooms === project.rooms ? project : { ...project, rooms };
}

// A seam lies on one axis. The perpendicular coordinate runs from start to end (exclusive).
export function sharedEdges(a, b) {
  const edges = [];
  const add = (axis, coordinate, start, end, from, to) => {
    if (end > start) edges.push({ from: from.id, to: to.id, axis, coordinate, start, end });
  };
  const top = Math.max(roomY(a), roomY(b));
  const bottom = Math.min(roomBottom(a), roomBottom(b));
  const left = Math.max(roomX(a), roomX(b));
  const right = Math.min(roomRight(a), roomRight(b));
  if (roomRight(a) === roomX(b)) add('x', roomX(b), top, bottom, a, b);
  if (roomRight(b) === roomX(a)) add('x', roomX(a), top, bottom, b, a);
  if (roomBottom(a) === roomY(b)) add('y', roomY(b), left, right, a, b);
  if (roomBottom(b) === roomY(a)) add('y', roomY(a), left, right, b, a);
  return edges;
}

export function worldTile(rooms, x, y, terrainFor = (room) => room.terrain) {
  const room = roomAt(rooms, x, y);
  return room && terrainFor(room)[y - roomY(room)]?.[x - roomX(room)];
}

export function edgeLinks(rooms) {
  const links = [];
  for (const [index, a] of rooms.entries()) {
    for (const b of rooms.slice(index + 1)) {
      for (const edge of sharedEdges(a, b)) {
        const { axis, coordinate, start, end, from } = edge;
        const first = from === a.id ? a : b;
        const second = first === a ? b : a;
        const open = (offset) => {
          const x = axis === 'x' ? coordinate : offset;
          const y = axis === 'y' ? coordinate : offset;
          const nearX = x - Number(axis === 'x');
          const nearY = y - Number(axis === 'y');
          return (
            first.terrain[nearY - roomY(first)][nearX - roomX(first)] === '.' &&
            second.terrain[y - roomY(second)][x - roomX(second)] === '.'
          );
        };
        let firstOpen = start;
        for (let cell = start; cell <= end; cell++) {
          if (cell < end && open(cell)) continue;
          if (cell > firstOpen) links.push({ ...edge, start: firstOpen, end: cell });
          firstOpen = cell + 1;
        }
      }
    }
  }
  return links;
}

export function createEntity(type, x, y, room) {
  const [, w, h, props] = TYPES[type];
  return {
    id: `${type}_${crypto.randomUUID().slice(0, 8)}`,
    type,
    x,
    y,
    w: type === 'mirror_line' ? room.cols - x : w,
    h,
    props: clone(props),
  };
}
export function createDeco(type, x, y) {
  return {
    id: `${type}_${crypto.randomUUID().slice(0, 8)}`,
    type,
    x,
    y,
    scale: type === 'bg_eye' ? 2 : 1,
    layer: 'bg',
  };
}
export function dimensions(item) {
  const type = TYPES[item.type];
  if (type) return [item.w ?? type[1], item.h ?? type[2]];
  const scale = item.scale ?? 1;
  const hanging = item.auto && ['deco_lamp', 'deco_vine'].includes(item.type);
  return [scale, hanging ? scale * 2 : scale];
}

export function validateStructure(p) {
  let errors = [];
  if (
    p?.format !== 'whaleforge' ||
    p.version !== 1 ||
    p.tileSize !== 16 ||
    !Array.isArray(p.rooms) ||
    !p.rooms.length
  )
    return ['工程格式无效'];
  let ids = new Set();
  for (const r of p.rooms) {
    if (!r || typeof r.id !== 'string') {
      errors.push('房间 ID 无效');
      continue;
    }
    if (ids.has(r.id)) errors.push(`房间 ID 重复：${r.id}`);
    ids.add(r.id);
    if (['worldX', 'worldY'].some((key) => Object.hasOwn(r, key) && !Number.isInteger(r[key])))
      errors.push(`${r.name} 的世界坐标须为整数格`);
    if (
      !Number.isInteger(r.cols) ||
      !Number.isInteger(r.rows) ||
      r.cols < 1 ||
      r.rows < 1 ||
      !Array.isArray(r.terrain) ||
      r.terrain.length !== r.rows ||
      r.terrain.some((x) => typeof x !== 'string' || x.length !== r.cols || /[^.SHB-]/.test(x))
    )
      errors.push(`${r.name} 的地形网格无效`);
    if (!Array.isArray(r.entities) || !Array.isArray(r.decos)) {
      errors.push(`${r.name} 缺少实体或装饰`);
      continue;
    }
    const itemIds = new Set();
    for (const [items, types] of [
      [r.entities, TYPES],
      [r.decos, DECOS],
    ]) {
      for (const item of items) {
        if (!item || typeof item.id !== 'string' || !Object.hasOwn(types, item.type)) {
          errors.push(`${r.name} 含无效的实体或装饰`);
          continue;
        }
        if (itemIds.has(item.id)) errors.push(`${r.name} 的对象 ID 重复：${item.id}`);
        itemIds.add(item.id);
        if (
          ![item.x, item.y].every(Number.isFinite) ||
          !dimensions(item).every((value) => Number.isFinite(value) && value > 0)
        ) {
          errors.push(`${r.name} 的 ${item.id} 坐标或尺寸无效`);
        }
      }
    }
  }
  return errors;
}

export function exitDestination(exit, rooms) {
  const room = rooms.find((candidate) => candidate.id === exit.props?.toRoom);
  return room?.entities.find(
    (spawn) => spawn.type === 'spawn' && spawn.id === exit.props?.toSpawnId,
  );
}

export function validateRoom(r, rooms) {
  const errors = [];
  const within = (item) => {
    const [w, h] = dimensions(item);
    return item.x >= 0 && item.y >= 0 && item.x + w <= r.cols && item.y + h <= r.rows;
  };
  if (!r.entities.some((e) => e.type === 'spawn')) errors.push(`${r.name} 缺少出生点`);
  for (const item of [...r.entities, ...r.decos]) {
    if (!within(item)) errors.push(`${r.name} 的 ${item.id} 超出房间`);
  }
  for (const e of r.entities) {
    if (e.type === 'spawn' && within(e)) {
      const [w, h] = dimensions(e);
      for (let y = Math.floor(e.y); y < Math.ceil(e.y + h); y++) {
        if (/[SHB]/.test(r.terrain[y].slice(Math.floor(e.x), Math.ceil(e.x + w)))) {
          errors.push(`${r.name} 的出生点被墙占用`);
          break;
        }
      }
    }
    if (e.type === 'exit' && !exitDestination(e, rooms))
      errors.push(`${r.name} 的出口 ${e.id} 未连接到有效出生点`);
    const peer = { gate: 'pressure_plate', bone_plug: 'wind', salt_block: 'acid' }[e.type];
    if (!peer) continue;
    const channelOf = (entity) => entity.props?.channel ?? TYPES[entity.type][3].channel ?? '';
    let channel = channelOf(e);
    const actuators = ['pressure_plate', 'acid', 'vent', 'lever', 'valve', 'trapdoor', 'heavy_anchor', 'candle'];
    const peers = r.entities.filter((entity) => e.type === 'gate' && r.act ? actuators.includes(entity.type) : entity.type === peer);
    const channels = new Set(peers.map(channelOf));
    if (!channel && e.type === 'salt_block' && channels.size === 1) [channel] = channels;
    const count = e.props?.requireCount ?? TYPES[e.type][3].requireCount ?? 1;
    if (!channel || peers.filter((item) => channelOf(item) === channel).length < count)
      errors.push(`${r.name} 的 ${TYPES[e.type][0]}缺少同频道${TYPES[peer][0]}`);
  }
  return errors;
}

export function validate(p) {
  const errors = validateStructure(p);
  return errors.length ? errors : p.rooms.flatMap((room) => validateRoom(room, p.rooms));
}
export class History {
  constructor(limit = 100) {
    this.undoStack = [];
    this.redoStack = [];
    this.limit = limit;
  }
  push(p) {
    this.undoStack.push(JSON.stringify(p));
    if (this.undoStack.length > this.limit) this.undoStack.shift();
    this.redoStack = [];
  }
  undo(p) {
    if (!this.undoStack.length) return null;
    this.redoStack.push(JSON.stringify(p));
    return JSON.parse(this.undoStack.pop());
  }
  redo(p) {
    if (!this.redoStack.length) return null;
    this.undoStack.push(JSON.stringify(p));
    return JSON.parse(this.redoStack.pop());
  }
}
