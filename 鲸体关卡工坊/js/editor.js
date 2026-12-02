import {
  clone,
  containsCell,
  createDeco,
  createEntity,
  dimensions,
  roomsOverlap,
  TYPES,
} from './schema.js';
import { SIZE } from './autotile.js';
import { snapRoom } from './overview.js';
const inside = (item, rect) => {
  const [w, h] = dimensions(item);
  return (
    item.x >= rect.x &&
    item.y >= rect.y &&
    item.x + w <= rect.x + rect.w &&
    item.y + h <= rect.y + rect.h
  );
};

export const resizable = (entity) => ['acid', 'wind'].includes(entity?.type);

export class Editor {
  constructor(app) {
    this.a = app;
    this.canvas = app.canvas;
    this.tool = 'brush';
    this.item = 'S';
    this.space = false;
    this.drag = null;
    this.gesture = null;
    this.pinch = null;
    this.lastScreen = null;
    this.selection = null;
    this.clipboard = null;
    this.bind();
  }
  screenPoint(event) {
    const { left, top } = this.canvas.getBoundingClientRect();
    return { x: event.clientX - left, y: event.clientY - top };
  }
  worldPoint(event) {
    const { x, y } = this.screenPoint(event);
    const { view } = this.a;
    return { x: (x - view.x) / view.zoom / SIZE, y: (y - view.y) / view.zoom / SIZE };
  }
  point(event) {
    const { x, y } = this.worldPoint(event);
    return { x: x - this.a.room.worldX, y: y - this.a.room.worldY };
  }
  roomAtPointer(event) {
    const { x, y } = this.worldPoint(event);
    const { room, project } = this.a;
    return containsCell(room, x, y)
      ? room
      : project.rooms.findLast((candidate) => containsCell(candidate, x, y));
  }
  updateRoomDrag(event) {
    const drag = this.drag;
    const dx = event.clientX - drag.x;
    const dy = event.clientY - drag.y;
    if (!drag.preview && Math.hypot(dx, dy) < 3) return;
    const { room, others } = drag;
    const zoom = this.a.view.zoom;
    drag.preview = snapRoom(
      room,
      others,
      room.worldX + dx / (SIZE * zoom),
      room.worldY + dy / (SIZE * zoom),
      zoom,
    );
    drag.blocked = others.some((other) => roomsOverlap(drag.preview, other));
  }
  setTile(x, y, ch) {
    const r = this.a.room;
    x = Math.floor(x);
    y = Math.floor(y);
    if (x < 0 || y < 0 || x >= r.cols || y >= r.rows) return;
    const row = r.terrain[y];
    r.terrain[y] = row.slice(0, x) + ch + row.slice(x + 1);
  }
  paint(p, erase) {
    const x = Math.floor(p.x),
      y = Math.floor(p.y);
    if (erase || this.tool === 'eraser' || 'SH-B'.includes(this.item)) {
      this.setTile(x, y, erase || this.tool === 'eraser' ? '.' : this.item);
      return;
    }
    const o = this.placement(x, y);
    if (!o) return;
    (TYPES[this.item] ? this.a.room.entities : this.a.room.decos).push(o);
    this.a.selected = o;
    this.a.updateUI();
  }
  placement(x, y) {
    const room = this.a.room;
    const bounds = { x: 0, y: 0, w: room.cols, h: room.rows };
    if (!inside({ x, y }, bounds)) return null;
    const item = TYPES[this.item]
      ? createEntity(this.item, x, y, room)
      : createDeco(this.item, x, y);
    return inside(item, bounds) ? item : null;
  }
  setTool(tool) {
    this.tool = tool;
    if (tool !== 'marquee') this.selection = null;
  }
  rect(start, end) {
    const { cols, rows } = this.a.room;
    const bound = (value, size) => Math.max(0, Math.min(size - 1, Math.floor(value)));
    const x = bound(Math.min(start.x, end.x), cols);
    const y = bound(Math.min(start.y, end.y), rows);
    return {
      x,
      y,
      w: bound(Math.max(start.x, end.x), cols) - x + 1,
      h: bound(Math.max(start.y, end.y), rows) - y + 1,
    };
  }
  preview() {
    const { pointer } = this.a.renderer;
    const p = { x: pointer.x / 16, y: pointer.y / 16 };
    const { room } = this.a;
    const { x, y } = { x: Math.floor(p.x), y: Math.floor(p.y) };
    if (this.drag?.kind === 'marquee') return { selection: this.rect(this.drag.start, p) };
    if (this.selection) return { selection: this.selection };
    if (this.drag?.kind === 'rect')
      return { tiles: this.rect(this.drag.start, p), tile: this.drag.erase ? '.' : this.item };
    if (this.drag?.kind === 'room') return {};
    if (!pointer.inside || !inside({ x, y }, { x: 0, y: 0, w: room.cols, h: room.rows })) return {};
    if (this.tool === 'eraser') return { tiles: { x, y, w: 1, h: 1 }, tile: '.' };
    if (!['brush', 'rect', 'fill'].includes(this.tool) || this.drag?.kind === 'pan') return {};
    if ('SH-B'.includes(this.item)) {
      return { tiles: { x, y, w: 1, h: 1 }, tile: this.drag?.erase ? '.' : this.item };
    }
    const cached = this.previewItem;
    if (cached?.room === room && cached.x === x && cached.y === y && cached.type === this.item)
      return { item: cached.item };
    const item = this.placement(x, y);
    this.previewItem = { room, x, y, type: this.item, item };
    return { item };
  }
  copy() {
    const r = this.a.room;
    const box = this.selection;
    if (!box) return false;
    const relative = (item) => ({ ...clone(item), x: item.x - box.x, y: item.y - box.y });
    this.clipboard = {
      roomId: r.id,
      terrain: r.terrain.slice(box.y, box.y + box.h).map((row) => row.slice(box.x, box.x + box.w)),
      entities: r.entities.filter((item) => inside(item, box)).map(relative),
      decos: r.decos.filter((item) => inside(item, box)).map(relative),
      w: box.w,
      h: box.h,
    };
    return true;
  }
  paste() {
    const data = this.clipboard;
    const { pointer } = this.a.renderer;
    const room = this.a.room;
    const x = Math.floor(pointer.x / 16);
    const y = Math.floor(pointer.y / 16);
    if (!data || !pointer.inside || !room.terrain[y]?.[x]) return false;
    const w = Math.min(data.w, room.cols - x);
    const h = Math.min(data.h, room.rows - y);
    const bounds = { x: 0, y: 0, w, h };
    const ids = new Map();
    const copied = (item) => {
      const id = `${item.type}_${crypto.randomUUID().slice(0, 8)}`;
      ids.set(item.id, id);
      return { ...clone(item), id, x: item.x + x, y: item.y + y };
    };
    const entities = data.entities.filter((item) => inside(item, bounds)).map(copied);
    const decos = data.decos.filter((item) => inside(item, bounds)).map(copied);
    for (const item of entities) {
      const props = item.props;
      if (item.type === 'exit' && props?.toRoom === data.roomId && ids.has(props.toSpawnId)) {
        props.toRoom = room.id;
        props.toSpawnId = ids.get(props.toSpawnId);
      }
    }
    this.a.history.push(this.a.project);
    for (let i = 0; i < h; i++) {
      const row = room.terrain[y + i];
      room.terrain[y + i] = row.slice(0, x) + data.terrain[i].slice(0, w) + row.slice(x + w);
    }
    room.entities.push(...entities);
    room.decos.push(...decos);
    this.tool = 'marquee';
    this.selection = { x, y, w, h };
    this.a.selected = null;
    this.a.changed();
    this.a.updateUI();
    return true;
  }
  clearSelection() {
    const box = this.selection;
    const { room, project, selected } = this.a;
    if (!box && !selected) return false;
    this.a.history.push(project);
    if (box) {
      for (let y = box.y; y < box.y + box.h; y++) {
        const row = room.terrain[y];
        room.terrain[y] = row.slice(0, box.x) + '.'.repeat(box.w) + row.slice(box.x + box.w);
      }
    }
    const remove = (item) => (box ? inside(item, box) : item === selected);
    const spawns = new Set(
      room.entities.filter((item) => item.type === 'spawn' && remove(item)).map((item) => item.id),
    );
    room.entities = room.entities.filter((item) => !remove(item));
    room.decos = room.decos.filter((item) => !remove(item));
    if (spawns.size) {
      for (const other of project.rooms) {
        for (const item of other.entities) {
          if (
            item.type === 'exit' &&
            item.props?.toRoom === room.id &&
            spawns.has(item.props.toSpawnId)
          )
            item.props.toSpawnId = '';
        }
      }
    }
    this.a.selected = null;
    this.a.changed();
    this.a.updateUI();
    return true;
  }
  fill(p, ch) {
    const r = this.a.room,
      x = Math.floor(p.x),
      y = Math.floor(p.y),
      old = r.terrain[y]?.[x];
    if (!old || old === ch) return;
    let stack = [[x, y]];
    while (stack.length) {
      const [a, b] = stack.pop();
      if (r.terrain[b]?.[a] !== old) continue;
      this.setTile(a, b, ch);
      stack.push([a + 1, b], [a - 1, b], [a, b + 1], [a, b - 1]);
    }
  }
  hit(p) {
    const r = this.a.room;
    return [...r.decos, ...r.entities].reverse().find((item) => {
      const [w, h] = dimensions(item);
      return p.x >= item.x && p.y >= item.y && p.x < item.x + w && p.y < item.y + h;
    });
  }
  cancelDrag() {
    if (this.drag?.pointerId !== undefined && this.canvas.hasPointerCapture(this.drag.pointerId)) {
      this.canvas.releasePointerCapture(this.drag.pointerId);
    }
    this.drag = null;
    this.selection = null;
    this.space = false;
    this.canvas.style.cursor = '';
  }
  overHandle(point) {
    const item = this.a.selected;
    const reach = 7 / (16 * this.a.view.zoom);
    return (
      resizable(item) &&
      Math.abs(point.x - item.x - item.w) <= reach &&
      Math.abs(point.y - item.y - item.h) <= reach
    );
  }
  trackPointer(event) {
    this.lastScreen = this.screenPoint(event);
    const point = this.point(event);
    this.a.renderer.pointer = { x: point.x * 16, y: point.y * 16, inside: true };
    this.a.ui?.updateCanvasControls();
    return point;
  }
  gestureAnchor(event) {
    const { left, top } = this.canvas.getBoundingClientRect();
    if (
      Number.isFinite(event.clientX) &&
      Number.isFinite(event.clientY) &&
      (event.clientX !== 0 || event.clientY !== 0)
    ) {
      return { x: event.clientX - left, y: event.clientY - top };
    }
    return this.lastScreen || { x: this.canvas.clientWidth / 2, y: this.canvas.clientHeight / 2 };
  }
  bind() {
    const a = this.a,
      c = this.canvas;
    c.addEventListener('contextmenu', (e) => e.preventDefault());
    c.addEventListener('pointerdown', (e) => {
      const p = this.trackPointer(e);
      c.focus({ preventScroll: true });
      if (a.play.active || ![0, 1, 2].includes(e.button) || this.drag) return;
      const label = e.button === 0 && a.renderer.labelAt(this.screenPoint(e));
      const target = label || this.roomAtPointer(e);
      const pan = e.button === 1 || this.space || (e.button === 0 && !target);
      if (!pan && !target) return;
      a.camera = null;
      if (pan) {
        c.setPointerCapture(e.pointerId);
        this.drag = {
          kind: 'pan',
          x: e.clientX,
          y: e.clientY,
          vx: a.view.x,
          vy: a.view.y,
          pointerId: e.pointerId,
        };
        return;
      }
      const previousRoom = a.room;
      if (target !== previousRoom) a.setRoom(target.id, undefined, { keepView: true });
      if (e.button === 0 && (label || e.altKey || a.overview)) {
        c.setPointerCapture(e.pointerId);
        this.drag = {
          kind: 'room',
          room: target,
          others: a.project.rooms.filter((room) => room !== target),
          x: e.clientX,
          y: e.clientY,
          pointerId: e.pointerId,
        };
        c.style.cursor = 'grabbing';
        return;
      }
      // A tool click on a neighbor only changes focus.
      if (a.overview || target !== previousRoom) return;
      c.setPointerCapture(e.pointerId);
      if (e.button === 0 && this.tool === 'marquee') {
        this.selection = null;
        a.selected = null;
        this.drag = { kind: 'marquee', start: p, pointerId: e.pointerId };
        a.updateUI();
        return;
      }
      if (e.button === 0 && this.overHandle(p)) {
        const o = a.selected;
        a.history.push(a.project);
        this.drag = {
          kind: 'resize',
          o,
          dx: p.x - o.x - o.w,
          dy: p.y - o.y - o.h,
          pointerId: e.pointerId,
        };
        return;
      }
      const erase = e.button === 2 || this.tool === 'eraser';
      if (this.tool === 'select' && !erase) {
        const o = this.hit(p);
        a.selected = o || null;
        a.updateUI();
        if (o) {
          a.history.push(a.project);
          this.drag = { kind: 'move', o, dx: p.x - o.x, dy: p.y - o.y, pointerId: e.pointerId };
        }
        return;
      }
      if (erase && this.tool === 'select') {
        let o = this.hit(p);
        if (o) {
          a.selected = o;
          this.clearSelection();
        }
        return;
      }
      if (this.tool === 'fill' && !erase && 'SH-B'.includes(this.item)) {
        a.history.push(a.project);
        this.fill(p, this.item);
        a.changed();
        return;
      }
      if (this.tool === 'rect' && ('SH-B'.includes(this.item) || erase)) {
        this.drag = { kind: 'rect', start: p, erase, pointerId: e.pointerId };
        return;
      }
      a.history.push(a.project);
      this.paint(p, erase);
      this.drag = {
        kind: 'paint',
        erase,
        pointerId: e.pointerId,
        last: `${Math.floor(p.x)},${Math.floor(p.y)}`,
      };
      a.changed();
    });
    c.addEventListener('pointermove', (e) => {
      const p = this.trackPointer(e);
      if (a.play.active) return;
      const d = this.drag;
      if (!d) {
        const label = a.renderer.labelAt(this.screenPoint(e));
        const room = this.roomAtPointer(e);
        c.style.cursor =
          label || (room && (a.overview || e.altKey))
            ? 'grab'
            : room !== a.room && room
              ? 'pointer'
              : !a.overview && this.overHandle(p)
                ? 'nwse-resize'
                : '';
        return;
      }
      if (e.pointerId !== d.pointerId) return;
      if (d.kind === 'room') this.updateRoomDrag(e);
      if (d.kind === 'pan') {
        a.view.x = d.vx + e.clientX - d.x;
        a.view.y = d.vy + e.clientY - d.y;
        this.trackPointer(e);
      } else if (d.kind === 'paint') {
        let key = `${Math.floor(p.x)},${Math.floor(p.y)}`;
        if (key !== d.last) {
          if (d.erase || 'SH-B'.includes(this.item)) this.paint(p, d.erase);
          d.last = key;
          a.changed();
        }
      } else if (d.kind === 'move') {
        const [w, h] = dimensions(d.o);
        d.o.x = Math.max(0, Math.min(a.room.cols - w, Math.round(p.x - d.dx)));
        d.o.y = Math.max(0, Math.min(a.room.rows - h, Math.round(p.y - d.dy)));
        a.changed();
      } else if (d.kind === 'resize') {
        d.o.w = Math.max(1, Math.min(a.room.cols - d.o.x, Math.round(p.x - d.o.x - d.dx)));
        d.o.h = Math.max(1, Math.min(a.room.rows - d.o.y, Math.round(p.y - d.o.y - d.dy)));
        a.ui.syncDimensions(d.o);
        a.changed();
      }
    });
    c.addEventListener('pointerleave', () => {
      a.renderer.pointer.inside = false;
      a.ui?.updateCanvasControls();
    });
    c.addEventListener('pointercancel', () => this.cancelDrag());
    c.addEventListener('lostpointercapture', (e) => {
      if (this.drag?.pointerId === e.pointerId) this.cancelDrag();
    });
    c.addEventListener('pointerup', (e) => {
      const d = this.drag;
      if (!d || d.pointerId !== e.pointerId) return;
      if (d.kind === 'room') {
        this.updateRoomDrag(e);
        if (
          d.preview &&
          !d.blocked &&
          (d.preview.worldX !== d.room.worldX || d.preview.worldY !== d.room.worldY)
        ) {
          a.history.push(a.project);
          d.room.worldX = d.preview.worldX;
          d.room.worldY = d.preview.worldY;
          a.changed();
        }
        this.trackPointer(e);
        c.style.cursor = 'grab';
      }
      if (d?.kind === 'marquee') this.selection = this.rect(d.start, this.point(e));
      if (d?.kind === 'rect') {
        const { x, y, w, h } = this.rect(d.start, this.point(e));
        a.history.push(a.project);
        for (let row = y; row < y + h; row++)
          for (let col = x; col < x + w; col++) this.setTile(col, row, d.erase ? '.' : this.item);
        a.changed();
      }
      this.drag = null;
    });
    c.addEventListener('dblclick', (e) => {
      if (!a.overview) return;
      const room = a.renderer.labelAt(this.screenPoint(e)) || this.roomAtPointer(e);
      if (room) a.setRoom(room.id);
    });
    c.addEventListener(
      'wheel',
      (e) => {
        e.preventDefault();
        if (a.play.active || this.drag) return;
        const b = c.getBoundingClientRect();
        const scale = e.deltaMode === 1 ? 16 : e.deltaMode === 2 ? c.clientHeight : 1;
        let dx = e.deltaX * scale;
        let dy = e.deltaY * scale;
        if (e.ctrlKey || e.metaKey) {
          if (this.gesture) return;
          const clamped = Math.max(-80, Math.min(80, dy));
          a.zoomCanvas(Math.exp(-clamped * 0.01), e.clientX - b.left, e.clientY - b.top);
        } else {
          if (e.shiftKey && Math.abs(dx) < 0.01) {
            dx = dy;
            dy = 0;
          }
          a.panCanvas(-dx, -dy);
        }
        this.trackPointer(e);
      },
      { passive: false },
    );
    // Native macOS Safari / WKWebView trackpad pinch-to-zoom.
    c.addEventListener(
      'gesturestart',
      (e) => {
        e.preventDefault();
        if (a.play.active || this.drag) return;
        this.gesture = { scale: e.scale || 1 };
      },
      { passive: false },
    );
    c.addEventListener(
      'gesturechange',
      (e) => {
        e.preventDefault();
        if (a.play.active || this.drag || !this.gesture) return;
        const scale = e.scale || 1;
        const factor = scale / this.gesture.scale;
        this.gesture.scale = scale;
        if (!Number.isFinite(factor) || factor <= 0) return;
        const anchor = this.gestureAnchor(e);
        a.zoomCanvas(factor, anchor.x, anchor.y);
      },
      { passive: false },
    );
    const endGesture = (e) => {
      e.preventDefault();
      this.gesture = null;
    };
    c.addEventListener('gestureend', endGesture, { passive: false });
    // Two-finger touch pinch + pan fallback for touchscreens / touch bridges.
    const touchMetrics = (touches) => {
      const [t0, t1] = touches;
      const cx = (t0.clientX + t1.clientX) / 2;
      const cy = (t0.clientY + t1.clientY) / 2;
      const dist = Math.hypot(t1.clientX - t0.clientX, t1.clientY - t0.clientY);
      return { cx, cy, dist };
    };
    c.addEventListener(
      'touchstart',
      (e) => {
        if (a.play.active || e.touches.length !== 2) return;
        e.preventDefault();
        this.cancelDrag();
        this.pinch = touchMetrics(e.touches);
      },
      { passive: false },
    );
    c.addEventListener(
      'touchmove',
      (e) => {
        if (a.play.active || !this.pinch || e.touches.length !== 2) return;
        e.preventDefault();
        const next = touchMetrics(e.touches);
        const b = c.getBoundingClientRect();
        a.panCanvas(next.cx - this.pinch.cx, next.cy - this.pinch.cy);
        if (this.pinch.dist > 8 && next.dist > 8) {
          a.zoomCanvas(next.dist / this.pinch.dist, next.cx - b.left, next.cy - b.top);
        }
        this.pinch = next;
      },
      { passive: false },
    );
    const endPinch = (e) => {
      if (e.touches.length < 2) this.pinch = null;
    };
    c.addEventListener('touchend', endPinch);
    c.addEventListener('touchcancel', endPinch);
    window.addEventListener('keydown', (e) => {
      if (
        a.play.active ||
        e.target.closest?.('dialog,#syncDrawer,input,select,textarea,[contenteditable]')
      )
        return;
      const key = e.key.toLowerCase();
      if (e.metaKey || e.ctrlKey) {
        if (key === '=' || key === '+') {
          e.preventDefault();
          a.zoomCanvas(1.25);
          return;
        }
        if (key === '-' || key === '_') {
          e.preventDefault();
          a.zoomCanvas(1 / 1.25);
          return;
        }
        if (key === '0') {
          e.preventDefault();
          a.fit({ animate: true });
          return;
        }
        if (!a.overview && ((key === 'c' && this.copy()) || (key === 'v' && this.paste())))
          e.preventDefault();
        return;
      }
      if (key === 'o' && !e.repeat && !e.altKey) {
        a.setOverview(!a.overview);
        return;
      }
      if (e.code === 'Space' && !e.target.closest?.('button')) {
        e.preventDefault();
        this.space = true;
      }
      if (a.overview) return;
      const tool = { v: 'select', b: 'brush', u: 'rect', g: 'fill', e: 'eraser', m: 'marquee' }[
        key
      ];
      if (tool && !e.altKey) {
        this.setTool(tool);
        a.updateUI();
      }
      if (e.key === 'Escape') this.selection = null;
      if ((e.key === 'Delete' || e.key === 'Backspace') && this.clearSelection())
        e.preventDefault();
    });
    window.addEventListener('blur', () => {
      this.space = false;
    });
    window.addEventListener('keyup', (e) => {
      if (e.code === 'Space') this.space = false;
    });
  }
}
