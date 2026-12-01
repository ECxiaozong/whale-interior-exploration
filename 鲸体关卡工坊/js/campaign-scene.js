import { organTile } from './organ-terrain.js';
import { teethGeometry } from './campaign-engine.js';
const backgrounds = ['mouth', 'stomach', 'lung', 'heart', 'brain', 'return'];
export const tints = [
  '#94dfed',
  '#efb86e',
  '#87e2cd',
  '#ff98a5',
  '#edc5fd',
  '#a8a9ff',
];
const art = [
  'hippo-idle',
  'hippo-jump',
  'hippo-orange',
  'hippo-octopus',
  'hippo-puffer',
  'ghost-whale',
  'bones-octopus',
  'bones-shrimp',
  'bones-puffer',
  'anchor',
  'brain-core',
  'mural',
  'tissue-muscle',
  'tissue-ivory',
  'tissue-fascia',
  'tissue-marrow',
  'energy-claw',
  'spirit-shrimp',
  'spirit-puffer',
  'spirit-octopus',
  'exit-cloth',
  'orange',
  'bone-crate',
  'salt-block',
];
export async function loadArt() {
  const entries = await Promise.all(
    [...backgrounds, ...art].map(async (id) => {
      const img = new Image();
      img.src =
        'assets/requiem/' + id + (backgrounds.includes(id) ? '.webp' : '.png');
      await img.decode();
      return [id, img];
    }),
  );
  return Object.fromEntries(entries);
}
const rect = (c, color, x, y, w, h) => {
  c.fillStyle = color;
  c.fillRect(x, y, w, h);
};
function path(c, color, points, fill = false, width = 1) {
  c.beginPath();
  points.forEach(([x, y], i) => (i ? c.lineTo(x, y) : c.moveTo(x, y)));
  if (fill) {
    c.closePath();
    c.fillStyle = color;
    c.fill();
  } else {
    c.lineWidth = width;
    c.strokeStyle = color;
    c.stroke();
  }
}
function glow(c, x, y, r, color) {
  const g = c.createRadialGradient(x, y, 0, x, y, r);
  g.addColorStop(0, color);
  g.addColorStop(1, 'transparent');
  rect(c, g, x - r, y - r, r * 2, r * 2);
}
function sprite(c, img, x, y, w, h, flip = false) {
  if (!img) return;
  c.save();
  c.translate(Math.round(x + (flip ? w : 0)), Math.round(y));
  if (flip) c.scale(-1, 1);
  c.drawImage(img, 0, 0, Math.round(w), Math.round(h));
  c.restore();
}
function liquid(c, x, y, w, h, t, acid) {
  rect(c, acid ? '#8dd04265' : '#318bc476', x, y, w, h);
  for (let i = 0; i < w; i += 4) {
    const wave = Math.round(Math.sin(i * 0.14 + t * 3) * 1.4);
    rect(c, acid ? '#cde57f' : '#a9ecff', x + i, y + wave, 4, 1);
    if ((i / 4) % 5 === 0)
      rect(
        c,
        acid ? '#d2ea9f' : '#86dcff',
        x + i + 2,
        y +
          4 +
          ((((i + Math.round(t * -15)) % Math.max(4, h - 4)) + h) %
            Math.max(4, h - 4)),
        2,
        2,
      );
  }
}

