import { SIZE } from './autotile.js';

export const ATLAS_PROTOCOL = 'atlas-widget-v1';

const KIND_LABELS = {
  question: '疑问',
  risk: '风险',
  approved: '已确认',
  todo: '待处理',
  issue: '问题',
  note: '批注',
};

function toNum(v) {
  if (v === null || v === undefined || v === '') return NaN;
  const n = Number(v);
  return Number.isFinite(n) ? n : NaN;
}

function normalizeMark(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const id = raw.id ?? raw.markId;
  if (!id) return null;
  const anchor = raw.anchor && typeof raw.anchor === 'object' ? { ...raw.anchor } : null;
  return {
    id: String(id),
    kind: String(raw.kind ?? 'note'),
    note: String(raw.note ?? raw.text ?? raw.body ?? ''),
    targetTitle: String(raw.targetTitle ?? raw.target_title ?? raw.targetExcerpt ?? raw.target_excerpt ?? ''),
    regionTitle: String(raw.regionTitle ?? raw.region_title ?? ''),
    resolved: Boolean(raw.resolved ?? raw.status === 'resolved'),
    resolution: raw.resolution ?? null,
    anchor,
    room: anchor?.room ?? raw.room ?? raw.roomId ?? raw.params?.room ?? null,
    entityId: anchor?.entityId ?? raw.entityId ?? raw.entity_id ?? null,
  };
}

export class AtlasV2Bridge {
  constructor(app) {
    this.app = app;
    this.presentation = 'modal';
    this.hostTheme = null;
    this.cardKey = null;
    this.cardKeysByRoom = null;
    this.marks = [];
    this.marksOpen = false;
    this.suppressRoomEmit = false;
    this.lastSentRoom = null;
    this.bindUI();
  }

  get isInline() {
    return this.presentation === 'inline';
  }

  get isWorkspace() {
    return this.presentation === 'workspace';
  }

  send(msg) {
    const bridge = window.LivingAtlasWidget;
    if (typeof bridge?.send === 'function') {
      return bridge.send(msg);
    }
    if (window.parent && window.parent !== window) {
      window.parent.postMessage(msg, '*');
    }
    return undefined;
  }

  hasNativeReplyChannel() {
    const bridge = window.LivingAtlasWidget;
    return typeof bridge?.send === 'function' && bridge.version === ATLAS_PROTOCOL && Boolean(bridge.onMessage);
  }

  bindUI() {
    const btn = document.querySelector('#atlasMarksBtn');
    const closeBtn = document.querySelector('#closeAtlasMarks');
    const form = document.querySelector('#atlasMarkForm');
    if (btn) btn.onclick = () => this.toggleMarksPopover(!this.marksOpen);
    if (closeBtn) closeBtn.onclick = () => this.toggleMarksPopover(false);
    if (form) {
      form.onsubmit = async (e) => {
        e.preventDefault();
        const input = document.querySelector('#atlasMarkInput');
        const kindSel = document.querySelector('#atlasMarkKind');
        const text = input?.value?.trim();
        if (!text) return;
        await this.createMark(text, kindSel?.value || 'question');
        if (input) input.value = '';
      };
    }
  }

  applyPresentation(presentation) {
    this.presentation =
      presentation === 'inline'
        ? 'inline'
        : presentation === 'workspace'
          ? 'workspace'
          : String(presentation || 'modal');
    document.body.classList?.toggle?.('atlas-inline', this.isInline);
    document.body.classList?.toggle?.('atlas-workspace', this.isWorkspace);
    if (this.isInline) this.toggleMarksPopover(false);
  }

  applyHostTheme(theme) {
    this.hostTheme = theme ?? null;
    const isLight =
      theme === 'light' ||
      (theme &&
        typeof theme === 'object' &&
        (theme.appearance === 'light' || theme.mode === 'light' || theme.scheme === 'light' || theme.isDark === false));
    document.body.dataset.hostTheme = isLight ? 'light' : 'dark';
    document.body.classList?.toggle?.('atlas-theme-light', Boolean(isLight));
    if (theme && typeof theme === 'object' && document.documentElement?.style?.setProperty) {
      const surface = theme.surfaceBg ?? theme.surface;
      const border = theme.brass ?? theme.border;
      if (typeof theme.accent === 'string' && theme.accent)
        document.documentElement.style.setProperty('--atlas-accent', theme.accent);
      if (typeof surface === 'string' && surface)
        document.documentElement.style.setProperty('--atlas-surface', surface);
      if (typeof theme.ink === 'string' && theme.ink)
        document.documentElement.style.setProperty('--atlas-ink', theme.ink);
      if (typeof border === 'string' && border)
        document.documentElement.style.setProperty('--atlas-border', border);
    }
  }

