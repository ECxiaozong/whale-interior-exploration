import { tr } from './requiem-i18n.js';
import * as pixel from './pixel-art.js';
import { drawTile, SIZE } from './autotile.js';
import { dimensions, sharedEdges, worldTile } from './schema.js';
import { drawSeams, drawWorldLinks } from './overview.js';
import { resizable } from './editor.js';
import { DIRECTIONS, teethGeometry } from './play.js';
import physics from './physics.js';

const TAU = Math.PI * 2;
const colors = {
  spawn: '#87f6c6',
  exit: '#a8a3ff',
  checkpoint: '#f7d47a',
  spike: '#ffd0bc',
  bone_box: '#eee6ce',
  salt_block: '#ffd7e8',
  float_platform: '#c7a57c',
  pressure_plate: '#f8c471',
  gate: '#c3cee7',
  bone_plug: '#f6dfbb',
  candle: '#ffcf81',
  teeth: '#f3e8db',
};
const pixels = (box) => {
  const [w, h] = box.type ? dimensions(box) : [box.w, box.h];
  return [box.x * SIZE, box.y * SIZE, w * SIZE, h * SIZE];
};

function ellipse(ctx, x, y, rx, ry) {
  ctx.beginPath();
  ctx.ellipse(x, y, rx, ry, 0, 0, TAU);
}

function line(ctx, x, y, endX, endY) {
  ctx.beginPath();
  ctx.moveTo(x, y);
  ctx.lineTo(endX, endY);
  ctx.stroke();
}

export class Renderer {
  constructor(canvas, app) {
    this.canvas = canvas;
    this.ctx = canvas?.getContext('2d');
    this.app = app;
    this.labels = [];
    this.roomLayer = globalThis.document?.createElement('canvas');
    this.pointer = { x: 0, y: 0, inside: false };
    if (this.ctx && this.roomLayer) requestAnimationFrame((time) => this.frame(time));
  }

  frame(time) {
    const { app, canvas, ctx: c } = this;
    if (!c || !this.roomLayer) return;
    if (app.adventure?.open) {
      requestAnimationFrame((next) => this.frame(next));
      return;
    }
    const room = app.room;
    const world = app.play.active ? app.play.world : null;
    app.updateCamera(time);
    const dpr = window.devicePixelRatio || 1;
    const cw = canvas.clientWidth;
    const ch = canvas.clientHeight;
    const width = Math.round(cw * dpr);
    const height = Math.round(ch * dpr);
    if (canvas.width !== width || canvas.height !== height) {
      canvas.width = width;
      canvas.height = height;
    }

    c.setTransform(dpr, 0, 0, dpr, 0, 0);
    c.imageSmoothingEnabled = false;
    const backdrop = c.createRadialGradient(
      cw * 0.47,
      ch * 0.43,
      0,
      cw * 0.47,
      ch * 0.43,
      Math.max(cw, ch, 1) * 0.66,
    );
    backdrop.addColorStop(0, '#111827');
    backdrop.addColorStop(1, '#0b0f18');
    c.fillStyle = backdrop;
    c.fillRect(0, 0, cw, ch);
    if (room) this.drawWorld(c, room, world, time, cw, ch);
    requestAnimationFrame((next) => this.frame(next));
  }

