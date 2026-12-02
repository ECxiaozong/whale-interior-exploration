export const ATLAS_COLS = 39;
export const SIZE = 16;
export const slots = { S: 'soft_wall', H: 'hard_wall', '-': 'oneway', B: 'breakable' };

const localTile = (terrain) => (x, y) => terrain[y]?.[x];

function wallVariant(tileAt, x, y) {
  const solid = (dx, dy) => /^[SHB]$/.test(tileAt(x + dx, y + dy));
  const left = solid(-1, 0);
  const right = solid(1, 0);
  const top = solid(0, -1);
  const bottom = solid(0, 1);

  if (right && !left && top && bottom) return 'left';
  if (!right && left && top && bottom) return 'right';
  if (right && left && !top && bottom) return 'top';
  if (right && left && top && !bottom) return 'bottom';
  if (right && !left && !top && bottom) return 'tl';
  if (!right && left && !top && bottom) return 'tr';
  if (right && !left && top && !bottom) return 'bl';
  if (!right && left && top && !bottom) return 'br';
  if (left && right && top && bottom) {
    const missing = [
      [-1, -1, 'inBR'],
      [1, -1, 'inBL'],
      [-1, 1, 'inTR'],
      [1, 1, 'inTL'],
    ].filter(([dx, dy]) => !solid(dx, dy));
    if (missing.length === 0) return 'inside';
    if (missing.length === 1) return missing[0][2];
  }
  return 'single';
}

const wallOffsets = {
  tl: 0,
  top: 1,
  tr: 2,
  left: 39,
  single: 1,
  right: 41,
  bl: 78,
  bottom: 79,
  br: 80,
  inTL: 117,
  inTR: 118,
  inBL: 156,
  inBR: 157,
};
const replacementChips = {
  tl: 0,
  top: 1,
  tr: 2,
  left: 3,
  inside: 4,
  single: 1,
  right: 5,
  bl: 6,
  bottom: 7,
  br: 8,
  inTL: 4,
  inTR: 4,
  inBL: 4,
  inBR: 4,
};

export function atlasChip(terrain, x, y, char, tileAt = localTile(terrain)) {
  const area = char === 'H' ? 3 : 1;
  const offset = (area - 1) * 3;
  if (char === '-') {
    const left = tileAt(x - 1, y) === '-';
    const right = tileAt(x + 1, y) === '-';
    const part = left && !right ? 2 : right && !left ? 0 : 1;
    return 8 * ATLAS_COLS + offset + part;
  }
  const variant = wallVariant(tileAt, x, y);
  return variant === 'inside' ? 1 : ATLAS_COLS + offset + wallOffsets[variant];
}

function drawChip(ctx, image, columns, chip, x, y) {
  ctx.drawImage(
    image,
    (chip % columns) * SIZE,
    Math.floor(chip / columns) * SIZE,
    SIZE,
    SIZE,
    x,
    y,
    SIZE,
    SIZE,
  );
}

export function drawTile(
  ctx,
  pack,
  room,
  x,
  y,
  char,
  whitebox = false,
  tileAt = localTile(room.terrain),
) {
  const slot = slots[char];
  if (!slot) return;
  const img = pack.images[slot];
  const px = x * SIZE;
  const py = y * SIZE;
  if (whitebox) {
    ctx.fillStyle = { S: '#a664ad', H: '#83dfea', '-': '#ffd57b', B: '#f68b75' }[char];
    ctx.fillRect(px, py, SIZE, char === '-' ? 4 : SIZE);
    return;
  }
  if (img) {
    if ((char === 'S' || char === 'H') && img.width === 48 && img.height === 48) {
      drawChip(ctx, img, 3, replacementChips[wallVariant(tileAt, x, y)], px, py);
    } else {
      ctx.drawImage(img, px, py, SIZE, SIZE);
    }
    return;
  }
  const above = tileAt(x, y - 1);
  if (pack.images.atlas && char !== 'B') {
    drawChip(
      ctx,
      pack.images.atlas,
      ATLAS_COLS,
      atlasChip(room.terrain, x, y, char, tileAt),
      px,
      py,
    );
    if (char === 'H' || char === 'S') {
      ctx.fillStyle = char === 'H' ? 'rgba(105, 226, 234, .23)' : 'rgba(64, 22, 79, .34)';
      ctx.fillRect(px, py, SIZE, SIZE);
    }
  } else {
    ctx.fillStyle = { S: '#715177', H: '#6eabb3', '-': '#d3ad74', B: '#d6846e' }[char];
    ctx.fillRect(px, py, SIZE, char === '-' ? 4 : SIZE);
  }
  if (char === 'H' && above !== 'H') {
    ctx.fillStyle = '#baffff';
    ctx.fillRect(px, py, SIZE, 2);
  }
}