export class Scene {
  constructor(canvas, images) {
    this.canvas = canvas;
    this.images = images;
    this.ctx = canvas.getContext('2d');
  }
  camera(game) {
    const c = this.canvas,
      r = game.room,
      p = game.player;
    const width = Math.max(1, c.clientWidth),
      height = Math.max(1, c.clientHeight);
    const aspect = width / height;
    const viewW = Math.min(
      r.cols * 16,
      Math.max(320, Math.min(640, aspect * 314)),
    );
    const viewH = viewW / aspect;
    if (c.width !== Math.round(viewW)) c.width = Math.round(viewW);
    if (c.height !== Math.round(viewH)) c.height = Math.round(viewH);
    return {
      w: c.width,
      h: c.height,
      x: Math.round(
        Math.max(
          0,
          Math.min(r.cols * 16 - viewW, (p.x + 0.5) * 16 - viewW * 0.44),
        ),
      ),
      y: Math.round(
        Math.max(
          r.rows * 16 - viewH < 0 ? (r.rows * 16 - viewH) / 2 : 0,
          Math.min(r.rows * 16 - viewH, p.y * 16 - viewH * 0.59),
        ),
      ),
    };
  }
  draw(game, aim, held, roomAge) {
    const c = this.ctx,
      p = game.player,
      r = game.room,
      t = game.time,
      a = r.act - 1,
      ink = tints[a];
    const cam = this.camera(game);
    this.cam = cam;
    c.imageSmoothingEnabled = false;
    const bg = this.images[backgrounds[a]];
    const scale = Math.max(cam.w / bg.width, cam.h / bg.height) * 1.055;
    c.drawImage(
      bg,
      -(bg.width * scale - cam.w) * (0.3 + cam.x / (r.cols * 16)),
      -(bg.height * scale - cam.h) * 0.5,
      bg.width * scale,
      bg.height * scale,
    );
    rect(
      c,
      [
        '#071b3547',
        '#20111149',
        '#071f294d',
        '#210c174a',
        '#28182c38',
        '#180d3655',
      ][a],
      0,
      0,
      cam.w,
      cam.h,
    );
    const haze = c.createLinearGradient(0, 0, 0, cam.h);
    haze.addColorStop(0, '#08122333');
    haze.addColorStop(0.55, 'transparent');
    haze.addColorStop(1, '#060d24b8');
    rect(c, haze, 0, 0, cam.w, cam.h);
    c.save();
    c.translate(
      -cam.x +
        (game.shake > 0 ? Math.round(Math.sin(t * 111) * game.shake * 7) : 0),
      -cam.y,
    );
    // Airborne dust is anchored to the room so that it drifts with parallax.
    for (let i = 0; i < 36; i++) {
      const x =
        (i * 71 + t * (a === 5 ? -9 : 1.8) + r.cols * 32) % (r.cols * 16);
      const y = (i * 43 + 3 * Math.sin(t + i)) % 270;
      c.globalAlpha = 0.22 + 0.18 * Math.sin(i + t * 1.8);
      rect(c, ink, x, y, 1 + (i % 7 === 0), 1);
    }
    c.globalAlpha = 1;
    if (r.id === 'daybreak')
      sprite(c, this.images['exit-cloth'], 7, 194 + Math.sin(t * 2), 24, 29);
    if (r.id === 'cistern')
      sprite(c, this.images['exit-cloth'], 526, 120 + Math.sin(t * 2), 20, 23);
    if (['votive', 'umbra', 'somnus', 'outlight'].includes(r.origin || r.id)) {
      c.globalAlpha = 0.7;
      sprite(c, this.images.mural, 115, 112, 104, 69);
      c.globalAlpha = 1;
    }
    if (
      ['skylight', 'umbra', 'histology', 'somnus', 'unwrite'].includes(r.id)
    ) {
      const x = r.id === 'skylight' ? 370 : 125,
        y = r.id === 'skylight' ? 44 : 97;
      c.globalAlpha = 0.8;
      sprite(c, this.images.bg_eye, x, y, 54, 31);
      c.globalAlpha = 1;
      rect(
        c,
        '#d8efe3',
        x +
          25 +
          Math.round(Math.max(-7, Math.min(7, (p.x * 16 - x - 25) * 0.05))),
        y +
          14 +
          Math.round(Math.max(-3, Math.min(3, (p.y * 16 - y - 15) * 0.035))),
        3,
        6,
      );
      if (r.id === 'skylight')
        sprite(c, this.images['brain-core'], x + 36, 7, 31, 35);
    }
    // The collision grid changes only on a break or reset. Cache the organ
    // cross-section so resting in a large room doesn't repaint every grain.
    const Layer = r.cols * r.rows <= 16000 && globalThis.OffscreenCanvas;
    if (
      Layer &&
      (!this.layer ||
        this.layerRoom !== r ||
        game.terrain.some((row, i) => row !== this.layerRows[i]))
    ) {
      this.layer = new Layer(r.cols * 16, r.rows * 16);
      this.layerRoom = r;
      this.layerRows = [...game.terrain];
      const brush = this.layer.getContext('2d');
      brush.imageSmoothingEnabled = false;
      for (let y = 0; y < r.rows; y++)
        for (let x = 0; x < r.cols; x++)
          organTile(brush, game.terrain, x, y, r.act, this.images);
    }
    if (this.layer && this.layerRoom === r) c.drawImage(this.layer, 0, 0);
    const ix = Math.max(0, Math.floor(cam.x / 16)),
      iy = Math.max(0, Math.floor(cam.y / 16));
    if (!this.layer || this.layerRoom !== r)
      for (
        let y = iy;
        y < Math.min(r.rows, Math.ceil((cam.y + cam.h) / 16));
        y++
      )
        for (
          let x = ix;
          x < Math.min(r.cols, Math.ceil((cam.x + cam.w) / 16));
          x++
        ) {
          const tile = game.terrain[y][x];
          if (tile === '.') continue;
          organTile(c, game.terrain, x, y, r.act, this.images);
        }
    if (r.act === 5) {
      const line = (game.mirrors[0]?.y ?? 14) * 16 + 8;
      rect(
        c,
        '#18112388',
        0,
        line,
        r.cols * 16,
        Math.max(0, r.rows * 16 - line),
      );
      for (let j = 0; j < 6; j++) {
        const py = line + 21 + (j % 3) * 12;
        c.globalAlpha = 0.55;
        sprite(
          c,
          this.images['bones-' + ['shrimp', 'puffer', 'octopus'][j % 3]],
          j * 113 + 26,
          py,
          22,
          15,
          j % 2 === 0,
        );
      }
      c.globalAlpha = 1;
      rect(c, '#dea7ca77', 0, line, r.cols * 16, 1);
      for (let n = 0; n < 24; n++)
        rect(
          c,
          '#d3b8de6b',
          (n * 53 + t * 4) % 600,
          line + (n % 3),
          4 + (n % 5),
          1,
        );
    }
    for (const e of game.entities)
      if (!e.removed) this.object(game, e, roomAge);
    if (['umbra', 'lantern'].includes(r.id)) {
      const lit = game.entities.filter(
        (e) => e.type === 'candle' && e.props.lit,
      ).length;
      const lamp = c.createRadialGradient(
        (p.x + 0.5) * 16,
        (p.y + 0.5) * 16,
        12,
        (p.x + 0.5) * 16,
        (p.y + 0.5) * 16,
        lit ? 170 : 74,
      );
      lamp.addColorStop(0, 'transparent');
      lamp.addColorStop(1, lit ? '#080a1c65' : '#080a1cd9');
      rect(c, lamp, cam.x, cam.y, cam.w, cam.h);
    }
    if (game.head) {
      const h = game.head,
        w = h.w * 16 * 4.4,
        x = h.facing > 0 ? (h.x + h.w) * 16 - w : h.x * 16;
      c.globalAlpha = 0.7 + 0.09 * Math.cos(t * 4);
      sprite(
        c,
        this.images['ghost-whale'],
        x,
        h.y * 16 - 3,
        w,
        h.h * 16 + 9,
        h.facing < 0,
      );
      c.globalAlpha = 1;
      glow(
        c,
        (h.x + (h.facing > 0 ? 0.75 : 0.25) * h.w) * 16,
        (h.y + 0.4 * h.h) * 16,
        12,
        '#faafa098',
      );
    }
    const px = (p.x + p.w * 0.5) * 16,
      py = (p.y + p.h * 0.5) * 16;
    if (!(game.immune > 0.05 && Math.floor(t * 16) % 2 && game.immune < 0.68)) {
      c.save();
      c.translate(px, py);
      if (p.cling?.axis === 'y') c.rotate(Math.PI);
      else if (p.cling?.axis === 'x')
        c.rotate(p.cling.direction * Math.PI * -0.5);
      const hip = p.inflated
        ? 'puffer'
        : held && game.abilities.octopus
          ? 'octopus'
          : this.eating > t
            ? 'orange'
            : !p.grounded
              ? 'jump'
              : 'idle';
      const w = p.inflated ? 26 : 19,
        h = p.inflated ? 25 : 18;
      const bob =
        p.grounded && Math.abs(p.vx) > 0.5 ? Math.sin(t * 24) * 1.2 : 0;
      sprite(
        c,
        this.images['hippo-' + hip],
        -w / 2,
        8 * p.h - h + bob,
        w,
        h,
        p.facing < 0,
      );
      c.restore();
    }
    if (p.cling || game.held) {
      const toward = p.cling?.direction ?? p.facing;
      const tx = game.held
        ? (game.held.x + game.held.w / 2) * 16
        : px + (p.cling.axis === 'x' ? toward * 9 : 0);
      const ty = game.held
        ? (game.held.y + game.held.h / 2) * 16
        : py + (p.cling.axis === 'y' ? -9 : 0);
      for (let dot = 1; dot <= 3; dot++) {
        const f = dot / 3;
        rect(
          c,
          '#d6b9ff',
          px + (tx - px) * f - 1,
          py + (ty - py) * f - 1,
          2,
          2,
        );
      }
    }
    for (const effect of game.effects) {
      const f = effect.age / effect.duration,
        x = effect.x * 16,
        y = effect.y * 16;
      c.save();
      c.globalAlpha = Math.max(0, 1 - f);
      if (effect.kind === 'trace') {
        const ox = effect.origin.x * 16,
          oy = effect.origin.y * 16;
        path(
          c,
          '#d6ffff',
          [
            [ox, oy],
            [x, y],
          ],
          false,
          2,
        );
        c.translate(ox, oy);
        c.rotate(Math.atan2(y - oy, x - ox));
        c.rotate((-145 * Math.PI) / 180);
        sprite(c, this.images['energy-claw'], -22, -8.5, 24.2, 20.8);
      } else if (effect.kind === 'flash') glow(c, x, y, 35, '#dfffffe0');
      else if (effect.kind === 'heave') {
        c.translate(x, y - 45 * f);
        c.rotate(f * 2);
        if (effect.item === 'heavy_anchor')
          sprite(c, this.images.anchor, -10, -8, 30, 30);
        else {
          rect(c, '#82664c', -20, -4, 40, 8);
          rect(c, '#d1bb86', -18, -3, 36, 2);
        }
      } else if (effect.kind === 'echo') {
        sprite(
          c,
          this.images['spirit-' + effect.ability],
          x + Math.sin(f * Math.PI) * 20 + f * 36,
          y - f * 12,
          26,
          22,
        );
      } else {
        c.strokeStyle = effect.color;
        c.lineWidth = 1.5;
        c.beginPath();
        c.ellipse(
          x,
          y,
          Math.max(1, f * 15),
          Math.max(1, f * (effect.kind === 'ripple' ? 3 : 12)),
          0,
          0,
          Math.PI * 2,
        );
        c.stroke();
      }
      c.restore();
    }
    if (aim && game.abilities.shrimp) {
      const dx = Math.cos(aim.angle),
        dy = Math.sin(aim.angle);
      for (const k of [13, 18, 23])
        rect(c, '#acf9edbb', px + dx * k, py + dy * k, 1.5, 1.5);
    }
    c.restore();
  }