  drawWorld(c, activeRoom, world, time, width, height) {
    const { app } = this;
    const { x, y, zoom } = app.view;
    const drag = app.editor.drag?.kind === 'room' ? app.editor.drag : null;
    const rooms = app.project.rooms.map((room) =>
      room === drag?.room && drag.preview ? drag.preview : room,
    );
    const active = rooms.find(({ id }) => id === activeRoom.id);
    const order = [...rooms.filter((room) => room !== active), active];
    const seconds = world ? world.time : time / 1000;
    const shake = world?.shake ?? 0;
    this.labels = [];
    c.save();
    c.translate(x + Math.sin(time / 9) * shake * 11, y + Math.cos(time / 7) * shake * 7);
    c.scale(zoom, zoom);

    for (const room of order) {
      const px = room.worldX * SIZE;
      const py = room.worldY * SIZE;
      const w = room.cols * SIZE;
      const h = room.rows * SIZE;
      const left = x + px * zoom;
      const top = y + py * zoom;
      if (left > width || left + w * zoom < 0 || top > height || top + h * zoom + 23 < 0) continue;
      const focused = room === active;
      const state = world?.roomStates.get(room);
      const tileAt = (col, row) => {
        const local = (state ?? room).terrain[row]?.[col];
        return (
          local ??
          worldTile(
            rooms,
            room.worldX + col,
            room.worldY + row,
            (other) => world?.roomStates.get(other)?.terrain ?? other.terrain,
          )
        );
      };
      c.save();
      c.translate(px, py);
      c.beginPath();
      c.rect(0, 0, w, h);
      c.clip();
      if (!focused && !app.overview) {
        const layer = this.roomLayer;
        if (layer.width !== w) layer.width = w;
        if (layer.height !== h) layer.height = h;
        const layerContext = layer.getContext('2d');
        layerContext.imageSmoothingEnabled = false;
        this.roomArt(layerContext, room, seconds, state, tileAt);
        c.globalAlpha = 0.45;
        c.drawImage(layer, 0, 0);
        c.globalAlpha = 1;
      } else {
        this.roomArt(c, room, seconds, state, tileAt);
      }
      if (focused && !world && !app.overview) {
        this.guides(c, room);
        this.preview(c, room, seconds, tileAt);
      }
      c.strokeStyle =
        drag?.preview === room && drag.blocked ? '#ff756b' : focused ? '#9ae6d87a' : '#b4c4e868';
      c.lineWidth = 1 / zoom;
      if (!focused) c.setLineDash([4 / zoom, 4 / zoom]);
      c.strokeRect(0.5 / zoom, 0.5 / zoom, w - 1 / zoom, h - 1 / zoom);
      c.restore();
      if (!world) this.labels.push({ room, left, top, width: w * zoom, active: focused });
    }

    if (app.overview) drawWorldLinks(c, rooms, zoom);
    if (drag?.preview && !drag.blocked) {
      const seams = drag.others.flatMap((other) => sharedEdges(drag.preview, other));
      drawSeams(c, seams, zoom, '#80ebd0');
    }
    if (world) {
      c.translate(active.worldX * SIZE, active.worldY * SIZE);
      for (const effect of world.effects) this.effect(c, effect);
      this.player(c, world);
    }
    c.restore();

    if (!world && !app.overview && !drag && app.selected) this.selection(c, width, height);
    if (world?.deathFrames) {
      c.fillStyle = 'rgba(255, 250, 247, ' + world.deathFrames / 13 + ')';
      c.fillRect(0, 0, width, height);
    }
    for (const label of this.labels) this.drawLabel(c, label);
  }

  drawLabel(c, label) {
    const { room, active } = label;
    const text = `${tr(room.name)}  ·  ${room.cols} × ${room.rows}`;
    c.font = '600 11px system-ui';
    const w = Math.min(label.width - 8, c.measureText(text).width + 18);
    if (w < 22) return;
    const x = label.left + 4;
    const y = label.top + 4;
    const h = 21;
    label.hit = { x, y, w, h };
    c.beginPath();
    c.roundRect(x, y, w, h, 6);
    c.fillStyle = active ? '#172d30ee' : '#192231ee';
    c.strokeStyle = active ? '#74d8c4' : '#8092ad9e';
    c.lineWidth = 1;
    c.fill();
    c.stroke();
    c.fillStyle = active ? '#baf7e9' : '#d2dbec';
    c.textBaseline = 'middle';
    c.fillText(text, x + 9, y + h / 2, w - 18);
    c.textBaseline = 'alphabetic';
  }

  labelAt(point) {
    return this.labels.findLast(
      ({ hit }) =>
        hit &&
        point.x >= hit.x &&
        point.x < hit.x + hit.w &&
        point.y >= hit.y &&
        point.y < hit.y + hit.h,
    )?.room;
  }

  roomArt(c, room, seconds, state, tileAt) {
    const { packs, whitebox } = this.app;
    const { cols, rows } = room;
    const gradient = c.createLinearGradient(0, 0, 0, rows * SIZE);
    gradient.addColorStop(0, whitebox ? '#18212f' : '#31263e');
    gradient.addColorStop(1, whitebox ? '#10151e' : '#171d2a');
    c.fillStyle = gradient;
    c.fillRect(0, 0, cols * SIZE, rows * SIZE);
    const entities = state?.entities ?? room.entities;
    const terrain = state?.terrain ?? room.terrain;
    const world = this.app.play?.world?.room === room && state ? this.app.play.world : null;
    for (const deco of room.decos) if (deco.layer !== 'fg') this.deco(c, deco, world);
    for (const entity of entities) {
      if (entity.type === 'wind') this.wind(c, entity, seconds);
    }
    const at = pixel.materialAt(
      tileAt,
      entities.filter((e) => e.type === 'slick'),
    );
    for (let y = 0; y < rows; y++) {
      for (let x = 0; x < cols; x++) {
        const tile = terrain[y][x];
        const slot = tile === 'H' ? 'hard_wall' : 'soft_wall';
        if (whitebox || packs.overrides?.[slot] || !pixel.wall(c, x, y, at))
          drawTile(c, packs, { terrain }, x, y, tile, whitebox, tileAt);
        if (this.app.patterns) pixel.wallPattern(c, x, y, at(x, y));
      }
    }
    for (const entity of entities) {
      if (entity.type === 'acid')
        this.acid(c, state ? this.app.play.world.acidShape(entity) : entity, seconds);
    }
    for (const entity of entities) {
      if (!entity.removed && !['acid', 'wind', 'mirror_line'].includes(entity.type))
        this.entity(c, entity, seconds, world);
    }
    for (const deco of room.decos) if (deco.layer === 'fg') this.deco(c, deco, world);
    for (const entity of entities) {
      if (entity.type === 'mirror_line') {
        const [x, y, w] = pixels(entity);
        this.mirror(c, x, y, w, seconds, rows * SIZE);
        if (!whitebox && room.act === 5) {
          ['shrimp', 'puffer', 'octopus'].forEach((name, i) =>
            pixel.spirit(
              c,
              name,
              'skeleton_idle',
              seconds,
              x + ((i + 0.5) * w) / 3 - 12,
              y + 14,
              24,
              24,
            ),
          );
        }
      }
    }
  }

