import { createEntity, dimensions, validateStructure } from './schema.js';

const ROOM_FORMAT = 'whaleforge-room';

export function buildRoomBundle(room) {
  return { format: ROOM_FORMAT, version: 1, room };
}

export { buildRoomBundle as roomFile };

export function validateRoomBundle(bundle, name) {
  if (bundle?.format !== ROOM_FORMAT || bundle.version !== 1) {
    throw Error(`${name} 不是 WhaleForge 单房文件`);
  }
  const { room } = bundle;
  const errors = validateStructure({
    format: 'whaleforge',
    version: 1,
    tileSize: 16,
    rooms: [room],
  });
  if (errors.length) throw Error(`${name}：${errors.join('；')}`);
  if (
    !room.id.trim() ||
    room.id.includes(':') ||
    typeof room.name !== 'string' ||
    !room.name.trim()
  )
    throw Error(`${name} 的房间 ID 或名称无效`);
  return room;
}

export function mergeRoomBundles(project, files) {
  const rooms = project.rooms.slice();
  const ids = new Set();
  for (const { name, data } of files) {
    const room = validateRoomBundle(data, name);
    if (ids.has(room.id)) throw Error(`选中的文件有重复房间 ID：${room.id}`);
    ids.add(room.id);
    const index = rooms.findIndex((existing) => existing.id === room.id);
    if (index < 0) rooms.push(room);
    else rooms[index] = room;
  }
  return { ...project, rooms };
}

export { mergeRoomBundles as mergeRoomFiles };

const solid = (cell) => /^[SHB]$/.test(cell);
const clamp = (n, low, high) => Math.min(high, Math.max(low, n));

function spawnCell(room, x, y) {
  let best;
  let score = Infinity;
  for (let row = 0; row < room.rows; row++) {
    for (let col = 0; col < room.cols; col++) {
      if (room.terrain[row][col] !== '.') continue;
      const supported = solid(room.terrain[row + 1]?.[col]) || room.terrain[row + 1]?.[col] === '-';
      const distance = Math.abs(col - x) + Math.abs(row - y);
      const candidate = distance + (supported ? 0 : room.cols + room.rows);
      if (candidate < score) {
        best = [col, row];
        score = candidate;
      }
    }
  }
  if (!best) throw Error('没有空地可放出生点');
  return best;
}

export const roomTemplates = {
  blank: { name: '空白房', icon: '□', size: [24, 15], min: [3, 3] },
  cliff: { name: '断崖教学', icon: '◩', size: [26, 15], min: [22, 13] },
  switches: { name: '延时双开关', icon: '⊞', size: [26, 15], min: [20, 10] },
  wind: { name: '顺逆风道', icon: '≋', size: [28, 15], min: [26, 13] },
  brain: { name: '大脑镜像', icon: '≍', size: [28, 15], min: [18, 13] },
};

export function createRoom(name, cols, rows, template = 'blank') {
  const { min } = roomTemplates[template];
  if (cols < min[0] || rows < min[1]) throw Error(`此模板至少需要 ${min[0]} × ${min[1]} 格`);
  const room = {
    id: `room_${crypto.randomUUID().slice(0, 8)}`,
    name,
    cols,
    rows,
    terrain: Array.from({ length: rows }, (_, y) =>
      y === 0 || y === rows - 1 ? 'S'.repeat(cols) : 'S' + '.'.repeat(cols - 2) + 'S',
    ),
    entities: [],
    decos: [],
  };
  const floor = rows - 3;
  const line = (x, y, width, tile = 'S') => {
    const row = room.terrain[y];
    room.terrain[y] = row.slice(0, x) + tile.repeat(width) + row.slice(x + width);
  };
  const add = (type, x, y, w, h, props) => {
    const entity = createEntity(type, x, y, room);
    room.entities.push({ ...entity, w, h, props: { ...entity.props, ...props } });
  };
  let spawn = spawnCell(room, 2, rows - 2);
  if (template === 'cliff') {
    for (let y = floor - 5; y <= rows - 2; y++) line(1, y, 9);
    for (let y = floor - 1; y <= rows - 2; y++) line(15, y, cols - 16);
    add('acid', 10, floor + 1, 5, 1, { risePerSalt: 0, channel: 'cliff' });
    spawn = [2, floor - 6];
  } else if (template === 'switches') {
    line(1, floor, cols - 2);
    line(14, floor - 5, 5);
    add('bone_box', 10, floor - 1, 1, 1);
    add('pressure_plate', 8, floor - 1, 1, 1);
    add('pressure_plate', 13, floor - 1, 1, 1);
    add('gate', 16, floor - 4, 1, 4);
    spawn = [4, floor - 1];
  } else if (template === 'wind') {
    line(1, floor, 6);
    line(12, floor, cols - 13);
    for (let y = floor - 7; y < floor; y++) line(23, y, cols - 24);
    add('wind', 5, floor - 5, 8, 5, { dir: 'right' });
    add('wind', 14, floor - 6, 5, 6, { dir: 'left' });
    add('wind', 20, floor - 9, 3, 9, { dir: 'up', active: false, channel: 'W1' });
    add('bone_plug', 20, floor - 1, 1, 1);
    add('acid', 7, floor, 5, 2, { risePerSalt: 0, channel: 'wind' });
    spawn = [2, floor - 1];
  } else if (template === 'brain') {
    const axis = Math.floor(rows / 2);
    const left = 5;
    const right = cols - 7;
    for (const y of [axis - 2, axis + 2]) {
      line(1, y, left - 1, 'H');
      line(right, y, cols - right - 1, 'H');
    }
    line(left, axis + 2, right - left, 'H');
    add('mirror_line', 1, axis, cols - 2, 1);
    spawn = [2, axis - 3];
  }
  room.entities.unshift(createEntity('spawn', ...spawn, room));
  return room;
}

export function resizeRoom(room, cols, rows) {
  const resized = { ...room, cols, rows };
  resized.terrain = Array.from({ length: rows }, (_, y) =>
    (room.terrain[y] || '').slice(0, cols).padEnd(cols, '.'),
  );
  resized.entities = room.entities.flatMap((entity) => {
    let { x, y } = entity;
    const [w, h] = dimensions(entity);
    if (entity.type === 'spawn' && (x < 0 || y < 0 || x + w > cols || y + h > rows)) {
      [x, y] = spawnCell(resized, clamp(x, 0, cols - 1), clamp(y, 0, rows - 1));
      return [{ ...entity, x, y, w: 1, h: 1 }];
    }
    const left = Math.max(0, x);
    const top = Math.max(0, y);
    const right = Math.min(cols, x + w);
    const bottom = Math.min(rows, y + h);
    if (right <= left || bottom <= top) return [];
    return [{ ...entity, x: left, y: top, w: right - left, h: bottom - top }];
  });
  resized.decos = room.decos.filter((item) => {
    const [w, h] = dimensions(item);
    return item.x >= 0 && item.y >= 0 && item.x + w <= cols && item.y + h <= rows;
  });
  return resized;
}

export function deleteRoom(project, id) {
  project.rooms = project.rooms.filter((room) => room.id !== id);
  for (const room of project.rooms) {
    for (const exit of room.entities) {
      if (exit.type === 'exit' && exit.props?.toRoom === id) {
        exit.props.toRoom = '';
        exit.props.toSpawnId = '';
      }
    }
  }
}
