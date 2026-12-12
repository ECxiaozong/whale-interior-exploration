// Native-resolution pixel artwork. Only the muscle, rig and sail meshes are reposed.
const fs = require("node:fs"),
  zlib = require("node:zlib"),
  W = 512,
  H = 288;
function render(doc, theta, scene) {
  const stress = ((1 + Math.cos(theta - 2.65)) / 2) ** 5;
  const mast = 2.55 * stress + stress * Math.sin(9 * theta) * 1.15 + 0.6 * Math.sin(theta * 2);
  const blank = () => new Uint32Array(W * H),
    rig = blank(),
    hull = blank(),
    trim = blank(),
    roots = blank();
  let buf = rig,
    seed = 16022;
  function rand(n) {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
    return Math.floor((seed / 4294967296) * n);
  }
  const ramp = (s) => s.split(" ").map((v) => parseInt(v + "ff", 16));
  const wood = ramp("100f1a 211626 36212a 4c2c2b 633932 834831 ad6338 d88d4d f2bb69 ffe2a1");
  const brass = ramp("14151e 302426 58352a 835033 af7038 dc9b4b f8c96b fff0a5");
  const sea = ramp("071221 101a26 192737 243947 355669 508284 74a792 b6d6a1");
  const slime = ramp("213020 445322 77932e bbd940 f3fd87");
  const ink = wood[0],
    { round: rr, sin, cos, sqrt, min, max, floor, abs } = Math;
  function dot(x, y, c) {
    if (scene === "hull" && buf === rig && y < 127 && x > 20 && x < 370) {
      const arm = Math.max(0, (127 - y) / 107);
      x += rr(arm * mast * min(1, (x - 20) / 100, (370 - x) / 66));
    }
    x = rr(x);
    y = rr(y);
    if (x >= 0 && x < W && y >= 0 && y < H) buf[x + y * W] = c;
  }
  function rect(x, y, w, h, c) {
    for (let j = 0; j < h; j++) for (let i = 0; i < w; i++) dot(x + i, y + j, c);
  }
  function line(x, y, X, Y, c, r = 0) {
    let n = max(1, rr(max(abs(x - X), abs(y - Y))));
    for (let i = 0; i <= n; i++)
      rect(x + ((X - x) * i) / n - r, y + ((Y - y) * i) / n - r, 2 * r + 1, 2 * r + 1, c);
  }
  function disk(x, y, r, c) {
    for (let j = -r; j <= r; j++) {
      let a = floor(sqrt(r * r - j * j));
      rect(x - a, y + j, a * 2 + 1, 1, c);
    }
  }
  function ring(x, y, r, p = brass) {
    disk(x, y, r + 1, ink);
    disk(x, y, r, p[3]);
    disk(x, y - 1, r - 1, p[5]);
    disk(x, y, r - 2, p[1]);
    disk(x, y, r - 3, sea[0]);
    dot(x - 2, y - r + 1, p[7]);
    dot(x + 3, y + r - 1, p[6]);
  }
  function rope(x, y, X, Y, sag, col = wood[4]) {
    let n = rr(max(abs(x - X), abs(y - Y)));
    for (let k = 0; k < 2; k++)
      for (let i = 0; i <= n; i++) {
        let t = i / n,
          px = x + (X - x) * t,
          py =
            y +
            (Y - y) * t +
            (sag + Math.min(1, n / 85) * (2.3 * sin(theta * 2 + x * 0.045 + t * 2) + 3.8 * stress)) *
              t *
              (1 - t) *
              4;
        dot(px, py + 1 - k, k ? col : ink);
      }
  }
  function timber(x, y, X, Y, w, p = wood, l = 4) {
    let n = Math.ceil(Math.hypot(X - x, Y - y)),
      nx = (Y - y) / n,
      ny = (x - X) / n;
    for (let i = 0; i <= n; i++)
      for (let j = -w; j <= w; j++) {
        let k =
          j === w || j === -w
            ? 0
            : j === w - 1
              ? l + 2
              : j <= -w + 2
                ? l - 2
                : l + ((j + w) % 3 ? 0 : -1) - (rand(19) === 0 ? 1 : 0);
        dot(x + ((X - x) * i) / n + nx * j, y + ((Y - y) * i) / n + ny * j, p[max(0, k)]);
      }
  }
  function post(x, y, h, w = 3) {
    timber(x, y, x, y + h, w);
    rect(x - w - 1, y + 1, 2 * w + 3, 3, wood[2]);
    rect(x - w, y + 1, 2 * w + 1, 1, brass[4]);
    rect(x - w, y + h - 2, 2 * w + 1, 2, ink);
  }
  function rail(x, X, y) {
    for (let u = x + 2; u < X; u += 10) post(u, y - 12, 12, 2);
    timber(x - 1, y - 12, X, y - 12, 2, wood, 4);
  }
  function leak(x, y, n) {
    for (let i = 0; i < n; i++) {
      let w = i === 0 ? 4 : i < 4 ? 2 : i === n - 1 ? 1 : 0;
      rect(x - w, y + i, 1 + w * 2, 1, slime[i < 3 ? 1 : 2]);
      if (i % 5 !== 2) dot(x - w, y + i, slime[3]);
    }
    disk(x, y + n, 1, slime[3]);
    dot(x, y + n - 1, slime[4]);
  }
  const flesh = ramp("090e1c 181324 2a1829 462031 662b37 893c40 ae5148 d07455 e79b64");
  function fold(p, w, light = 1, wet = false) {
    let [x0, y0, x1, y1, x2, y2, x3, y3] = p;
    for (let i = 0; i <= 400; i++) {
      let t = i / 400,
        s = 1 - t,
        x = x0 * s ** 3 + 3 * x1 * s * s * t + 3 * x2 * s * t * t + x3 * t ** 3,
        y = y0 * s ** 3 + 3 * y1 * s * s * t + 3 * y2 * s * t * t + y3 * t ** 3;
      // contraction travels left to right; wall filaments lag the muscle beneath them
      let phase = theta - x * 0.012 - y * 0.004;
      let squeeze = Math.pow((1 + cos(phase)) * 0.5, 3);
      let pulse = Math.sin(Math.PI * t) * squeeze;
      let dx = (x1 - x0) * s * s + 2 * (x2 - x1) * s * t + (x3 - x2) * t * t,
        dy = (y1 - y0) * s * s + 2 * (y2 - y1) * s * t + (y3 - y2) * t * t;
      let depth = Math.tanh((140 - y) / 32);
      let motion = (w > 5 ? 1 : 0.55) * pulse;
      x += Math.tanh((250 - x) / 28) * motion * 3.3;
      y += depth * motion * 6;
      let length = Math.hypot(dx, dy) || 1,
        rad = w * (0.9 + 0.11 * sin(t * 13)) * (1 - t ** 2.15) * (1 + 0.16 * motion) + 0.5;
      for (let m = -rad; m <= rad; m += 0.47) {
        let u = m / rad,
          X = rr(x + (dy / length) * m),
          Y = rr(y - (dx / length) * m);
        let a =
          abs(u) > 0.95
            ? 0.5
            : 1.5 +
              3.9 * Math.exp(-((u - 0.46) ** 2) * 5) +
              0.7 * cos(u * w * 0.9 + t * 10) +
              0.52 * sin(t * 19) +
              t * 1.6;
        let c = flesh[min(8, max(0, floor(light * a + motion * 0.8 + ((i * 5 + rr(u * 20)) & 3) / 7)))];
        if (wet && u > 0.72 && u < 0.91 && t > 0.24 && sin(t * 29) > 0.03) c = slime[t > 0.67 ? 2 : 1];
        dot(X, Y, c);
      }
    }
  }

  // End of the real side passage and the matching lip on the altar side.
  // Paint only the extra rim. The open demonstration world keeps its own exit.
  if (scene === "seal" || scene === "vestibule") {
    buf = roots;
    if (scene === "seal") {
      rect(432, 96, 16, 64, flesh[2]);
      rect(496, 176, 16, 48, flesh[2]);
      fold([524, 58, 439, 67, 425, 106, 441, 159], 29, 0.82);
      fold([530, 141, 460, 148, 428, 130, 430, 91], 27, 0.92, true);
      fold([523, 106, 454, 95, 443, 135, 457, 160], 23, 0.64);
      fold([514, 124, 524, 177, 488, 175, 502, 221], 16, 0.78, true);
      fold([531, 248, 491, 223, 500, 191, 508, 158], 22, 0.89);
      fold([522, 235, 510, 207, 496, 204, 501, 180], 8, 0.78);
    } else {
      fold([541, 79, 425, 89, 480, 154, 385, 143], 32, .73, true);
      fold([521, 120, 474, 83, 435, 166, 409, 130], 18, .8);
      fold([522, 110, 463, 122, 472, 170, 412, 146], 22, .86, true);
      fold([534, 152, 453, 172, 434, 116, 433, 73], 14, .83);
      fold([527, 252, 441, 260, 430, 197, 400, 228], 29, .68);
      fold([521, 212, 461, 212, 460, 254, 378, 257], 18, .77);
      fold([532, 254, 457, 280, 477, 195, 432, 214], 16, .76, true);
      timber(452, 154, 501, 138, 6);
      timber(467, 157, 481, 142, 4);
      rope(456, 151, 501, 140, 11);
      leak(450, 146, 10);
      for (let u = 432; u < W; u++) {
        rect(u, 208, 1, 3, flesh[5]);
        dot(u, 208, flesh[7 + (u % 6 === 0 ? 1 : 0)]);
      }
    }
    const solids = doc.layers.find(l => l.name === "地形墙体").data;
    for (let i = 0; i < roots.length; i++) {
      const x = i % W, y = floor(i / W);
      if (!solids[floor(y/16)*32+floor(x/16)] &&
          ((x>=432 && y>=160 && y<208) || scene==="seal" || y>=144))
        roots[i] = 0;
    }
    return {roots};
  }
  const draw = scene === "hull" ? hullSection : glandSection;
  function hullSection() {
    // A collapsed spar caught between the vault and the foredeck. Rigging carries real tension to both ends.
    for (let i = 0; i < 5; i++) rope(84 + 11 * i, 112, 222 + i * 2, 29, 4, sea[3]);
    for (let i = 0; i < 9; i++) line(91 + 14 * i, 108 - 8 * i, 131 + 10 * i, 108 - 8 * i, sea[2]);
    rope(30, 96, 218, 20, 15, wood[4]);
    rope(75, 104, 230, 34, 27, sea[4]);
    rope(219, 16, 375, 85, 25, sea[3]);
    rope(214, 22, 330, 125, 17, wood[4]);
    rope(228, 26, 389, 49, 25, wood[3]);
    timber(274, 173, 219, 14, 6, wood, 4);
    for (let j = 0; j < 4; j++) timber(214 + j * 3, 26, 210 + j * 3, 13 - rand(10), 1, wood, 5);
    timber(235, 58, 274, 138, 2, wood, 3);
    for (let i of [27, 30, 42, 45, 105, 109, 126])
      line(212 + (i - 14) * 0.345, i + 1, 228 + (i - 14) * 0.345, i - 3, brass[4], 1);
    // Wind-torn woven sail, folds following yard angle. Rips are holes into the actual moving backdrop.
    const linen = ramp("161723 2b232b 473039 603f40 85504b a9684a c48759 e3af72 ffe1a2");
    for (let j = 0; j < 67; j++)
      for (let i = 0; i < 133; i++) {
        let u = i / 133,
          v = j / 66;
        let x = 154 + i - 10 * sin(v * 3) + 8 * v,
          y = 61 - i * 0.182 + j + 8 * sin(u * 3.14) * v;
        // The yard is fixed above the fabric. Load and slack travel differently down each fold.
        let wave = theta * 2 - 4.5 * v + 3 * u;
        x += v * (6.8 * sin(wave) + 2.8 * sin(3 * theta + 5 * u - 4 * v) + 5 * stress);
        y += v * (4.8 * sin(wave + 0.9) + 2 * cos(theta * 3 - i * 0.08)) - 3 * stress * v;
        let h = 56 + 3 * sin(i * 0.36) + 3 * sin(i * 0.11) - max(0, i - 103) * 0.63;
        for (let [a, b, w] of [
          [11, 37, 6],
          [25, 18, 4],
          [47, 22, 3],
          [54, 10, 4],
          [94, 16, 5],
          [118, 26, 8],
          [81, 11, 2],
        ])
          h -= b * max(0, 1 - abs(i - a - 2 * sin(v * 7)) / w);
        if (
          j > h + rand(3) ||
          i < 5 * v ||
          i > 132 - 22 * v ||
          (i + j * 0.24 - 33) ** 2 + ((j - 21) * 0.48) ** 2 < 11
        )
          continue;
        let shade =
          3.5 +
          1.3 * sin(i * 0.126 + v * 2 + 0.58 * sin(wave)) +
          0.6 * cos(i * 0.36 + v * 1.5) +
          1.45 * sin(v * 4) -
          1.8 * u +
          rand(10) / 14;
        let k = max(1, min(7, floor(shade + (i % 21 < 2 ? -0.9 : 0))));
        if (i < 3 || i > 129 - 22 * v || j > h - 2) k = 2;
        let a = i - 72 + 5 * sin(4 * v),
          b = j - 23;
        if ((a * a + 0.76 * b * b < 191 && (a - 6) ** 2 + (b + 3) ** 2 > 102) || abs(a - 5) + abs(b + 5) * 0.68 < 3)
          k = max(1, k - 4);
        rect(x, y, 2, 2, linen[k]);
      }
    // Frayed bolt rope on the sail and the ends of the yard.
    for (let i = 0; i < 10; i++) {
      let x = 160 + rand(102);
      line(x, 45 + rr((280 - x) * 0.18), x - 4, 53 + rr((280 - x) * 0.18), wood[3]);
    }
    timber(136, 62, 304, 32, 3, wood, 5);
    for (let i = 0; i < 133; i += 12) line(151 + i, 57 - i * 0.18, 155 + i, 65 - i * 0.18, wood[2], 1);
    rope(140, 62, 81, 110, 11, brass[3]);
    rope(304, 33, 310, 128, 17, wood[3]);
    rope(306, 34, 325, 122, 15, brass[3]);
    for (let i = 0; i < 12; i++) line(306 + rr(i * 0.48), 43 + i * 6, 312 + rr(i * 0.75), 42 + i * 6, wood[3]);
    timber(205, 30, 239, 24, 2);
    timber(209, 27, 237, 22, 3);
    line(206, 19, 234, 14, brass[4]);
    for (let i = 0; i < 4; i++) line(207 + i * 9, 20 - i * 1.6, 210 + i * 9, 27 - i * 1.6, wood[3], 1);
    // Chest of the hull. Curved strakes dip towards the open keel, end in splinters at the breach.
    buf = hull;
    const bottom = (x) =>
      x < 132
        ? min(219, 111 + 1.21 * (x - 43))
        : x < 160
          ? 215 + 3 * sin(x)
          : x < 226
            ? 222 + 0.1 * (x - 160)
            : 222 - (x - 226) * 0.119;
    for (let x = 46; x < 422; x++) {
      let top = x < 128 ? 112 : x < 160 ? 128 : x < 240 ? 157 : x < 336 ? 128 : 94,
        b = bottom(x);
      if (x < 155) b -= max(0, x - 134) * 0.95 + 7 * sin(x * 0.48);
      for (let y = top; y < b; y++) {
        let Y = y - rr(10 * sin(((x - 50) / 350) * 3.14) - 0.076 * (x - 240)),
          row = floor(Y / 8),
          sub = Y % 8,
          joint = (x + row * 29) % 68;
        if (
          (x > 128 && x < 161 && y > 180 + rand(7) + 13 * cos(x * 0.52)) ||
          (x >= 155 && x < 220 && y < 162 + 5 * sin(x))
        )
          continue;
        let k = sub === 0 || joint === 0 ? 0 : sub === 1 ? 3 : sub >= 6 ? 1 : 2;
        if (joint === 3 && sub === 3) k = 4;
        if (y > b - 4) k = 4;
        if (rand(32) === 0) k++;
        dot(x, y, wood[k]);
      }
    }
    for (let [x, y, X, Y] of [
      [73, 132, 127, 192],
      [100, 134, 144, 185],
      [147, 137, 172, 177],
      [211, 166, 222, 216],
      [250, 131, 257, 203],
      [304, 130, 308, 196],
      [333, 120, 345, 194],
      [380, 98, 372, 198],
    ]) {
      timber(x, y, X, Y, 4, wood, 3);
      timber(x, y, x + 18, y + 18, 2, wood, 3);
    }
    for (let x of [122, 273, 315, 357]) {
      let y = x < 200 ? 161 : 157;
      ring(x, y, 10, [ink, wood[1], wood[2], wood[2], wood[3], wood[4], wood[5], brass[5]]);
      disk(x, y, 6, sea[1]);
      line(x - 5, y + 1, x + 5, y + 1, sea[4]);
      line(x - 4, y + 2, x + 4, y + 2, sea[3]);
      line(x - 4, y - 2, x, y - 5, sea[3]);
    }
    for (let i = 0; i < 4; i++) timber(60 + i * 6, 136, 104 + i * 5, 183 + i * 5, 2, wood, 3);
    rope(146, 138, 229, 197, 13, wood[4]);
    rope(160, 133, 223, 140, 9, wood[3]);
    // Gilded stern gallery with three mullioned windows.
    for (let x = 328; x < 428; x++) for (let y = 48; y < 96; y++) dot(x, y, wood[y % 6 ? 2 : 1]);
    for (let x = 349; x <= 400; x += 24) {
      for (let i = -10; i <= 10; i++)
        for (let j = -12; j < 20; j++) {
          if (j < 0 && i * i + j * j > 100) continue;
          let k = abs(i) >= 9 || j === 19 || (j < 0 && i * i + j * j >= 81);
          let grid = abs(i) % 5 === 0 || j % 9 === 0;
          dot(
            x + i,
            72 + j,
            k
              ? brass[3]
              : grid
                ? wood[2]
                : brass[2 + rr(2.45 * (1 - abs(j - 4) / 20) + 0.18 * sin(i) + rand(4) / 6)],
          );
        }
      post(x - 12, 52, 43, 3);
    }
    timber(320, 52, 430, 39, 5, wood, 5);
    timber(321, 47, 427, 34, 2, brass, 4);
    timber(326, 56, 424, 45, 2, wood, 4);
    for (let i = 0; i < 4; i++) timber(329 + i * 3, 45, 331 + i * 3, 37 - i * 2, 1, brass, 4);
    rail(48, 82, 112);
    rail(107, 128, 112);
    rail(275, 315, 128);
    timber(15, 88, 81, 123, 4, wood, 5);
    rope(20, 91, 77, 147, 10, brass[4]);
    rope(52, 109, 104, 187, 9, wood[3]);
    buf = trim;
    function plank(x, y, length, thick = 16) {
      for (let j = 0; j < thick; j++)
        for (let i = 0; i < length; i++) {
          let u = (i + floor(j / 7) * 23) % 49,
            v = j % 7;
          let k =
            v === 0 || u === 0 ? 1 : v === 1 ? 5 : v === 6 ? 2 : 3 + rr(0.62 * sin((i + j) / 7) + rand(4) / 5);
          if (j < 3) k = [8, 6, 5][j];
          if (j > thick - 3) k = 1;
          if (rand(22) === 0) k = max(1, k - 2);
          dot(x + i, y + j, wood[k]);
        }
      for (let i = 0; i < length; i += 31) {
        let c = x + min(length - 5, i + 1);
        rect(c, y + 2, 5, thick - 3, sea[1]);
        rect(c + 1, y + 2, 2, thick - 3, sea[3]);
        for (let h = 4; h < thick - 1; h += 7) {
          rect(c + 1, y + h, 2, 2, sea[1]);
          dot(c + 1, y + h, brass[6]);
        }
      }
    }
    function gild(x, y, X, Y) {
      line(x, y, X, Y, wood[1], 2);
      line(x, y, X, Y, brass[4], 1);
      line(x, y - 1, X, Y - 1, brass[6]);
    }
    plank(48, 112, 80);
    plank(48, 128, 112);
    plank(64, 144, 16);
    plank(240, 128, 112);
    plank(160, 224, 48);
    plank(224, 192, 160);
    plank(224, 208, 16);
    plank(336, 96, 96);
    plank(336, 112, 16);
    plank(384, 112, 32);
    plank(384, 128, 32);
    for (let i = 0; i < 3; i++) plank(375 + i * 6, 144 + i * 16, 42 - i * 4);
    gild(29, 96, 59, 131);
    gild(59, 131, 104, 178);
    gild(104, 178, 132, 198);
    gild(53, 127, 113, 138);
    gild(114, 138, 157, 140);
    gild(241, 140, 341, 138);
    gild(342, 138, 388, 103);
    gild(388, 103, 430, 102);
    gild(230, 208, 385, 201);
    gild(385, 201, 410, 150);
    for (let x of [64, 91, 116]) ring(x, 122, 6);
    for (let [x, y, d] of [
      [156, 130, 1],
      [155, 139, 1],
      [241, 139, -1],
      [208, 229, 1],
      [226, 204, -1],
      [390, 154, -1],
    ]) {
      for (let i = 0; i < 5; i++) timber(x, y + i, x + d * (rand(16) + 2), y + i + rand(8) - 4, 1, wood, 4);
    }
    for (let i = 0; i < 6; i++) line(238 + i, 124, 240 + i, 138, wood[2]);
    for (let i = 0; i < 6; i++) timber(340 + i * 7, 134, 343 + i * 7, 124, 2, wood, 3);
    ring(353, 124, 8);
    ring(353, 124, 4, sea);
    for (let i = 0; i < 9; i++) disk(354 + 3 * i, 125 - 2 * i, 1, brass[5]);
    for (let [x, y, n] of [
      [70, 155, 6],
      [154, 145, 6],
      [311, 143, 6],
      [336, 202, 7],
      [166, 239, 7],
    ])
      leak(x, y, n);
    for (let x = 160; x < 224; x++)
      for (let h = 0; h < 5; h++) if (x % 20 > 1) dot(x, 160 + h, [wood[8], wood[5], wood[3], wood[2], ink][h]);
    // Gastric rugae. Offset cross-sections follow a shared centreline, thin to a wet contact tip.
    buf = roots;
    const wall = doc.layers.find((l) => l.name === "地形墙体").data;
    // Fill the rock core between folds. Keep the field of play and deck surfaces open.
    for (let y = 0; y < 288; y++)
      for (let x = 0; x < W; x++) {
        if (!wall[(y >> 4) * 32 + (x >> 4)]) continue;
        if (trim[x + y * W] || (x >= 157 && x <= 225 && y >= 150 && y < 176)) continue;
        const d = min(x, 512 - x, y, 288 - y);
        let value =
          sin(x * 0.045 + y * 0.075 + sin(y * 0.12) * 1.8) + 0.54 * cos(y * 0.28 - x * 0.18) + rand(7) * 0.07;
        dot(x, y, flesh[min(4, max(0, floor(1.3 + value * 0.78 + (d < 16 ? -0.6 : 0.4))))]);
      }
    for (let a of [
      [[-20, 99, 35, 50, 71, 12, 173, 3], 26, 0.52],
      [[-16, 150, 40, 116, -8, 8, 131, 28], 23, 0.71],
      [[-12, 177, 23, 126, -21, 68, 64, 28], 18, 0.81],
      [[26, 75, 93, 16, 151, 67, 203, 12], 18, 0.75],
      [[70, -11, 99, 25, 167, 12, 193, 85], 13, 0.95, true],
      [[137, -8, 206, 9, 177, 72, 214, 84], 19, 0.79],
      [[160, -9, 224, 6, 198, 39, 243, 32], 9, 0.86, true],
      [[200, -16, 174, 70, 195, 78, 213, 81], 16, 0.8],
      [[227, -12, 288, -11, 283, 32, 343, 12], 22, 0.65],
      [[285, -8, 294, 18, 296, 59, 329, 68], 12, 0.89, true],
      [[311, -9, 340, 53, 362, 2, 416, 31], 22, 0.76],
      [[342, -8, 368, 42, 411, 16, 458, 56], 15, 0.82],
      [[485, -10, 494, 37, 416, 8, 386, 59], 15, 0.83, true],
      [[506, -8, 444, 7, 443, 38, 392, 37], 11, 0.73],
      [[536, 26, 488, 30, 468, 70, 417, 56], 14, 0.87],
      [[535, 119, 467, 88, 438, 114, 407, 82], 18, 0.88, true],
      [[514, 142, 432, 88, 466, 140, 368, 124], 14, 0.96, true],
      [[542, 124, 469, 192, 455, 108, 407, 101], 19, 0.78],
      [[517, 171, 448, 135, 427, 202, 389, 141], 23, 0.85, true],
      [[523, 191, 471, 236, 433, 134, 372, 167], 19, 0.7],
      [[528, 248, 444, 232, 435, 207, 386, 204], 31, 0.77, true],
      [[526, 302, 436, 268, 463, 215, 388, 195], 21, 0.85],
      [[418, 304, 430, 246, 382, 232, 427, 193], 16, 0.77, true],
      [[460, 296, 454, 229, 405, 221, 382, 247], 14, 0.84],
      [[-25, 246, 85, 230, 87, 279, 130, 251], 30, 0.83, true],
      [[-25, 232, 51, 222, 61, 233, 112, 224], 17, 0.87],
      [[-25, 262, 48, 216, 111, 281, 157, 255], 18, 0.82],
      [[-17, 281, 69, 321, 79, 240, 172, 268], 21, 0.76],
      [[79, 301, 138, 240, 180, 294, 251, 264], 16, 0.71, true],
      [[299, 303, 360, 279, 409, 231, 466, 251], 20, 0.71],
      [[145, 298, 218, 231, 304, 263, 445, 244], 22, 0.72, true],
      [[537, 311, 385, 217, 334, 277, 228, 254], 22, 0.8],
      [[125, 314, 215, 265, 297, 263, 376, 276], 21, 0.81],
      [[207, 297, 263, 264, 313, 299, 356, 265], 13, 0.66],
    ])
      fold(...a);
    for (let [x, y, n] of [
      [90, 36, 8],
      [39, 62, 15],
      [315, 56, 7],
      [406, 38, 24],
      [422, 49, 17],
      [374, 120, 15],
      [381, 128, 11],
      [386, 128, 5],
      [402, 200, 16],
      [410, 200, 11],
      [430, 190, 21],
    ])
      leak(x, y, n);
    // Keep the entrance silhouette flush with its walkable surface.
    for (let x = 0; x < 112; x++) for (let y = 184; y < 224; y++) roots[x + y * W] = 0;
    fold([-32, 236, 33, 249, 71, 256, 123, 239], 14, 0.83);
    fold([-9, 276, 53, 233, 117, 267, 153, 253], 21, 0.91, true);
    fold([-16, 292, 57, 239, 145, 255, 201, 247], 25, 0.83);
    fold([320, 307, 399, 208, 445, 263, 379, 212], 26, 0.87);
    fold([181, 305, 296, 238, 317, 267, 391, 245], 22, 0.76);
    // Keep foreground tissue clear of the open deck edge and exposed acid.
    for (let x = 211; x < 389; x++) for (let y = 224; y < 236; y++) roots[x + y * W] = 0;
    // exposure markings on bilge and outcrop
    for (let [x, y, n] of [
      [0, 224, 112],
      [419, 96, 93],
    ])
      for (let i = 0; i < n; i++) {
        let v = sin(i * 0.32) + sin(i * 0.16);
        rect(x + i, y, 1, 5 + v, flesh[4]);
        rect(x + i, y, 1, 1 + rand(2), flesh[6]);
        dot(x + i, y, slime[v > 0.65 ? 3 : 1]);
      }
    // Eat away timber exposed near a gastric drip; spare the walking surface.
    for (let [x, y, w] of [
      [155, 142, 12],
      [300, 141, 22],
      [229, 217, 9],
      [370, 199, 19],
      [390, 148, 15],
      [100, 143, 19],
    ]) {
      for (let j = 0; j < 10; j++)
        for (let i = 0; i < w; i++) {
          let u = x + i - (w >> 1),
            v = y - j;
          if (trim[v * W + u] && rand(100) < 76 - j * 6 + 14 * sin(i * 0.59)) trim[v * W + u] = slime[rand(3)];
        }
    }
    // The lips share the same coordinates as the hard floor, in contrast with the dark back planks.
    buf = trim;
    for (let [a, b, y] of [
      [48, 128, 112],
      [128, 160, 128],
      [160, 208, 224],
      [224, 369, 192],
      [240, 336, 128],
      [336, 419, 96],
      [160, 224, 160],
    ]) {
      for (let u = a; u < b; u++) {
        if (y === 160 && (u - a) % 20 === 1) continue;
        dot(u, y, wood[rand(6) ? 8 : 7]);
        dot(u, y + 1, wood[6]);
        if (rand(11) === 0) line(u, y + 2, min(b - 1, u + 5), y + 2, brass[4]);
      }
    }
    // Tighten the broken keel around the accessible gap. Keep the remaining opening clear for the jump.
    buf = hull;
    timber(147, 184, 171, 223, 3, wood, 3);
    timber(111, 162, 135, 189, 3, wood, 3);
    timber(246, 197, 204, 227, 3, wood, 3);
    for (let i = 0; i < 4; i++) timber(140, 188 + i * 3, 135 + rand(12), 204 + rand(9), 1, wood, 4);
    // Broken hull at the lower entrance sits behind the actor, including its brass rim.
    for (let y = 159; y <= 217; y++)
      for (let x = 70; x < 150; x++) {
        let i = y * W + x;
        if (trim[i]) {
          hull[i] = trim[i];
          trim[i] = 0;
        }
      }

    return { rig, hull, trim, roots };
  }
  function glandSection() {
    // Cross section of a gastric pit. The circular smooth muscle opens elliptically, with displaced folds.
    // The inner field deepens towards blue. A travelling wave narrows the aperture and pushes fluid into the sacs.
    const maroon = ramp("080f1b 121428 24182c 381b34 552238 70293a 963745 b74b4c e17554 f7a76c fdd789");
    const honey = ramp("1d1824 342036 5d2833 8f3f32 af6335 cf9234 eec744 ffe678 fff3c1");
    const back = ramp("060d1d 0e1627 161930 251b39 391f3e 552543 692f47 7e3f4e a85652 de8a5a");
    const pulse = (delay) => ((cos(theta - delay) + 1) / 2) ** 3.5;
    const pinch = pulse(2.9),
      heat = pulse(3.48);
    const grid = doc.layers.find((l) => l.name === "地形墙体").data;
    const fluid = doc.layers.find((l) => l.name === "流体与风道").data;
    const hard = (x, y) => x >= 0 && y >= 0 && x < 512 && y < 288 && grid[(y >> 4) * 32 + (x >> 4)] > 0;
    const hash = (x, y) =>
      (((Math.imul(347 * x + 6749 * y, 987623) ^ Math.imul(47 * x + 135 * y, 873441)) >>> 11) % 100) / 100;
    let cx = 257 + 5 * sin(theta),
      cy = 86 + 5 * pinch;
    buf = hull;
    for (let y = 0; y < H; y++)
      for (let x = 0; x < W; x++) {
        const index = (y >> 4) * 32 + (x >> 4);
        if (fluid[index] || (grid[index] && y > 180)) continue;
        let u = (x - cx) / 1.24,
          v = (y - cy) * 1.1;
        let a = Math.atan2(v, u),
          r = Math.hypot(u, v),
          swirl = a + 0.008 * r;
        let d = r + 6 * sin(a * 4 + 0.5) + 3 * cos(a * 7) - 14 * sin(a * 2) - 4 * sin(theta - a) + 22 * pinch;
        let foldVal = 0.5 + 0.5 * cos(14 * swirl + 1.1 * sin(swirl * 7) + 0.3 * sin(theta));
        let f = max(0, min(1, (d - 32) / 28)) * max(0.05, min(1, (150 - d) / 39));
        let l = 1 + (2.4 + foldVal * 2 + sin(0.34 * r + 3 * swirl) * 0.6) * f;
        if (d < 33) l = 0.18 + max(0, d - 14) * 0.065 + 0.6 * foldVal;
        if (d > 136) l += 0.55 + 0.55 * sin(0.14 * x + 0.045 * y + 2 * sin(0.03 * y + theta));
        if ((x < 110 && y > 115) || y > 180) l *= 0.74;
        dot(x, y, back[min(8, floor(l + hash(x, y) * 0.61))]);
      }
    // Radially arranged longitudinal folds, connected to the iris rather than free standing.
    for (let i = 0; i < 15; i++) {
      let a = (i * 2 * Math.PI) / 15 + 0.27,
        ca = cos(a),
        sa = sin(a),
        r = 24 + 5 * sin(5 * a) - 12 * pinch;
      let X = (k, m) => cx + ca * k * 1.25 - sa * m,
        Y = (k, m) => cy + sa * k * 0.83 + ca * m;
      fold(
        [X(121, -28), Y(121, -28), X(87, -50), Y(87, -50), X(61, 14), Y(61, 14), X(r, 0), Y(r, 0)],
        12 + 4 * sin(4 * a),
        0.57 + 0.13 * sin(a * 4) + 0.11 * heat,
      );
    }
    buf = rig;
    // A rooted secretory follicle with an elastic sac and a level liquid meniscus.
    function bulb(x, y, w, h, phase, tilt = 0) {
      let t = pulse(phase),
        q = pulse(phase - 0.65),
        dw = w * (0.88 + 0.15 * t),
        dh = h * (0.95 + 0.15 * t);
      let level = 0.55 - 0.72 * q;
      for (let j = -h * 1.22; j <= h * 1.22; j++)
        for (let i = -w * 1.35; i <= w * 1.35; i++) {
          let b = j / dh,
            a = (i - tilt * b) / dw / (1 + 0.15 * b);
          let r = a * a + b * b;
          if (r > 1) continue;
          let gleam = Math.exp(-((a + 0.45) ** 2 * 6 + (b + 0.22) ** 2 * 3)),
            grain = hash(i, j) * 0.48;
          let l = 2 + gleam * 2.3 + max(0, b) * 1.5 + 0.65 * sin(a * 6 + b * 2) + grain + t * 1.2;
          if (b > level) l += 1.7 - 0.9 * r + 0.28 * sin(b * 18);
          if (abs(b - level) < 0.036 && r < 0.86) l += 2.0;
          if (r > 0.88) l = 1.1;
          else if (r > 0.74) l = 2.5 + 2.2 * max(0, b) + 0.5 * sin(b * 12);
          if ((a + 0.5) ** 2 * 2 + (b + 0.39) ** 2 < 0.022) l = 8;
          dot(x + i, y + j, honey[max(0, min(8, floor(l)))]);
        }
      for (let k of [-1, 1]) {
        fold(
          [
            x - w * 0.36 * k,
            y - h * 2,
            x + w * k * 1.2,
            y - h * 0.85,
            x + w * k * 1.4,
            y + h * 0.76,
            x + tilt + k * w * 0.3,
            y + dh,
          ],
          w * 0.29,
          0.9,
          true,
        );
      }
    }
    function veins(x, y, X, Y, rate) {
      for (let j = 0; j < 3; j++) {
        let prev = [x, y];
        for (let i = 0; i <= 80; i++) {
          let t = i / 80,
            s = Math.sin(t * 3.14159),
            p = x + (X - x) * t + (11 * j + 3) * s + 3 * sin(t * 14 + j) * s,
            q = y + (Y - y) * t + 9 * s * sin(t * 6 + j);
          let lit = pulse(rate + t * 1.8 + j * 0.37);
          line(...prev, p, q, maroon[3 + floor(4.6 * lit)]);
          if (i % 15 === 0) disk(p, q, 1, maroon[4 + floor(4 * lit)]);
          prev = [p, q];
        }
      }
    }
    veins(73, 8, 157, 72, 0.75);
    veins(446, 9, 388, 104, 2.6);
    veins(224, 172, 198, 100, 1.9);
    for (let p of [
      [70, 17, 141, 7, 119, 83, 176, 89],
      [91, -6, 179, 4, 137, 72, 208, 101],
      [431, 12, 379, 46, 424, 109, 373, 125],
      [472, 5, 424, 16, 371, 85, 342, 120],
      [74, 140, 68, 96, 126, 78, 90, 55],
      [371, 139, 410, 112, 491, 130, 522, 115],
    ]) {
      fold(p, 15, 0.74, true);
    }
    bulb(107, 48, 12, 15, 1.24, 3);
    bulb(178, 63, 14, 20, 2.08, 4);
    bulb(145, 66, 22, 30, 1.85, 4);
    bulb(385, 76, 24, 35, 4.73, -6);
    bulb(349, 72, 13, 21, 4.15, -3);
    bulb(414, 94, 11, 16, 4.95, -3);
    bulb(213, 36, 9, 12, 2.66, 3);
    // The muscle mantle is sewn to the collision grid. Top faces stay fixed down to one pixel.
    buf = roots;
    for (let y = 0; y < H; y++)
      for (let x = 0; x < W; x++) {
        if (!hard(x, y)) continue;
        if (y >> 4 === 10 && x >= 112 && x < 144) continue;
        let f =
          1.5 * sin(0.045 * x + sin(y * 0.08)) + 0.5 * sin(0.32 * y + 0.06 * x) + 0.6 * sin(0.12 * x - 0.21 * y);
        let d = min(x, W - x, H - y, y);
        let c = maroon[max(0, min(5, floor(1.4 + min(1, d / 42) + 0.72 * f + hash(x, y) * 0.7)))];
        dot(x, y, c);
      }
    const ribbons = [
      [[-16, -12, 54, 72, 112, -8, 186, 29], 27, 0.81],
      [[32, -17, 115, 26, 152, -7, 201, 53], 17, 0.9],
      [[-22, 5, 28, 30, 101, 23, 113, 55], 21, 0.79],
      [[80, -10, 103, 44, 128, 18, 157, 79], 12, 0.88],
      [[131, -19, 161, 13, 206, 17, 189, 72], 24, 0.91],
      [[171, -17, 221, 8, 209, 39, 241, 65], 20, 0.87],
      [[225, -7, 274, 34, 249, 41, 281, 57], 18, 0.72],
      [[345, -19, 332, 28, 330, 32, 303, 59], 26, 0.8],
      [[409, -21, 388, 28, 342, 14, 347, 66], 17, 0.82],
      [[511, 48, 475, 5, 434, 33, 370, 47], 44, 0.84],
      [[528, 20, 470, 78, 428, 46, 405, 81], 23, 0.98],
      [[518, 52, 431, 65, 464, 138, 390, 137], 30, 0.93],
      [[514, 84, 466, 105, 446, 158, 388, 156], 17, 0.76],
      [[486, 153, 448, 154, 439, 128, 411, 126], 12, 0.92],
      [[528, 152, 405, 184, 415, 152, 374, 174], 13, 0.94],
      [[-32, 104, 58, 136, 29, 156, 85, 111], 36, 0.79],
      [[0, 162, 11, 110, 98, 145, 107, 94], 22, 0.75],
      [[-20, 271, 56, 189, 4, 151, 81, 137], 31, 0.81],
      [[-29, 241, 65, 135, 93, 243, 120, 199], 28, 0.77],
      [[-18, 298, 19, 214, 96, 220, 116, 253], 44, 0.81],
      [[35, 293, 102, 197, 107, 306, 172, 250], 29, 0.84],
      [[161, 284, 117, 253, 183, 196, 149, 126], 20, 1],
      [[175, 277, 235, 217, 164, 180, 179, 129], 32, 0.91],
      [[235, 296, 102, 241, 238, 214, 195, 148], 21, 0.93],
      [[246, 298, 197, 256, 186, 185, 267, 162], 24, 0.87],
      [[316, 288, 245, 259, 290, 208, 212, 160], 28, 0.87],
      [[368, 303, 335, 233, 296, 244, 301, 187], 29, 0.87],
      [[303, 310, 310, 267, 270, 249, 274, 179], 19, 0.93],
      [[406, 307, 345, 265, 371, 250, 406, 212], 25, 0.84],
      [[558, 144, 474, 153, 447, 195, 373, 163], 19, 0.8],
      [[542, 125, 450, 116, 437, 100, 402, 119], 24, 0.8],
      [[497, 299, 392, 305, 460, 196, 374, 248], 33, 0.81],
      [[518, 231, 479, 291, 442, 212, 378, 231], 23, 0.84],
      [[514, 278, 467, 221, 422, 309, 359, 265], 18, 0.89],
    ];
    for (let [i, [p, w, l]] of ribbons.entries()) fold(p, w, l, i % 4 === 1);
    // Leave the drop path open. Give horizontal ledges a tapered underside.
    for (let [x0, x1, y0] of [
      [0, 112, 96],
      [48, 112, 192],
      [144, 208, 128],
      [208, 288, 160],
      [288, 320, 192],
      [320, 352, 224],
      [368, 432, 160],
      [384, 512, 224],
    ]) {
      for (let x = x0; x < x1; x++) {
        let stretch = sin((Math.PI * (x - x0)) / (x1 - x0));
        let depth = 12 + floor(11 * stretch + 3 * sin(x * 0.17));
        for (let i = 0; i < depth; i++) {
          let pos = x + (y0 + i) * W;
          if (!hard(x, y0 + i) || (i > 9 && roots[pos] && i > depth - 4)) continue;
          let shade = 1 + floor(2.5 * (1 - i / depth) + hash(x, i) * 0.65 + sin(i * 0.53 + x * 0.07) * 0.6);
          roots[pos] = maroon[shade];
        }
      }
    }
    fold([-18, 295, 81, 220, 133, 269, 151, 245], 29, 0.8);
    fold([523, 290, 423, 224, 389, 257, 350, 249], 23, 0.84);
    veins(278, 263, 223, 168, 0.5);
    veins(438, 280, 392, 229, 3.1);
    for (let [x, X, y] of [
      [0, 112, 96],
      [48, 112, 192],
      [112, 144, 160],
      [144, 208, 128],
      [208, 288, 160],
      [288, 320, 192],
      [320, 352, 224],
      [368, 432, 160],
      [384, 512, 224],
    ]) {
      const membrane = y === 160 && x === 112;
      for (let u = x; u < X; u++) {
        const t = (u - x) / (X - x),
          height = membrane ? 5 : 10 + floor(4 * sin(u * 0.14) + 1.3 * sin(u * 0.5));
        let hot = pulse(0.019 * u + 0.8);
        for (let j = 0; j < height; j++) {
          let c = floor(3.9 + 2.5 * cos(j * 0.4) + hash(u, j) + hot + 0.3 * sin(u * 0.6));
          if (j == 0) c = 9;
          dot(u, y + j, maroon[c]);
        }
        if (sin(u * 0.41 + 1.1) > 0) dot(u, y + 1, honey[5 + floor(2 * hot)]);
        if (!membrane && sin(u * 0.19) > 0.72) dot(u, y + height - 1, slime[1]);
      }
    }
    // Tuck the overhanging folds behind the hero along open passages.
    for (let x = 0; x < W; x++)
      for (let y = 0; y < H; y++) {
        const i = y * W + x;
        if (hard(x, y) || !roots[i]) continue;
        if (
          (x < 112 && y >= 50 && y < 96) ||
          (x >= 368 && y >= 176 && y < 224) ||
          (x >= 384 && y >= 114 && y < 160) ||
          (x >= 112 && x < 320 && y >= 108 && y < 192) ||
          (x < 112 && y >= 158 && y < 192)
        ) {
          rig[i] = roots[i];
          roots[i] = 0;
        }
      }
    return { hull, rig, roots };
  }
  const layers = draw();
  // Both drop-through surfaces have open joints, unlike the continuous solid rims.
  buf = scene === "hull" ? trim : roots;
  const [left, right] = scene === "hull" ? [160, 224] : [112, 144];
  for (let x = left; x < right; x++) {
    const u = (x - left) % 8;
    const palette = scene === "hull" ? wood : flesh;
    for (let j = 0; j < 5; j++) {
      let k = u === 0 || u === 7 ? 1 : [8, 6, 4, 3, 1][j];
      dot(x, 160 + j, palette[k]);
    }
    if (u === 1 || u === 6) dot(x, 161, brass[6]);
  }
  return layers;
}
function word(n) {
  let b = Buffer.alloc(4);
  b.writeUInt32BE(n);
  return b;
}
function chunk(k, data) {
  let contents = Buffer.concat([Buffer.from(k), data]);
  return Buffer.concat([word(data.length), contents, word(zlib.crc32(contents))]);
}
function png(file, w, h, pix) {
  let b = Buffer.alloc(h * (w * 4 + 1));
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++) b.writeUInt32BE(pix[y * w + x], y * (w * 4 + 1) + 1 + x * 4);
  fs.writeFileSync(
    file,
    Buffer.concat([
      Buffer.from("89504e470d0a1a0a", "hex"),
      chunk("IHDR", Buffer.concat([word(w), word(h), Buffer.from([8, 6, 0, 0, 0])])),
      chunk("IDAT", zlib.deflateSync(b)),
      chunk("IEND", Buffer.alloc(0)),
    ]),
  );
}

module.exports = { render, png };