  preview(c, room, seconds, tileAt) {
    const { selection, tiles, tile, item } = this.app.editor.preview();
    const box =
      selection || tiles || (item && { ...item, w: dimensions(item)[0], h: dimensions(item)[1] });
    if (!box) return;
    const { x, y, w, h } = box;
    const edge = 1 / this.app.view.zoom;
    c.save();
    c.globalAlpha = 0.45;
    if (selection || tile === '.') {
      c.fillStyle = selection ? '#43dcbb39' : '#ff756b65';
      c.fillRect(x * SIZE, y * SIZE, w * SIZE, h * SIZE);
    } else if (tiles) {
      const terrain = [...room.terrain];
      for (let row = y; row < y + h; row++)
        terrain[row] = terrain[row].slice(0, x) + tile.repeat(w) + terrain[row].slice(x + w);
      const neighbors = (xx, yy) => terrain[yy]?.[xx] ?? tileAt(xx, yy);
      const at = pixel.materialAt(
        neighbors,
        room.entities.filter((e) => e.type === 'slick'),
      );
      for (let row = y; row < y + h; row++)
        for (let col = x; col < x + w; col++) {
          if (
            this.app.whitebox ||
            this.app.packs.overrides?.[tile === 'H' ? 'hard_wall' : 'soft_wall'] ||
            !pixel.wall(c, col, row, at)
          )
            drawTile(c, this.app.packs, { terrain }, col, row, tile, this.app.whitebox, neighbors);
          if (this.app.patterns) pixel.wallPattern(c, col, row, at(col, row));
        }
    } else if (item.type === 'acid') this.acid(c, item, seconds);
    else if (item.type === 'wind') this.wind(c, item, seconds);
    else if (item.layer) this.deco(c, item);
    else this.entity(c, item, seconds);
    c.globalAlpha = selection ? 0.95 : 0.55;
    c.strokeStyle = tile === '.' ? '#ff756b' : '#4ef2be';
    c.lineWidth = edge;
    if (selection) c.setLineDash([5 * edge, 3 * edge]);
    c.strokeRect(x * SIZE + edge / 2, y * SIZE + edge / 2, w * SIZE - edge, h * SIZE - edge);
    c.restore();
  }

  sprite(c, key, x, y, w, h, { align = 'bottom', native = false, stretchX = false } = {}) {
    const { packs, whitebox } = this.app;
    if (whitebox) return false;
    const img = packs.images[key];
    if (!img) return false;
    const crop = packs.source(key) === 'ooo' && packs.manifest.slots[key]?.studyCrop;
    const [sx, sy, sw, sh] = crop || [0, 0, img.width, img.height];
    const scale = native && packs.source(key) === 'ooo' ? 1 : Math.min(w / sw, h / sh);
    const dw = stretchX ? w : sw * scale;
    const dh = sh * scale;
    const dy = y + (align === 'center' ? (h - dh) / 2 : align === 'top' ? 0 : h - dh);
    c.drawImage(img, sx, sy, sw, sh, Math.round(x + (w - dw) / 2), Math.round(dy), dw, dh);
    return true;
  }