  object(game, e, age) {
    const c = this.ctx,
      t = game.time,
      p = game.player;
    const x = e.x * 16,
      y = e.y * 16,
      w = e.w * 16,
      h = e.h * 16;
    const img = (id, left = x, top = y, width = w, height = h) =>
      sprite(c, this.images[id], left, top, width, height);
    const near = Math.abs(p.x - e.x) < 3.5;
    switch (e.type) {
      case 'spawn':
      case 'whale_head':
      case 'mirror_line':
        return;
      case 'exit': {
        const secret = e.props.secret,
          ready = game.eligible(e);
        if (secret && !near) return;
        const color = ready ? '#a6f6db' : '#e7ab89',
          base = y + h,
          mid = x + w / 2;
        glow(c, mid, base - 14, 18, ready ? '#a4f2ed44' : '#ed9c791c');
        rect(c, '#151c30', mid - 7, base - 27, 14, 27);
        path(
          c,
          color,
          [
            [mid - 7, base],
            [mid - 7, base - 21],
            [mid, base - 28],
            [mid + 7, base - 21],
            [mid + 7, base],
          ],
          false,
          1.5,
        );
        const dir = e.x < 1 ? -1 : 1;
        path(
          c,
          color,
          secret
            ? [
                [mid - 4, base - 13],
                [mid, base - 17],
                [mid + 4, base - 13],
              ]
            : [
                [mid - dir * 2, base - 17],
                [mid + dir * 2, base - 13],
                [mid - dir * 2, base - 9],
              ],
          false,
          2,
        );
        break;
      }
      case 'acid':
        liquid(
          c,
          x,
          game.acidShape(e).y * 16,
          w,
          game.acidShape(e).h * 16,
          t,
          true,
        );
        break;
      case 'water':
        liquid(c, x, y, w, h, t, false);
        break;
      case 'wind': {
        if (e.props.active === false) break;
        const [dx, dy] = {
          up: [0, -1],
          down: [0, 1],
          left: [-1, 0],
          right: [1, 0],
        }[e.props.dir] || [1, 0];
        c.save();
        c.beginPath();
        c.rect(x, y, w, h);
        c.clip();
        for (let i = 0; i < Math.ceil((w * h) / 280); i++) {
          const px = x + ((((i * 19 + dx * t * 28) % w) + w) % w),
            py = y + ((((i * 37 + dy * t * 28) % h) + h) % h);
          path(
            c,
            '#b9f9ea83',
            [
              [px - dx * 5, py - dy * 5],
              [px, py],
            ],
            false,
            1,
          );
        }
        c.restore();
        break;
      }
      case 'teeth':
        teethGeometry(e, t).forEach((j, i) =>
          img(
            i ? 'teeth_up' : 'teeth_down',
            j.x * 16,
            j.y * 16,
            j.w * 16,
            j.h * 16,
          ),
        );
        break;
      case 'spirit':
      case 'checkpoint': {
        const ability = e.props.ability,
          spent = game.abilities[ability];
        glow(c, x + w / 2, y + h * 0.5, 32, spent ? '#c4d6d329' : '#ffdf8d87');
        img('checkpoint', x - 4, y + h - 28, w + 8, 28);
        if (ability) {
          c.globalAlpha = spent ? 1 : 0.92;
          img(
            (spent ? 'bones-' : 'spirit-') + ability,
            x + w - 2,
            y + h - (spent ? 15 : 32) + (!spent ? Math.sin(t * 2) * 2 : 0),
            24,
            spent ? 15 : 21,
          );
          c.globalAlpha = 1;
        }
        break;
      }
      case 'orange':
        if (!e.taken) {
          glow(c, x + w / 2, y + h - 8, 18, '#ffab4e83');
          img('orange', x, y + h - 16, 16, 16);
        }
        break;
      case 'bone_box':
        img('bone-crate');
        break;
      case 'salt_block':
        if (!e.dissolve) img('salt-block');
        break;
      case 'heavy_anchor':
        img('anchor');
        break;
      case 'brain':
        img('brain-core');
        glow(c, x + w / 2, y + h / 2, 35, '#f3b0ac46');
        break;
      case 'gate': {
        const height = h * (1 - e.open);
        if (height < 1) break;
        rect(c, '#342f3c', x, y, w, height);
        for (let j = 0; j < height; j += 9) {
          rect(c, '#887361', x + 1, y + j, w - 2, 4);
          rect(c, '#ba9f79', x + 2, y + j, w - 4, 1);
          rect(c, '#50414a', x + 5, y + j + 4, 3, Math.min(4, height - j));
        }
        rect(c, '#e8cf93', x, y + height - 2, w, 2);
        break;
      }
      case 'trapdoor':
        rect(c, '#875236', x, y, w, h * 0.5);
        rect(c, '#f7c27b', x + w / 2 - 3, y - 3, 6, 5);
        break;
      case 'valve':
        if (!e.opened) {
          rect(c, '#ba6689', x, y, w, h);
          rect(c, '#e895a9', x + 3, y, w / 4, h);
        }
        break;
      case 'vent':
        rect(c, '#234457', x, y + h - 10, w, 10);
        for (let i = 2; i < w; i += 5)
          rect(c, e.latched ? '#fbd27b' : '#75c6bd', x + i, y + h - 9, 2, 7);
        break;
      case 'lever':
        rect(c, '#3a283a', x + 1, y + h - 6, w - 2, 6);
        path(
          c,
          '#ead7a1',
          [
            [x + 7, y + h - 5],
            [x + (e.opened ? 14 : 1), y + h - 18],
          ],
          false,
          3,
        );
        break;
      case 'moving_platform':
      case 'crumble_platform':
        img('float_platform', x, y, w, 8);
        rect(
          c,
          e.crumble
            ? '#fc917a'
            : e.type === 'crumble_platform'
              ? '#dec99f'
              : '#dd849b',
          x,
          y,
          w,
          2,
        );
        break;
      case 'acid_rain': {
        const phase = (t / e.props.period + (e.props.phase || 0)) % 1;
        if (phase < (e.props.duty ?? 0.42))
          for (let i = 0; i < 14; i++)
            rect(
              c,
              '#c5dc889b',
              x + ((i * 7) % w),
              y + ((i * 17 + t * 110) % h),
              1,
              5,
            );
        rect(c, '#cfdf78', x, y - 2, w, 3);
        break;
      }
      case 'slick':
        for (let i = 0; i < h; i += 8)
          path(
            c,
            '#a6e1d5aa',
            [
              [x, y + i + 4],
              [x + w, y + i],
            ],
            false,
            1.5,
          );
        break;
      case 'fake_wall':
        c.globalAlpha = e.discovered ? 0.22 : 0.85;
        rect(c, '#695161', x, y, w, h);
        path(
          c,
          '#b99586',
          [
            [x + w / 2, y],
            [x + w * 0.4, y + h * 0.4],
            [x + w * 0.6, y + h * 0.7],
            [x + w * 0.4, y + h],
          ],
          false,
          1,
        );
        c.globalAlpha = 1;
        break;
      case 'mirror_platform':
      case 'mirror_wall': {
        const axis = (game.mirrors[0]?.y ?? 14) * 16 + 8,
          ref = 2 * axis - y - (e.type === 'mirror_wall' ? h : 0);
        if (e.type === 'mirror_wall') {
          c.globalAlpha = 0.78;
          img('tissue-ivory', x, ref, w, h);
          c.globalAlpha = 1;
          rect(c, '#dbcce5', x, ref, 1, h);
          rect(c, '#dbcce5', x, ref, w, 2);
        } else rect(c, '#b2c8eb', x, ref, w, 4);
        for (let i = 0; i < w; i += 8)
          rect(c, '#d8cbef66', x + i, ref + 4, 4, 4);
        if (game.room.id === 'lookingglass' && age < 3.1) {
          const pos = x + Math.max(0, Math.min(1, age / 3)) * w;
          glow(c, pos, y - 3, 6, '#fff1be');
          rect(c, '#d2e7e1', pos - 5, y, 10, 1);
        }
        break;
      }
      case 'lore':
        rect(c, '#a7886c', x + 4, y + h - 14, 12, 14);
        for (let i = 0; i < 3; i++)
          rect(c, '#695951', x + 7, y + h - 11 + i * 3, 6 - i, 1);
        break;
      case 'mural': {
        const ready = game.has(e.props.flag);
        const color = ready ? '#89e7d0' : '#e2ba79';
        rect(c, '#171c29', x + 2, y + h - 31, w - 4, 31);
        rect(c, color, x + 2, y + h - 32, w - 4, 2);
        img('mural', x + 5, y + h - 27, w - 10, 19);
        glow(c, x + w / 2, y + h - 12, 20, ready ? '#6ed9c735' : '#edca7b64');
        break;
      }
      case 'spirit_echo':
        if (!e.taken) {
          c.globalAlpha = 0.8;
          img(
            'spirit-' + e.props.ability,
            x - 4,
            Math.min(y + h - 30, game.player.y * 16 - 12) + Math.sin(t * 3) * 2,
            28,
            22,
          );
          c.globalAlpha = 1;
        }
        break;
      case 'tongue':
        path(
          c,
          '#c3778d',
          [
            [x, y + h],
            [x + 4, y + h - 4],
            [x + w * 0.7, y + h - 3 + Math.sin(t * 2) * 2],
            [x + w, y + h],
          ],
          true,
        );
        break;
      case 'final_tooth':
        img('teeth_down');
        img('exit-cloth', x - 2, y - 12, 26, 26);
        glow(c, x + w / 2, y + h / 2, 40, '#fff2c475');
        break;
      case 'pressure_plate': {
        const lift = e.pressed ? 2 : 5;
        rect(c, '#342631', x, y + h - 4, w, 4);
        rect(
          c,
          e.active ? '#9ee9c6' : '#d0a874',
          x + 2,
          y + h - lift,
          w - 4,
          2,
        );
        rect(
          c,
          e.active ? '#e6ffe3' : '#887455',
          x + w * 0.45,
          y + h - lift - 2,
          4,
          2,
        );
        break;
      }
      case 'spike': {
        const count = Math.max(1, Math.round(w / 9));
        for (let i = 0; i < count; i++) {
          const sx = x + (i * w) / count;
          path(
            c,
            '#503a4a',
            [
              [sx, y + h],
              [sx + 6, y + 1],
              [sx + 10, y + h * 0.68],
              [sx + w / count, y + h],
            ],
            true,
          );
          path(
            c,
            '#e8d6bc',
            [
              [sx + 2, y + h - 2],
              [sx + 6, y + 1],
              [sx + 7, y + h * 0.72],
            ],
            true,
          );
        }
        break;
      }
      case 'candle': {
        rect(c, '#ad977d', x + 5, y + 5, 6, 11);
        rect(c, '#edcf9b', x + 5, y + 5, 2, 9);
        rect(c, '#685159', x + 7, y + 3, 2, 3);
        if (e.props.lit) {
          glow(c, x + 8, y + 2, 29, '#ffb45e99');
          path(
            c,
            '#ffe7a1',
            [
              [x + 6, y + 4],
              [x + 8, y - 2 + Math.sin(t * 7)],
              [x + 10, y + 3],
              [x + 8, y + 5],
            ],
            true,
          );
        }
        break;
      }
      default:
        if (!e.taken) img(e.type);
    }
  }
}
