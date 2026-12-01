import {
  dimensions,
  edgeLinks,
  exitDestination,
  roomBottom,
  roomRight,
  roomsOverlap,
} from './schema.js';
import { SIZE } from './autotile.js';

export function snapRoom(room, others, x, y, zoom) {
  const candidate = { ...room, worldX: Math.round(x), worldY: Math.round(y) };
  const threshold = Math.min(1.5, 9 / (SIZE * zoom));
  const options = [];
  for (const other of others) {
    if (candidate.worldY < roomBottom(other) && roomBottom(candidate) > other.worldY) {
      for (const edge of [other.worldX - room.cols, roomRight(other)]) {
        options.push({ axis: 'worldX', edge, distance: Math.abs(edge - x) });
      }
    }
    if (candidate.worldX < roomRight(other) && roomRight(candidate) > other.worldX) {
      for (const edge of [other.worldY - room.rows, roomBottom(other)]) {
        options.push({ axis: 'worldY', edge, distance: Math.abs(edge - y) });
      }
    }
  }
  options.sort((a, b) => a.distance - b.distance);
  const snap = options.find(
    ({ axis, edge, distance }) =>
      distance <= threshold &&
      !others.some((other) => roomsOverlap({ ...candidate, [axis]: edge }, other)),
  );
  if (snap) candidate[snap.axis] = snap.edge;
  return candidate;
}

function strokeEdge(c, { axis, coordinate, start, end }) {
  const edge = coordinate * SIZE;
  c.beginPath();
  c.moveTo(axis === 'x' ? edge : start * SIZE, axis === 'y' ? edge : start * SIZE);
  c.lineTo(axis === 'x' ? edge : end * SIZE, axis === 'y' ? edge : end * SIZE);
  c.stroke();
}

export function drawSeams(c, seams, zoom, color) {
  c.save();
  c.strokeStyle = color;
  c.lineWidth = 2.5 / zoom;
  c.lineCap = 'round';
  for (const seam of seams) strokeEdge(c, seam);
  c.restore();
}

function entityCenter(room, entity) {
  const [w, h] = dimensions(entity);
  return [(room.worldX + entity.x + w / 2) * SIZE, (room.worldY + entity.y + h / 2) * SIZE];
}

export function drawWorldLinks(c, rooms, zoom) {
  drawSeams(c, edgeLinks(rooms), zoom, '#5ff2ad');
  c.save();
  c.lineWidth = 1.5 / zoom;
  for (const room of rooms) {
    for (const exit of room.entities) {
      if (exit.type !== 'exit') continue;
      const target = rooms.find(({ id }) => id === exit.props?.toRoom);
      const spawn = exitDestination(exit, rooms);
      const [x, y] = entityCenter(room, exit);
      const [endX, endY] = spawn ? entityCenter(target, spawn) : [x + 26 / zoom, y - 12 / zoom];
      const bend = Math.min(64 / zoom, Math.hypot(endX - x, endY - y) / 2);
      const controlX = (x + endX) / 2 + bend;
      const controlY = (y + endY) / 2 - bend;
      const color = spawn ? '#bfb2ff' : '#ffad71';
      c.strokeStyle = color;
      c.fillStyle = color;
      c.setLineDash([5 / zoom, 4 / zoom]);
      c.beginPath();
      c.moveTo(x, y);
      c.quadraticCurveTo(controlX, controlY, endX, endY);
      c.stroke();
      const angle = Math.atan2(endY - controlY, endX - controlX);
      c.beginPath();
      c.moveTo(endX, endY);
      for (const offset of [-0.5, 0.5]) {
        c.lineTo(
          endX - (Math.cos(angle + offset) * 8) / zoom,
          endY - (Math.sin(angle + offset) * 8) / zoom,
        );
      }
      c.closePath();
      c.fill();
    }
  }
  c.restore();
}