  deco(c, item, world) {
    const x = item.x * SIZE;
    const y = item.y * SIZE;
    const [width, height] = dimensions(item);
    const size = width * SIZE;
    const key = item.type === 'deco_candle' ? 'candle' : item.type;
    if (!this.app.whitebox && !this.app.packs.overrides?.[key]) {
      if (
        key === 'bg_eye' &&
        pixel.eye(
          c,
          x,
          y,
          size,
          height * SIZE,
          world ? (world.player.x + 0.5) * SIZE : this.pointer.x,
          world ? (world.player.y + 0.5) * SIZE : this.pointer.y,
        )
      )
        return;
      if (key === 'candle' && pixel.prop(c, 'candle', 1, x, y, size, height * SIZE)) return;
    }
    const hasSprite = this.sprite(c, key, x, y, size, height * SIZE, {
      align: height > width ? 'top' : 'bottom',
    });
    if (!hasSprite) {
      c.fillStyle = '#9b7195';
      if (item.type === 'bg_eye') {
        ellipse(c, x + size / 2, y + size / 2, size * 0.44, size * 0.3);
        c.fill();
      } else {
        c.fillRect(x + 4, y + 4, size - 8, size - 8);
      }
    }
    if (item.type === 'bg_eye') {
      const p = world?.player;
      const cx = x + size / 2;
      const cy = y + size / 2;
      const targetX = p ? (p.x + p.w / 2) * SIZE : this.pointer.x;
      const targetY = p ? (p.y + p.h / 2) * SIZE : this.pointer.y;
      const dx = targetX - cx;
      const dy = targetY - cy;
      const magnitude = Math.max(size * 0.4, Math.hypot(dx, dy));
      // Keep the animated pupil within the narrower sclera of the AI sprite.
      const aiEye = hasSprite && this.app.packs.source(key) === 'ai';
      const px = cx + (dx / magnitude) * size * (aiEye ? 0.16 : 0.26);
      const py = cy + (dy / magnitude) * size * (aiEye ? 0.075 : 0.18);
      const rx = Math.max(2, size * (aiEye ? 0.085 : 0.1));
      const ry = Math.max(2, size * (aiEye ? 0.095 : 0.12));
      c.fillStyle = '#151628';
      ellipse(c, px, py, rx, ry);
      c.fill();
      c.fillStyle = '#ffedff';
      c.fillRect(Math.round(px - size * 0.025), Math.round(py - size * 0.06), 2, 2);
    }
  }

  wind(c, entity, seconds) {
    const [x, y, w, h] = pixels(entity);
    const props = entity.props || {};
    const [dx, dy] = DIRECTIONS[props.dir] ?? DIRECTIONS.right;
    c.save();
    c.fillStyle = props.active === false ? '#bfc7d00b' : '#70caeb24';
    c.fillRect(x, y, w, h);
    if (props.active === false) {
      c.strokeStyle = '#b0b6c483';
      c.setLineDash([3, 4]);
      c.strokeRect(x + 0.5, y + 0.5, w - 1, h - 1);
      c.setLineDash([]);
      c.lineWidth = 1.5;
      const mx = x + w / 2;
      const my = y + h / 2;
      ellipse(c, mx, my, 5, 5);
      c.stroke();
      line(c, mx - 3.5, my + 3.5, mx + 3.5, my - 3.5);
      c.restore();
      return;
    }

    c.beginPath();
    c.rect(x, y, w, h);
    c.clip();
    const spacing = 21;
    const speed = Math.max(0, Number(props.strength ?? 1) || 0);
    const offset = (seconds * 28 * speed) % spacing;
    const rows = Math.max(1, Math.round(h / 17));
    const cols = Math.max(1, Math.round(w / 17));
    c.strokeStyle = '#b7edfad9';
    c.lineWidth = 1;
    c.fillStyle = '#a7eafd99';
    const arrow = (ax, ay) => {
      line(c, ax - dx * 5, ay - dy * 5, ax + dx * 4, ay + dy * 4);
      c.beginPath();
      c.moveTo(ax + dx - dy * 3, ay + dy + dx * 3);
      c.lineTo(ax + dx * 4, ay + dy * 4);
      c.lineTo(ax + dx + dy * 3, ay + dy - dx * 3);
      c.stroke();
      c.fillRect(Math.round(ax - dx * 9 - dy * 4), Math.round(ay - dy * 9 + dx * 4), 2, 1);
    };
    if (dx) {
      for (let row = 0; row < rows; row++) {
        for (let n = -spacing; n < w + spacing; n += spacing) {
          arrow(x + n + dx * offset, y + ((row + 0.5) * h) / rows);
        }
      }
    } else {
      for (let col = 0; col < cols; col++) {
        for (let n = -spacing; n < h + spacing; n += spacing) {
          arrow(x + ((col + 0.5) * w) / cols, y + n + dy * offset);
        }
      }
    }
    c.restore();
  }

  acid(c, basin, seconds) {
    const [x, y, w, h] = pixels(basin);
    if (
      !this.app.whitebox &&
      !this.app.packs.overrides?.acid_bubble &&
      pixel.fluid(c, x, y, w, h, seconds, true)
    )
      return;
    const liquid = c.createLinearGradient(0, y, 0, y + h);
    liquid.addColorStop(0, '#49e4ad94');
    liquid.addColorStop(1, '#16594cca');
    c.fillStyle = liquid;
    c.fillRect(x, y, w, h);
    c.strokeStyle = '#92ffd0';
    c.beginPath();
    for (let i = 0; i <= w; i += 2) {
      const waveY = y + 1 + Math.sin(i / 7 + seconds * 4) * 1.15;
      if (i === 0) c.moveTo(x + i, waveY);
      else c.lineTo(x + i, waveY);
    }
    c.stroke();
    c.fillStyle = '#bbffdfb8';
    for (let i = 4; i < w - 2; i += 17) {
      const py = y + h - ((seconds * 16 + i * 4.3) % Math.max(h, 1));
      if (!this.sprite(c, 'acid_bubble', x + i, py, 4, 4)) {
        c.fillRect(x + i, Math.round(py), 2, 2);
      }
    }
  }

