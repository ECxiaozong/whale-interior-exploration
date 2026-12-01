// Exposed faces carry the material cue. Interior grain is continuous across tile
// boundaries, including newly exposed faces after a brittle wall breaks.
const tissue = [
  ['#38223a', '#563146', '#8b4e61', '#c9888a'],
  ['#37252e', '#52313a', '#89524e', '#c99073'],
  ['#172e36', '#27494b', '#46716a', '#89a897'],
  ['#3d202e', '#633044', '#984558', '#d18b91'],
  ['#322a3d', '#514153', '#806471', '#c8a498'],
  ['#211d35', '#392c45', '#604057', '#9e7184'],
];
const bone = ['#37343e', '#534c51', '#827368', '#cfb99a'];
const noise = (x, y) => Math.abs(Math.sin(x * 31.16 + y * 17.85) * 43917) % 1;
const fill = (c, color, x, y, w, h) => {
  c.fillStyle = color;
  c.fillRect(x, y, w, h);
};
export function organTile(c, terrain, x, y, act, images) {
  const char = terrain[y][x],
    px = x * 16,
    py = y * 16;
  if (char === '.') return;
  const hard = char === 'H' || char === '-',
    skin = hard ? bone : tissue[act - 1];
  const [dark, mid, light, edge] = skin;
  const solid = (x, y) => 'HSB'.includes(terrain[y]?.[x] ?? '!');
  if (char === '-') {
    fill(c, '#473947', px, py + 1, 16, 4);
    fill(c, '#c8bba0', px, py, 16, 2);
    fill(c, '#847666', px + 2, py + 2, 9, 2);
    fill(c, '#6e535b', px + 9, py + 4, 6, 2);
    if (terrain[y][x - 1] !== '-') fill(c, '#e5d3aa', px, py, 3, 3);
    return;
  }
  fill(c, dark, px, py, 16, 16);
  const texture =
    images[
      act === 6
        ? 'tissue-marrow'
        : hard
          ? 'tissue-ivory'
          : act === 3
            ? 'tissue-fascia'
            : 'tissue-muscle'
    ];
  c.globalAlpha = hard ? 0.55 : 0.62;
  c.drawImage(texture, px % 128, py % 128, 16, 16, px, py, 16, 16);
  c.globalAlpha = 1;
  const n = noise(x, y);
  for (let i = 0; i < 1; i++) {
    const h = (i * 4 + Math.round(2 * Math.sin((px + i * 9) * 0.045 + y))) % 16;
    fill(
      c,
      mid,
      px + Math.floor(noise(x + i, y) * 7),
      py + h,
      4 + Math.floor(n * 5),
      1,
    );
  }
  if (n > 0.72) {
    fill(c, mid, px + 7, py + 6, 3, 2);
    fill(c, light, px + 8, py + 6, 1, 1);
  }
  if (!solid(x, y - 1)) {
    for (let j = 0; j < 16; j += 2) {
      const fold = hard
        ? 2 + Math.round(2 * Math.abs(Math.sin((px + j) * 0.17)))
        : 3 + Math.round(2.5 * Math.sin((px + j) * 0.094));
      fill(c, mid, px + j, py, 2, fold + 4);
      fill(c, light, px + j, py, 2, fold);
      fill(c, edge, px + j, py, 2, 1);
      if (hard && (px + j) % 10 === 0) fill(c, dark, px + j, py + 2, 1, 4);
    }
  }
  if (!solid(x - 1, y)) {
    fill(c, light, px, py, 2, 16);
    fill(c, mid, px + 2, py + 3, 2, 11);
  }
  if (!solid(x + 1, y)) {
    fill(c, mid, px + 13, py, 3, 16);
    fill(c, light, px + 15, py + 2, 1, 12);
  }
  if (!solid(x, y + 1)) {
    fill(c, mid, px, py + 13, 16, 3);
    fill(c, light, px + 3, py + 15, 9, 1);
  }
  if (char === 'B') {
    c.strokeStyle = '#f1ca93';
    c.lineWidth = 1;
    c.beginPath();
    c.moveTo(px + 6, py);
    c.lineTo(px + 9, py + 5);
    c.lineTo(px + 5, py + 8);
    c.lineTo(px + 9, py + 13);
    c.lineTo(px + 7, py + 16);
    c.stroke();
  }
}
