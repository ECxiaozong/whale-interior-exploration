import { edgeLinks, layoutRooms, TYPES, worldTile } from './schema.js';
import { atlasChip, ATLAS_COLS, SIZE, slots } from './autotile.js';
import physics from './physics.js';

export function worldData(project) {
  const rooms = layoutRooms(project.rooms);
  return {
    format: 'whaleforge-godot',
    version: 1,
    name: project.name ?? '',
    tileSize: SIZE,
    atlasColumns: ATLAS_COLS,
    terrainSlots: slots,
    physics,
    edgeLinks: edgeLinks(rooms),
    rooms: rooms.map((room) => ({
      ...room,
      worldPixelX: room.worldX * SIZE,
      worldPixelY: room.worldY * SIZE,
      tileSize: SIZE,
      atlasColumns: ATLAS_COLS,
      autotile_ids: room.terrain.map((row, y) =>
        Array.from(row, (char, x) =>
          char === '.'
            ? -1
            : atlasChip(
                room.terrain,
                x,
                y,
                char,
                (col, row) =>
                  room.terrain[row]?.[col] ??
                  worldTile(rooms, room.worldX + col, room.worldY + row),
              ),
        ),
      ),
      entities: room.entities.map((entity) => {
        const [, width, height, defaults] = TYPES[entity.type];
        const { x, y, w = width, h = height } = entity;
        const grid = { x, y, w, h };
        const pixel = Object.fromEntries(Object.entries(grid).map(([key, n]) => [key, n * SIZE]));
        return { ...entity, ...grid, props: { ...defaults, ...entity.props }, grid, pixel };
      }),
    })),
  };
}

// Two small, uncompressed ZIP entries let a single click download both files.
function zip(files) {
  const encode = new TextEncoder();
  const parts = [];
  const directory = [];
  let offset = 0;
  let directorySize = 0;
  for (const [path, content] of Object.entries(files)) {
    const name = encode.encode(path);
    const data = encode.encode(content);
    let checksum = 0xffffffff;
    for (const byte of data) {
      checksum ^= byte;
      for (let bit = 0; bit < 8; bit++)
        checksum = (checksum >>> 1) ^ (checksum & 1 ? 0xedb88320 : 0);
    }
    checksum = (checksum ^ 0xffffffff) >>> 0;

    const header = new DataView(new ArrayBuffer(30));
    header.setUint32(0, 0x04034b50, true);
    header.setUint16(4, 20, true);
    header.setUint16(12, 33, true); // DOS date: 1980-01-01
    header.setUint32(14, checksum, true);
    header.setUint32(18, data.length, true);
    header.setUint32(22, data.length, true);
    header.setUint16(26, name.length, true);
    const record = new DataView(new ArrayBuffer(46));
    record.setUint32(0, 0x02014b50, true);
    record.setUint16(4, 20, true);
    new Uint8Array(record.buffer, 6, 26).set(new Uint8Array(header.buffer, 4, 26));
    record.setUint32(42, offset, true);
    parts.push(header, name, data);
    directory.push(record, name);
    offset += header.byteLength + name.length + data.length;
    directorySize += record.byteLength + name.length;
  }
  const end = new DataView(new ArrayBuffer(22));
  end.setUint32(0, 0x06054b50, true);
  end.setUint16(8, directory.length / 2, true);
  end.setUint16(10, directory.length / 2, true);
  end.setUint32(12, directorySize, true);
  end.setUint32(16, offset, true);
  return new Blob([...parts, ...directory, end], { type: 'application/zip' });
}

export async function exportGodot(project) {
  const response = await fetch('tools/WhaleLevelLoader.gd');
  if (!response.ok) throw Error('无法读取 Godot 加载脚本');
  return zip({
    'whale_world.godot.json': JSON.stringify(worldData(project), null, 2) + '\n',
    'WhaleLevelLoader.gd': await response.text(),
  });
}