  teeth(c, entity, seconds) {
    const jaws = teethGeometry(entity, seconds);
    jaws.forEach((jaw, i) => {
      const [x, y, w, h] = pixels(jaw);
      const key = i ? 'teeth_up' : 'teeth_down';
      const image = !this.app.whitebox && this.app.packs.images[key];
      c.save();
      c.beginPath();
      c.rect(x, y, w, h);
      c.clip();
      const imageHeight = image ? (w * image.height) / image.width : 0;
      if (image) {
        c.drawImage(image, x, i ? y : y + h - imageHeight, w, imageHeight);
      } else {
        c.fillStyle = colors.teeth;
        c.fillRect(x, y, w, h);
        c.fillStyle = '#9f777e';
        const edge = i ? y : y + h - 3;
        for (let dx = 2; dx < w; dx += 6) c.fillRect(x + dx, edge, 2, 3);
      }
      c.restore();
    });
  }

  mirror(c, x, y, w, seconds, bottom = y + SIZE / 2) {
    const axis = y + SIZE / 2;
    c.save();
    if (bottom > axis) {
      const tint = c.createLinearGradient(0, axis, 0, bottom);
      tint.addColorStop(0, '#ac7deb36');
      tint.addColorStop(1, '#7756ae24');
      c.fillStyle = tint;
      c.fillRect(x, axis, w, bottom - axis);
    }
    const band = c.createLinearGradient(0, axis - 10, 0, axis + 10);
    band.addColorStop(0, '#a97fff00');
    band.addColorStop(0.45, '#b08dff65');
    band.addColorStop(0.55, '#8efcea59');
    band.addColorStop(1, '#a97fff00');
    c.fillStyle = band;
    c.fillRect(x, axis - 10, w, 20);
    c.strokeStyle = '#e1d8ff';
    line(c, x, axis + 0.5, x + w, axis + 0.5);
    c.strokeStyle = '#c6a5ff59';
    for (let dx = 12; dx < w - 8; dx += 20) {
      const offset = 3 + Math.sin(dx / 11 + seconds * 3) * 2;
      line(c, x + dx, axis - offset, x + dx + 6, axis - offset);
      line(c, x + dx, axis + offset, x + dx + 6, axis + offset);
    }
    c.restore();
  }