  handleInitMeta(msg) {
    this.cardKey = msg.cardKey ?? msg.card?.key ?? msg.key ?? null;
    this.cardKeysByRoom = msg.cardKeysByRoom ?? msg.roomCardKeys ?? null;
    if (msg.presentation !== undefined) this.applyPresentation(msg.presentation);
    if (msg.hostTheme !== undefined) this.applyHostTheme(msg.hostTheme);
    if (Array.isArray(msg.marks)) this.setMarks(msg.marks);
    else this.renderMarksUI();
  }

  handleMessage(msg) {
    if (msg?.protocol !== ATLAS_PROTOCOL) return false;
    if (msg.type === 'focusTarget') {
      this.focusTarget(msg.match ?? msg.target ?? msg);
      return true;
    }
    if (msg.type === 'roomChanged') {
      const targetRoom = msg.room ?? msg.roomId ?? msg.params?.room;
      if (targetRoom && targetRoom !== this.app.roomId) {
        this.runSilently(() => this.app.setRoom(targetRoom));
      }
      return true;
    }
    if (msg.type === 'marks' || msg.type === 'marksUpdated') {
      if (Array.isArray(msg.marks)) this.setMarks(msg.marks);
      return true;
    }
    if (msg.type === 'markCreated') {
      this.onMarkCreated(msg);
      return true;
    }
    if (msg.type === 'markResolved') {
      this.onMarkResolved(msg);
      return true;
    }
    if (msg.type === 'themeChanged' || msg.type === 'hostTheme') {
      this.applyHostTheme(msg.hostTheme ?? msg.theme);
      return true;
    }
    if (msg.type === 'presentationChanged') {
      this.applyPresentation(msg.presentation);
      this.app.fit();
      return true;
    }
    return false;
  }

  runSilently(fn) {
    this.suppressRoomEmit = true;
    try {
      fn();
    } finally {
      this.suppressRoomEmit = false;
      this.lastSentRoom = this.app.roomId;
    }
  }

  emitRoomChanged(roomId) {
    if (!this.app.atlasActive || this.suppressRoomEmit || !roomId) return;
    if (this.lastSentRoom === roomId) return;
    this.lastSentRoom = roomId;
    const room = this.app.project?.rooms?.find((r) => r.id === roomId);
    this.send({
      protocol: ATLAS_PROTOCOL,
      type: 'roomChanged',
      room: roomId,
      roomId,
      roomName: room?.name ?? roomId,
      params: { room: roomId, mode: this.app.play?.active ? 'play' : 'edit' },
    });
  }

  buildSavePayload() {
    const app = this.app;
    const thumbnailDataUrl = app.exportRoomThumbnail(3, app.room);
    const thumbnailsByRoom = {};
    for (const room of app.project?.rooms ?? []) {
      thumbnailsByRoom[room.id] = room.id === app.roomId ? thumbnailDataUrl : app.exportRoomThumbnail(2, room);
    }
    const payload = {
      protocol: ATLAS_PROTOCOL,
      type: 'save',
      content: JSON.stringify(app.project, null, 2),
      thumbnailDataUrl,
      thumbnailsByRoom,
      params: { room: app.roomId, mode: app.play.active ? 'play' : 'edit' },
    };
    if (this.cardKey || this.cardKeysByRoom) {
      const thumbnailsByKey = {};
      if (this.cardKey) thumbnailsByKey[this.cardKey] = thumbnailDataUrl;
      if (this.cardKeysByRoom && typeof this.cardKeysByRoom === 'object') {
        for (const [roomId, key] of Object.entries(this.cardKeysByRoom)) {
          if (key && thumbnailsByRoom[roomId]) thumbnailsByKey[key] = thumbnailsByRoom[roomId];
        }
      }
      if (Object.keys(thumbnailsByKey).length) payload.thumbnailsByKey = thumbnailsByKey;
    }
    return payload;
  }

