// Logical-pixel, 64-frame scenery. The composited edges are clipped by the actual
// foreground walls. Only the lower ends of the baleen bend with the current.
const fs = require("node:fs");
const path = require("node:path");
const { bake } = require("../胃潮样房/源码/export.cjs");
const { sin, cos, round, abs, max, min, floor, sqrt, PI } = Math;
const colors = (s) => s.split(" ").map((c) => parseInt(c + "ff", 16));
const water = colors(
  "071535 091f46 0b2e55 0d4064 105573 126981 147f8c 219699 37aaa1 55beb0 7ad5b9 a0e2c3 cbf2d4",
);
const horn = colors("070e25 0b1832 112948 16425e 20607a 397f8e 6caba7 c6d7b2");

const rooms = {
  A1_01: ["初潮鲸须", [[273, 138, 142, 91, "ray"]]],
  A1_02: [
    "双汐梳窗",
    [
      [261, 121, 72, 86, "comb"],
      [688, 131, 137, 101, "shoal"],
    ],
  ],
  A1_06: ["沉蓝归汐", [[309, 126, 98, 90, "deep"]]],
};
function render(doc, t, room) {
  const width = doc.width * 16,
    layer = new Uint32Array(width * doc.height * 16);
  let seed = 1494;
  function rand(n) {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
    return floor((seed / 4294967296) * n);
  }
  for (const [cx, cy, rx, ry, kind] of rooms[room][1]) {
    const deep = kind === "deep",
      vista = kind === "ray",
      comb = kind === "comb";
    const bounds = [];
    for (let x = -rx; x <= rx; x++) {
      const u = x / rx,
        rise = sqrt(max(0, 1 - u * u)),
        edge = rise * ry;
      const top = round(-max(edge, ry * 0.74) + 3 * sin(x * 0.081) + 2 * sin(x * 0.19) + u * 7);
      const bottom = round(max(edge, ry * 0.89) - abs(6 * sin(0.043 * x)) + 3 * sin(x * 0.13) - u * 6);
      bounds.push([top, bottom]);
    }
    function px(x, y, c) {
      x = round(x);
      y = round(y);
      if (abs(x) > rx) return;
      const [a, b] = bounds[x + rx];
      if (y >= a && y <= b) layer[(cy + y) * width + cx + x] = c;
    }
    function stroke(x, y, X, Y, c) {
      const n = max(1, round(max(abs(X - x), abs(Y - y))));
      for (let i = 0; i <= n; i++) px(x + ((X - x) * i) / n, y + ((Y - y) * i) / n, c);
    }
    // Far water. Shafts converge on a narrow, flickering opening in the surface.
    for (let x = -rx; x <= rx; x++) {
      const [top, bot] = bounds[x + rx];
      for (let y = top; y <= bot; y++) {
        const h = (y + ry) / (2 * ry),
          u = x / rx,
          k = (x + (y + ry) * 0.43 - 25) / (1 + h);
        const broad = cos(k * 0.119 + sin(t) * 0.32),
          fine = sin(k * 0.33 + cos(t) * 0.48);
        const beam = (broad > 0.48 ? 1.0 : 0) + (fine > 0.69 ? 0.55 : 0) + (abs(k + 3) < 5 ? 1.3 : 0);
        const rim = min(y - top, bot - y);
        let v = 9.6 - 8 * h - abs(u + 0.05) * 4 + beam * (1.5 - h) - max(0, 8 - rim) * 0.3;
        if (deep) v = v * 0.6 + max(0, 1 - abs(k + 13) * 0.044) * 1.7;
        if (!vista) v *= comb ? 0.66 : 0.8;
        if (h < 0.31 && sin(y * 2.2 + sin(x * 0.12 + t) * 1.3) > 0.42) v += (0.31 - h) * 8;
        px(x, y, water[min(12, max(0, floor(v)))]);
      }
    }
    for (let i = 0; i < 88; i++) {
      const x = rand(rx * 2) - rx,
        y = rand(ry * 2) - ry;
      const j = rand(7);
      if (j < 2) px(x + 2 * cos(t + i), y + 2 * sin(t + i), water[(deep ? 3 : 5) + j]);
      else if (y < -ry * 0.49 && !deep)
        stroke(x + 4 * sin(t + i), y, x + rand(12) + 5 + 4 * sin(t + i), y, water[8 + rand(5)]);
    }
    // The far lip has submerged shelves and small colonies of waving kelp.
    for (let d = 0; d < 3; d++) {
      let scallop = 0;
      for (let x = -rx; x <= rx; x++) {
        const [, b] = bounds[x + rx],
          u = x / rx;
        if (!(x % 4)) scallop = rand(3);
        const ridge = round(
          (0.24 + 0.16 * d - u * u * 0.37) * ry + 8 * sin(0.07 * x + d * 3) + scallop + sin(x * 0.16) * 3,
        );
        const c = d === 0 ? water[2] : horn[2 - d + 1];
        for (let y = ridge; y <= b; y++) px(x, y, y === ridge ? horn[4 - d] : c);
        if (rand(9) === 0) {
          let len = 4 + rand(15);
          for (let i = 0; i < len; i++) {
            const a = x + i * 0.24 + sin(i * 0.31 + x + t) * i * 0.09;
            px(a, ridge - i, c);
            if (i % 3 === 0) stroke(a, ridge - i, a + (i % 2 ? 2 : -2), ridge - i - 2, c);
          }
        }
      }
    }
    // Fish tail beats are offset along the school. Two drifts, one seamless loop.
    const number = comb ? 0 : vista ? 13 : deep ? 7 : 19;
    for (let i = 0; i < number; i++) {
      const x = ((rand(rx * 2) + (rx * 2 * t) / (2 * PI)) % (rx * 2)) - rx;
      const y = (vista ? 4 : deep ? 8 + x * 0.16 : -16) + rand(22) + 4 * sin(t * 2 + i);
      if (abs(x) > rx * 0.87) continue;
      const c = deep ? horn[5] : horn[1],
        n = 2 + (i % 3);
      stroke(x, y, x + n, y, c);
      if (n > 2) stroke(x + 1, y - 1, x + n - 1, y - 1, c);
      px(x - 1, y + sin(t * 8 + i), c);
      if (i % 3 === 1) px(x + n - 1, y - 1, water[8]);
    }
    if (vista) {
      // A ray seen from below. The two wings fold separately about the spine.
      const x = round(207 - 408 * ((t / (2 * PI) + 0.38) % 1)),
        y = -32 + 5 * cos(t * 2);
      for (let i = 0; i < 48; i++) px(x + i * 0.94, y + 3 + i * 0.3 + 2.1 * sin(i * 0.13 + t * 2), horn[2]);
      for (let i = -31; i <= 31; i++) {
        const side = i < 0 ? -1 : 1,
          r = abs(i / 31);
        const sweep = (side < 0 ? 1 : -13) * r + r * r * (11 * sin(t * 2 + 0.4 * side - r * 1.4) - 3);
        const head = -7 * (1 - r) + sweep,
          belly = 9 * (1 - r) ** 2 + sweep;
        const col = x + i - 4;
        for (let j = round(head); j <= round(belly); j++)
          px(col, y + j, j === round(head) ? horn[4] : j > belly - 2 ? horn[3] : horn[2]);
      }
      stroke(x - 4, y - 5, x - 6, y - 9, horn[2]);
      stroke(x - 9, y - 4, x - 11, y - 7, horn[2]);
    }
    // Overlapping paired plates and the frayed filaments at their free ends.
    for (const sign of [-1, 1]) {
      const count = comb ? 6 : vista ? 7 : deep ? 4 : 8;
      for (let i = 0; i < count; i++) {
        const x = sign * (rx - 10 - i * (comb ? 8 : 12));
        const y = bounds[x + rx][0] - 3;
        const length = round((comb ? 1.2 : 1.29) * ry - i * 6 + rand(18));
        const thick = 5 + rand(6);
        const sweep = (u) => -sign * (u * (15 + i) - u * u * 10) + u * u * 3.5 * sin(t + i * 0.44 + sign);
        for (let j = 0; j < length; j++) {
          const u = j / length,
            w = round(thick * (1 - u * 0.86)) + 1,
            l = x + sweep(u);
          for (let k = 0; k < w; k++) {
            let v = k === w - 1 ? 5 : k === w - 2 ? 4 : k === 0 ? 0 : k % 4 === 1 ? 2 : 1;
            if (j < 8) v = max(0, v - 2);
            if (v === 5 && j > length * 0.22 && j < length * 0.5) v++;
            px(l - sign * k, y + j, horn[v]);
          }
        }
        for (let p = 0; p < 4; p++) {
          let len = 6 + rand(14);
          for (let k = 0; k < len; k++)
            px(
              x + sweep(1) - p * sign + k * 0.2 + sin(k * 0.2 + t + p) * k * 0.12,
              y + length + k,
              horn[p === 1 ? 4 : 2],
            );
        }
      }
    }
    // Feather the underwater distance into the existing wall at the waterline.
    // Keep a broken vertical silhouette on each side, never a bright landing ledge.
    for (let x = -rx; x <= rx; x++) {
      const [a, b] = bounds[x + rx];
      for (let y = a; y <= b; y++) {
        const side = rx - abs(x) - sin(y * 0.092) * 3 - cos(y * 0.26) * 2;
        const shade = (b - y + sin(x * 0.12) * 3) / 35;
        const alpha = min(1, side / 19, shade, (y - a) / 10);
        const i = (cy + y) * width + cx + x;
        if (alpha < 1) layer[i] = alpha <= 0 ? 0 : (layer[i] & 0xffffff00) | round(alpha * 255);
      }
    }
  }
  return { layer };
}
const project = path.resolve(process.argv[2] || path.join(__dirname, ".."));
const dir = path.join(project, "tilesets", "口腔潮窗");
fs.mkdirSync(dir, { recursive: true });
for (const [room, [name]] of Object.entries(rooms))
  bake(
    room,
    path.join(project, "正式关卡", "01_第一幕_口腔", room + ".tmj"),
    [["layer", name, -2, 0.93]],
    render,
    dir,
  );