  entity(c, entity, seconds, world) {
    const [x, y, w, h] = pixels(entity);
    const props = entity.props || {};
    if (this.app.patterns && entity.type === 'slick') return;
    if (!this.app.whitebox && !this.app.packs.overrides?.[entity.type]) {
      if (entity.type === 'slick' && pixel.pixelsReady()) return;
      if (pixel.drawProp(c, entity, seconds, x, y, w, h)) return;
      if (entity.type === 'water' && pixel.fluid(c, x, y, w, h, seconds, false)) return;
      if (
        ['checkpoint', 'spirit'].includes(entity.type) &&
        !(props.state === 'corrupt' && this.app.packs.overrides?.checkpoint_corrupt)
      ) {
        if (
          pixel.prop(
            c,
            props.state === 'corrupt' ? 'altar_blood' : 'altar_white',
            Math.floor(seconds * 3) % 2,
            x,
            y + h - w,
            w,
            w,
          )
        ) {
          if (props.ability)
            pixel.spirit(c, props.ability, 'idle', seconds, x + w - 2, y + h - 20, 20, 20);
          return;
        }
      }
      if (entity.type === 'whale_head') {
        pixel.whale(
          c,
          { ...entity, w: w / SIZE, h: h / SIZE, facing: props.dir === 'left' ? -1 : 1 },
          seconds,
        );
        return;
      }
      if (
        entity.type === 'spirit_echo' &&
        pixel.spirit(c, props.ability, 'hold_boss', seconds, x, y, w, h)
      )
        return;
      if (
        entity.type === 'spawn' &&
        !world &&
        !this.app.packs.overrides?.hippo_idle &&
        pixel.animation(c, 'hippo_base_sheet', 'idle', seconds, x, y, w, h)
      )
        return;
    }
    switch (entity.type) {
      case 'spawn':
        if (!world) this.sprite(c, 'hippo_idle', x, y, w, h) || this.token(c, entity, x, y, w, h);
        return;
      case 'mirror_line':
        this.mirror(c, x, y, w, seconds);
        return;
      case 'teeth':
        this.teeth(c, entity, seconds);
        return;
      case 'spike': {
        const rotation =
          { up: 0, right: Math.PI / 2, down: Math.PI, left: -Math.PI / 2 }[props.dir] ?? 0;
        const quarterTurn = props.dir === 'left' || props.dir === 'right';
        const [sw, sh] = quarterTurn ? [h, w] : [w, h];
        c.save();
        c.translate(x + w / 2, y + h / 2);
        c.rotate(rotation);
        this.sprite(c, 'spike', -sw / 2, -sh / 2, sw, sh) ||
          this.token(c, entity, -sw / 2, -sh / 2, sw, sh);
        c.restore();
        return;
      }
      case 'exit':
        this.sprite(c, 'exit', x, y, w, h, { native: true }) || this.token(c, entity, x, y, w, h);
        return;
      case 'gate': {
        const remaining = h * (1 - (entity.open || 0));
        c.fillStyle = '#9fc2d33d';
        c.fillRect(x, y, w, 2);
        if (remaining <= 0.01) return;
        c.save();
        c.beginPath();
        c.rect(x, y, w, remaining);
        c.clip();
        for (let dy = remaining - SIZE; dy > -SIZE; dy -= SIZE) {
          this.sprite(c, 'gate', x, y + dy, w, SIZE) || this.token(c, entity, x, y + dy, w, SIZE);
        }
        c.restore();
        return;
      }
      case 'pressure_plate': {
        const key = entity.active ? 'pressure_plate_on' : 'pressure_plate';
        if (!this.sprite(c, key, x, y, w, h)) this.token(c, entity, x, y + h - 5, w, 5);
        if (entity.active) {
          const fill = entity.pressed ? 1 : Math.min(1, entity.timer / (props.delay || 1));
          c.fillStyle = '#1a2836';
          c.fillRect(x, y + h - 7, w, 3);
          c.fillStyle = '#b8ff9e';
          c.fillRect(x, y + h - 7, w * fill, 2);
        }
        return;
      }
      case 'float_platform':
        if (this.sprite(c, entity.type, x, y, w, h, { align: 'top', stretchX: true })) return;
        c.fillStyle = '#73585a';
        c.fillRect(x, y, w, Math.min(6, h));
        c.fillStyle = '#efc092';
        c.fillRect(x, y, w, 2);
        for (let dx = 4; dx < w - 2; dx += 9) c.fillRect(x + dx, y + 3, 2, 2);
        return;
      case 'bone_plug': {
        const shake =
          Math.sin(seconds * 105) *
          (entity.shake ? (3 * entity.shake) / 0.36 : entity.pull ? 1 : 0);
        const [dx, dy] = entity.shakeDir || [1, 0];
        const offsetX = entity.shake ? dx * shake : shake;
        const offsetY = entity.shake ? dy * shake : 0;
        this.sprite(c, entity.type, x + offsetX, y + offsetY, w, h) ||
          this.token(c, entity, x + offsetX, y + offsetY, w, h);
        if (entity.pull) {
          const cx = x + w / 2;
          const cy = y - 7;
          c.save();
          c.lineWidth = 1.5;
          c.strokeStyle = '#1d3347';
          ellipse(c, cx, cy, 5, 5);
          c.stroke();
          c.strokeStyle = '#81ffed';
          c.beginPath();
          c.arc(
            cx,
            cy,
            5,
            -TAU / 4,
            -TAU / 4 + TAU * Math.min(1, entity.pull / physics.octopus.plugHoldSeconds),
          );
          c.stroke();
          c.restore();
        }
        return;
      }
      case 'candle':
        this.sprite(c, entity.type, x, y, w, h) || this.token(c, entity, x, y, w, h);
        if (props.lit) this.flame(c, x + w / 2, y + h * 0.19, seconds);
        return;
      case 'salt_block':
        c.save();
        c.globalAlpha *= Math.max(0, 1 - (entity.dissolve || 0) / 0.4);
        this.sprite(c, entity.type, x, y, w, h) || this.token(c, entity, x, y, w, h);
        c.restore();
        return;
      default: {
        const key = props.state === 'corrupt' ? 'checkpoint_corrupt' : entity.type;
        this.sprite(c, key, x, y, w, h) || this.token(c, entity, x, y, w, h);
      }
    }
  }

  token(c, entity, x, y, w, h) {
    c.fillStyle = colors[entity.type] || '#ffb4df';
    if (entity.type === 'spike') {
      c.beginPath();
      c.moveTo(x, y + h);
      c.lineTo(x + w / 2, y + h * 0.25);
      c.lineTo(x + w, y + h);
      c.fill();
    } else {
      c.fillRect(x + 1, y + 1, Math.max(1, w - 2), Math.max(1, h - 2));
    }
  }