  inferRoomForMark(mark) {
    const rooms = this.app.project?.rooms ?? [];
    if (mark.room && rooms.some((r) => r.id === mark.room)) return mark.room;
    const hay = `${mark.targetTitle} ${mark.note} ${mark.regionTitle}`.toLowerCase();
    for (const room of rooms) {
      if (hay.includes(room.id.toLowerCase()) || (room.name && hay.includes(room.name.toLowerCase()))) {
        return room.id;
      }
    }
    return null;
  }

  focusTarget(target) {
    if (!target) return;
    const app = this.app;
    const t = typeof target === 'string' ? { room: target } : target;
    const roomId = t.room ?? t.roomId ?? t.params?.room;
    const mode = t.mode ?? t.params?.mode;
    this.runSilently(() => {
      if (roomId && app.project?.rooms?.some((r) => r.id === roomId)) {
        if (app.overview) app.setOverview(false);
        app.setRoom(roomId);
      }
      if (['play', 'edit'].includes(mode) && (mode === 'play') !== app.play.active) {
        app.play.toggle();
      }
    });
    const entityId = t.entityId ?? t.entity;
    let focusX = toNum(t.x ?? t.col);
    let focusY = toNum(t.y ?? t.row);
    if (entityId && app.room?.entities) {
      const entity = app.room.entities.find((e) => e.id === entityId);
      if (entity) {
        app.selected = entity;
        focusX = entity.x + (entity.w ?? 1) / 2;
        focusY = entity.y + (entity.h ?? 1) / 2;
        app.updateUI();
      }
    }
    if (Number.isFinite(focusX) && Number.isFinite(focusY) && app.room) {
      const worldPx = (app.room.worldX + focusX) * SIZE;
      const worldPy = (app.room.worldY + focusY) * SIZE;
      const w = app.canvas.clientWidth || 800;
      const h = app.canvas.clientHeight || 600;
      const zoom = Math.max(app.view.zoom, 2);
      app.camera = {
        from: { ...app.view },
        target: { x: w / 2 - worldPx * zoom, y: h / 2 - worldPy * zoom, zoom },
        start: performance.now(),
      };
    }
    if (t.label || t.note) app.toast(`已定位：${String(t.label ?? t.note).slice(0, 28)}`);
    else if (Number.isFinite(focusX) && Number.isFinite(focusY))
      app.toast(`已定位至 ${app.room?.name ?? app.roomId} (${focusX}, ${focusY})`);
  }

  currentAnchor() {
    const app = this.app;
    const room = app.room;
    let x = room ? Math.round(room.cols / 2) : 0;
    let y = room ? Math.round(room.rows / 2) : 0;
    if (app.play?.active && app.play?.player && room) {
      x = Math.round(app.play.player.x - room.worldX);
      y = Math.round(app.play.player.y - room.worldY);
    } else if (app.selected && Number.isFinite(app.selected.x) && Number.isFinite(app.selected.y)) {
      x = Math.round(app.selected.x);
      y = Math.round(app.selected.y);
    }
    return { room: app.roomId, x, y };
  }

  async createMark(text, kind = 'question', anchor = this.currentAnchor()) {
    const clean = String(text ?? '').trim();
    if (!clean) return;
    const allowedKind = ['question', 'risk', 'todo', 'approved'].includes(kind) ? kind : 'question';
    await this.send({
      protocol: ATLAS_PROTOCOL,
      type: 'createMark',
      kind: allowedKind,
      text: clean,
      anchor,
    });
    if (!this.hasNativeReplyChannel()) {
      this.onMarkCreated({
        ok: true,
        mark: { id: `local-${Date.now()}`, kind: allowedKind, text: clean, resolved: false, anchor },
      });
    }
  }

  onMarkCreated(msg) {
    if (msg.ok === false) {
      this.app.toast(msg.message || '创建画布批注失败');
      return;
    }
    const created = normalizeMark(msg.mark);
    if (created && !this.marks.some((m) => m.id === created.id)) {
      this.marks.unshift(created);
    }
    this.renderMarksUI();
    this.app.toast('已在画布创建坐标批注');
  }

  setMarks(rawMarks) {
    this.marks = rawMarks.map(normalizeMark).filter(Boolean);
    this.renderMarksUI();
  }