  flame(c, x, y, time) {
    const glow = c.createRadialGradient(x, y, 1, x, y, 17);
    glow.addColorStop(0, '#ffe4aaba');
    glow.addColorStop(1, '#ff982700');
    c.fillStyle = glow;
    c.fillRect(x - 17, y - 17, 34, 34);
    c.fillStyle = '#ffcd74';
    c.fillRect(Math.round(x) - 1, Math.round(y) - 2, 3, 4 + Math.round(Math.sin(time * 19)));
    c.fillStyle = '#fff5c9';
    c.fillRect(Math.round(x), Math.round(y), 1, 2);
  }

  tentacles(c, p, contact, seconds) {
    const [x, y, w, h] = pixels(p);
    const cx = x + w / 2;
    const cy = y + h / 2;
    let tx = cx;
    let ty = cy;
    if (p.cling?.axis === 'x') tx += p.cling.direction * (w / 2 + 1);
    else if (p.cling) ty = y - 1;
    else {
      const [left, top, width, height] = pixels(contact);
      tx = Math.max(left + 2, Math.min(left + width - 2, cx));
      ty = Math.max(top + 2, Math.min(top + height - 2, cy));
    }
    const length = Math.max(1, Math.hypot(tx - cx, ty - cy));
    const nx = (cy - ty) / length;
    const ny = (tx - cx) / length;
    const strands = [
      [-1, '#be6bd9'],
      [1, '#ffd0ee'],
      [0, '#ec99dc'],
    ];
    c.save();
    c.lineJoin = 'bevel';
    for (const [strand, color] of strands) {
      const point = (t) => {
        const sway = Math.sin(t * Math.PI) * (strand * 3 + Math.sin(seconds * 14 + strand) * 2);
        return [
          Math.round(cx + (tx - cx) * t + nx * (strand * 1.7 + sway)),
          Math.round(cy + (ty - cy) * t + ny * (strand * 1.7 + sway)),
        ];
      };
      c.strokeStyle = color;
      c.lineWidth = 1.6;
      c.beginPath();
      c.moveTo(...point(0));
      for (let i = 1; i <= 8; i++) c.lineTo(...point(i / 8));
      c.stroke();
      c.fillStyle = '#ffe1f6';
      for (const t of [0.52, 0.77, 1]) {
        ellipse(c, ...point(t), t === 1 ? 1.4 : 0.75, t === 1 ? 1.4 : 0.75);
        c.fill();
      }
    }
    c.restore();
  }

  avatar(c, p, stretch = 0, alpha = 1) {
    const [x, y, w, h] = pixels(p);
    const size = SIZE * p.puff;
    c.save();
    c.translate(x + w / 2, y + h);
    c.scale(p.facing * (1 + stretch), 1 - stretch);
    c.globalAlpha *= alpha;
    if (alpha < 1)
      c.filter = 'grayscale(1) sepia(1) hue-rotate(115deg) saturate(2.2) brightness(1.8)';
    const key = p.puff > 1.22 ? 'puffer' : 'hippo_idle';
    if (!this.sprite(c, key, -size / 2, -size, size, size)) {
      c.fillStyle = alpha < 1 ? '#a5fff6' : key === 'puffer' ? '#ffd797' : '#82efb6';
      ellipse(c, 0, -size / 2, size * 0.49, size * 0.47);
      c.fill();
      c.fillStyle = '#1d2738';
      c.fillRect(2, -size * 0.67, 2, 2);
    }
    c.restore();
  }

  player(c, world) {
    const p = world.player;
    const [x, y, w, h] = pixels(p);
    const cx = x + w / 2;
    const floor = y + h;
    const size = SIZE * p.puff;
    const contact =
      p.cling || p.pullBox || world.plugs.find((plug) => plug.pull > 0 && !plug.removed);
    if (contact) this.tentacles(c, p, contact, world.time);
    for (let i = p.trail.length - 1; i >= 1; i--) {
      c.save();
      c.globalAlpha *= 0.42 - i * 0.09;
      const ghost = p.trail[i];
      if (
        this.app.whitebox ||
        this.app.packs.overrides?.[p.inflated ? 'puffer' : 'hippo_idle'] ||
        !pixel.player(c, { ...p, ...ghost }, world.time)
      )
        this.avatar(c, ghost);
      c.restore();
    }
    const pose = p.pose;
    const envelope = Math.max(0, (pose?.until - world.time || 0) / 0.15);
    if (
      this.app.whitebox ||
      this.app.packs.overrides?.[p.inflated ? 'puffer' : 'hippo_idle'] ||
      !pixel.player(c, p, world.time, { hat: p.hatOn })
    )
      this.avatar(c, p, envelope * (pose?.kind === 'side' ? 0.27 : -0.24));

    if (world.abilities.shrimp) {
      const glow = p.airShot ? '#82fff0' : '#858999';
      c.save();
      c.shadowBlur = p.airShot ? 7 : 0;
      c.shadowColor = glow;
      c.strokeStyle = glow;
      ellipse(c, cx + 7, floor - size - 4, 2.6, 2.6);
      if (p.airShot) {
        c.fillStyle = glow;
        c.fill();
      }
      c.stroke();
      c.restore();
    }
  }

  effect(c, effect) {
    if (!this.app.whitebox && pixel.pixelEffect(c, effect)) return;
    const { kind, age, duration, color } = effect;
    const t = age / duration;
    const x = effect.x * SIZE;
    const y = effect.y * SIZE;
    c.save();
    c.globalAlpha = 1 - t;
    c.strokeStyle = color;
    c.fillStyle = color;
    if (kind === 'trace') {
      line(c, effect.origin.x * SIZE, effect.origin.y * SIZE, x, y);
    } else if (kind === 'ripple') {
      c.lineWidth = 0.8;
      for (const [offset, tint] of [
        [0, color],
        [3, '#c291ff'],
      ]) {
        c.strokeStyle = tint;
        ellipse(c, x, y, 3 + t * 14 + offset, 1 + t * 2 + offset * 0.25);
        c.stroke();
      }
    } else if (kind === 'flash') {
      c.globalAlpha *= 0.47;
      c.fillRect(x, y, effect.w * SIZE, effect.h * SIZE);
      c.strokeRect(x + 0.5, y + 0.5, effect.w * SIZE - 1, effect.h * SIZE - 1);
    } else if (kind === 'stream') {
      c.globalAlpha *= 0.55;
      for (const offset of [-2, 2]) {
        line(
          c,
          x - effect.vy * offset,
          y + effect.vx * offset,
          x - effect.vx * (5 + t * 7) - effect.vy * offset,
          y - effect.vy * (5 + t * 7) + effect.vx * offset,
        );
      }
    } else if (kind === 'ring') {
      const radius = 2 + t * (effect.soft ? 9 : 17);
      ellipse(c, x, y, radius, radius);
      c.stroke();
    } else {
      for (let i = 0; i < 9; i++) {
        const theta = i * 2.39996;
        const dx = Math.cos(theta) * (4 + i) * t * 1.5;
        const dy =
          kind === 'bubbles'
            ? -age * (10 + i * 3)
            : kind === 'dust'
              ? -Math.abs(Math.sin(theta)) * t * 6
              : Math.sin(theta) * (4 + i) * t * 1.5 + t * t * 8;
        if (kind === 'bubbles') {
          ellipse(c, x + dx, y + dy, 1 + (i % 3), 1 + (i % 3));
          c.stroke();
        } else {
          c.fillRect(Math.round(x + dx), Math.round(y + dy), 2, 2);
        }
      }
    }
    c.restore();
  }

  guides(c, room) {
    const { app } = this;
    c.lineWidth = 1 / app.view.zoom;
    if (app.grid) {
      c.strokeStyle = '#dae0f01c';
      c.beginPath();
      for (let x = 0; x <= room.cols; x++) {
        c.moveTo(x * SIZE, 0);
        c.lineTo(x * SIZE, room.rows * SIZE);
      }
      for (let y = 0; y <= room.rows; y++) {
        c.moveTo(0, y * SIZE);
        c.lineTo(room.cols * SIZE, y * SIZE);
      }
      c.stroke();
    }
    const spawn = app.rulers && room.entities.find((entity) => entity.type === 'spawn');
    if (!spawn) return;
    for (const [n, color] of [
      [3, '#e7e3a3'],
      [6, '#f99f86'],
      [8, '#8dd8f6'],
      [10, '#a99bff'],
    ]) {
      const y = (spawn.y + 1 - n) * SIZE;
      c.strokeStyle = color;
      c.setLineDash([4, 3]);
      line(c, 0, y, room.cols * SIZE, y);
      c.setLineDash([]);
      c.fillStyle = color;
      c.font = '7px sans-serif';
      c.fillText(n + ' 格', 3, y - 2);
    }
  }

  selection(c, width, height) {
    const { room, selected: item, view } = this.app;
    const x = view.x + (room.worldX + item.x) * SIZE * view.zoom;
    const y = view.y + (room.worldY + item.y) * SIZE * view.zoom;
    const [w, h] = dimensions(item).map((n) => n * SIZE * view.zoom);
    if (x > width || y > height || x + w < 0 || y + h < 0) return;
    c.strokeStyle = '#77f6ba';
    c.lineWidth = 1;
    c.strokeRect(x, y, w, h);
    if (resizable(item)) {
      c.fillStyle = '#172b29';
      c.fillRect(x + w - 5, y + h - 5, 10, 10);
      c.fillStyle = '#77f6ba';
      c.fillRect(x + w - 4, y + h - 4, 8, 8);
    }
  }
}