  async resolveMark(markId, resolution = '已在 WhaleForge 关卡工坊处理') {
    const mark = this.marks.find((m) => m.id === markId);
    if (!mark || mark.resolved) return;
    await this.send({
      protocol: ATLAS_PROTOCOL,
      type: 'resolveMark',
      markId,
      resolution,
    });
    if (!this.hasNativeReplyChannel()) {
      this.onMarkResolved({ markId, ok: true, resolution });
    }
  }

  onMarkResolved(msg) {
    const id = String(msg.markId ?? msg.id ?? '');
    if (msg.ok === false) {
      this.app.toast('标记批注解决失败，请重试');
      return;
    }
    const mark = this.marks.find((m) => m.id === id);
    if (mark) {
      mark.resolved = true;
      mark.resolution = msg.resolution ?? mark.resolution ?? '已解决';
    }
    this.renderMarksUI();
    this.app.toast('画布批注已标记为解决');
  }

  toggleMarksPopover(open) {
    this.marksOpen = Boolean(open);
    const panel = document.querySelector('#atlasMarksPopover');
    const btn = document.querySelector('#atlasMarksBtn');
    const coord = document.querySelector('#atlasMarkAnchor');
    if (panel) panel.hidden = !this.marksOpen;
    btn?.setAttribute?.('aria-expanded', String(this.marksOpen));
    if (coord && this.marksOpen) {
      const a = this.currentAnchor();
      coord.textContent = `${a.room} @ (${a.x}, ${a.y})`;
    }
    if (this.marksOpen) this.renderMarksList();
  }

  renderMarksUI() {
    const btn = document.querySelector('#atlasMarksBtn');
    const badge = document.querySelector('#atlasMarksCount');
    if (!btn) return;
    const unresolved = this.marks.filter((m) => !m.resolved).length;
    const show = this.app.atlasActive && !this.isInline;
    btn.hidden = !show;
    if (badge) {
      badge.textContent = String(unresolved);
      badge.hidden = unresolved === 0;
    }
    if (this.marksOpen) this.renderMarksList();
  }

  renderMarksList() {
    const list = document.querySelector('#atlasMarksList');
    if (!list || typeof document.createElement !== 'function') return;
    list.innerHTML = '';
    for (const mark of this.marks) {
      const li = document.createElement('li');
      li.className = mark.resolved ? 'atlas-mark-item resolved' : 'atlas-mark-item';
      const head = document.createElement('div');
      head.className = 'atlas-mark-head';
      const kind = document.createElement('span');
      kind.className = `atlas-mark-kind kind-${mark.kind}`;
      kind.textContent = KIND_LABELS[mark.kind] ?? mark.kind;
      const target = document.createElement('strong');
      target.textContent = mark.targetTitle || mark.regionTitle || '画布批注';
      head.append?.(kind, target);
      const body = document.createElement('p');
      body.className = 'atlas-mark-note';
      body.textContent = mark.note || '（无批注正文）';
      const actions = document.createElement('div');
      actions.className = 'atlas-mark-actions';
      const inferredRoom = this.inferRoomForMark(mark);
      if (inferredRoom || mark.entityId || mark.anchor) {
        const locate = document.createElement('button');
        locate.type = 'button';
        locate.textContent = mark.anchor?.x !== undefined ? `定位 (${mark.anchor.x},${mark.anchor.y})` : '定位房间';
        locate.onclick = () => {
          this.focusTarget({
            ...(mark.anchor ?? {}),
            room: inferredRoom ?? mark.anchor?.room,
            entityId: mark.entityId,
            label: mark.targetTitle || mark.note,
          });
          this.toggleMarksPopover(false);
        };
        actions.append?.(locate);
      }
      if (!mark.resolved) {
        const resolveBtn = document.createElement('button');
        resolveBtn.type = 'button';
        resolveBtn.className = 'atlas-mark-resolve';
        resolveBtn.textContent = '✓ 解决';
        resolveBtn.onclick = () => this.resolveMark(mark.id);
        actions.append?.(resolveBtn);
      } else {
        const done = document.createElement('span');
        done.className = 'atlas-mark-done';
        done.textContent = '已解决';
        actions.append?.(done);
      }
      li.append?.(head, body, actions);
      list.append?.(li);
    }
  }
}
