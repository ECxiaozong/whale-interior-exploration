import { isCampaign } from './campaign-schema.js';
import { History, roomBottom, roomRight, validateStructure, withWorldLayout } from './schema.js';
import { AssetLibrary } from './packs.js';
import { Renderer } from './renderer.js';
import { Editor } from './editor.js';
import { Play } from './play.js';
import { UI } from './ui.js';
import { AudioPack } from './audio-pack.js';
import { loadCopy } from './requiem-i18n.js';
import { loadPixels } from './pixel-art.js';
import { SIZE } from './autotile.js';
import { ATLAS_PROTOCOL, AtlasV2Bridge } from './atlas-v2.js';

class App {
  constructor() {
    this.canvas = document.querySelector('#canvas');
    this.view = { x: 0, y: 0, zoom: 2 };
    this.patterns = false;
    try { this.patterns = localStorage.getItem('whaleforge-patterns') === 'on'; } catch {}
    this.grid = true;
    this.rulers = false;
    this.history = new History();
    this.overview = false;
    this.sfx = new AudioPack();
    this.packs = new AssetLibrary();
    this.selected = null;
    this.params = new URLSearchParams(location.search);
    this.atlasActive = typeof window.LivingAtlasWidget?.send === 'function';
    this.whitebox = this.params.get('whitebox') === '1' || this.params.get('pack') === 'whitebox';
    if (this.params.get('embed') === '1') document.body.classList.add('embed');
  }
  setPatterns(enabled) {
    this.patterns = enabled;
    try { localStorage.setItem('whaleforge-patterns', enabled ? 'on' : 'off'); } catch {}
    this.ui?.patternLabels();
  }
  get room() {
    return this.project?.rooms.find((r) => r.id === this.roomId);
  }
  async init() {
    const embedded = this.atlasActive || this.params.get('embed') === '1';
    const legacyRoom = /^room_0[1-5]_/.test(this.params.get('room') || '');
    const full = this.params.get('adventure') === '1' || !legacyRoom;
    const adventure = full && !embedded && !this.params.has('open');
    const source = this.params.get('open') || (full
      ? 'samples/whale-requiem-full.whaleforge.json'
      : 'samples/whale-starter.whaleforge.json');
    let p;
    if (!this.atlasActive && !this.params.has('open')) {
      try {
        p = JSON.parse(localStorage.getItem(full ? 'whaleforge-campaign-editor' : 'whaleforge-project'));
        if (validateStructure(p).length || (full && !isCampaign(p))) p = null;
      } catch {
        p = null;
      }
    }
    if (!p) {
      const res = await fetch(source);
      if (!res.ok) throw Error(`无法加载工程：${source}`);
      p = await res.json();
    }
    let errors = validateStructure(p);
    if (errors.length) throw Error(errors.join('；'));
    this.project = withWorldLayout(p);
    this.roomId = this.params.get('room') || p.rooms[0].id;
    if (!this.room) this.roomId = p.rooms[0].id;
    await Promise.all([this.packs.load(), loadPixels(), loadCopy()]);
    this.play = new Play(this);
    this.renderer = new Renderer(this.canvas, this);
    this.editor = new Editor(this);
    this.ui = new UI(this);
    this.atlasV2 = new AtlasV2Bridge(this);
    this.ui.update();
    this.fit();
    window.addEventListener('resize', () => this.fit());
    window.addEventListener('message', (e) => this.message(e));
    const bridge = window.LivingAtlasWidget;
    const handler = (msg) => this.atlasMessage(msg);
    window.addEventListener('message', (e) => {
      // The native bridge also reposts every callback into its own window.
      if (e.source === window && bridge?.version === ATLAS_PROTOCOL && bridge.onMessage) return;
      if (e.source === window.parent || e.source === null) handler(e.data);
    });
    bridge?.onMessage?.(handler);
    if (adventure && this.params.get('mode') !== 'edit' && isCampaign(this.project)) await this.openCampaign();
    document.documentElement.dataset.ready = 'true';
    this.notify('ready', { room: this.roomId, project: this.project.name });
    bridge?.send?.({ protocol: ATLAS_PROTOCOL, type: 'ready' });
  }
  async loadSample(path, { openAdventure = false } = {}) {
    const res = await fetch(path);
    if (!res.ok) throw Error(`无法加载工程：${path}`);
    const p = await res.json();
    const errors = validateStructure(p);
    if (errors.length) throw Error(errors.join('；'));
    this.project = withWorldLayout(p);
    this.history = new History();
    this.overview = false;
    this.roomId = this.project.rooms[0].id;
    this.selected = null;
    if (this.play.active) this.play.toggle();
    this.fit();
    this.updateUI();
    if (openAdventure && isCampaign(this.project)) await this.openCampaign();
  }
  async openCampaign(preview = false) {
    if (this.openingAdventure || this.adventure?.open) return;
    this.openingAdventure = true;
    try {
      const { Adventure } = await import('./campaign-ui.js');
      this.adventure ??= new Adventure(this.sfx, this.packs.images);
      this.adventure.whitebox = this.whitebox;
      this.adventure.patterns = this.patterns;
      this.adventure.onPatterns = (enabled) => this.setPatterns(enabled);
      this.adventure.onView = (value) => {
        this.whitebox = value;
        document.querySelector('#whitebox').checked = value;
        this.notify('whitebox', { whitebox: value });
      };
      this.adventure.onLeave = (roomId) => {
        this.setRoom(roomId);
        this.ui.update();
        this.canvas.focus();
      };
      await this.adventure.start(this.project, preview ? this.roomId : null);
    } catch (error) {
      this.toast('无法开始冒险 · ' + error.message);
      console.error(error);
    } finally {
      this.openingAdventure = false;
    }
  }
  fit({ animate = false } = {}) {
    if (!this.room) return;
    const rooms = this.overview ? this.project.rooms : [this.room];
    const x = Math.min(...rooms.map((room) => room.worldX)) * SIZE;
    const y = Math.min(...rooms.map((room) => room.worldY)) * SIZE;
    const width = Math.max(...rooms.map(roomRight)) * SIZE - x;
    const height = Math.max(...rooms.map(roomBottom)) * SIZE - y;
    const { clientWidth: w, clientHeight: h } = this.canvas;
    const padX = this.atlasV2?.isInline ? 12 : 64;
    const padY = this.atlasV2?.isInline ? 12 : 70;
    const maximum = this.overview ? 1.5 : 4;
    const zoom = Math.max(
      this.overview ? 0.01 : 0.25,
      Math.min(maximum, (w - padX) / width, (h - padY) / height),
    );
    const target = {
      x: (w - width * zoom) / 2 - x * zoom,
      y: (h - height * zoom) / 2 - y * zoom,
      zoom,
    };
    this.camera = animate ? { from: { ...this.view }, target, start: performance.now() } : null;
    if (!animate) Object.assign(this.view, target);
    this.ui?.updateCanvasControls();
  }
  updateCamera(time) {
    if (!this.camera) return;
    const { from, target, start } = this.camera;
    const progress = Math.max(0, Math.min(1, (time - start) / 220));
    const eased = 1 - (1 - progress) ** 3;
    for (const key of ['x', 'y', 'zoom'])
      this.view[key] = from[key] + (target[key] - from[key]) * eased;
    if (progress === 1) this.camera = null;
    this.ui?.updateCanvasControls();
  }
  panCanvas(dx, dy) {
    this.camera = null;
    this.view.x += dx;
    this.view.y += dy;
  }
  zoomCanvas(factor, x = this.canvas.clientWidth / 2, y = this.canvas.clientHeight / 2) {
    this.camera = null;
    const view = this.view;
    const minimum = this.overview ? 0.05 : 0.25;
    const zoom = Math.max(minimum, Math.min(6, view.zoom * factor));
    view.x = x - ((x - view.x) * zoom) / view.zoom;
    view.y = y - ((y - view.y) * zoom) / view.zoom;
    view.zoom = zoom;
    this.ui?.updateCanvasControls();
  }
  setOverview(active) {
    if (this.overview === active || (active && this.play.active)) return;
    this.editor.cancelDrag();
    this.overview = active;
    this.renderer.pointer.inside = false;
    this.fit({ animate: true });
    this.updateUI();
    this.canvas.focus({ preventScroll: true });
  }
  setRoom(id, spawnId, { keepView = false, seamless = false } = {}) {
    if (!this.project.rooms.some((r) => r.id === id)) return;
    this.editor?.cancelDrag();
    this.roomId = id;
    this.selected = null;
    this.renderer.pointer.inside = false;
    if (!keepView) this.overview = false;
    if (this.play.active && !seamless) this.play.reset(spawnId);
    if (!keepView) this.fit({ animate: true });
    this.updateUI();
    this.notify('room', { room: id });
    this.atlasV2?.emitRoomChanged(id);
  }
  updateUI() {
    this.ui?.update();
  }
  changed() {
    clearTimeout(this.timer);
    this.timer = setTimeout(() => {
      try {
        if (!this.atlasActive)
          localStorage.setItem(isCampaign(this.project) ? 'whaleforge-campaign-editor' : 'whaleforge-project', JSON.stringify(this.project));
      } catch (e) {
        document.querySelector('#status').textContent = '自动保存失败，请手动保存工程';
      }
      this.updateUI();
      this.notify('change', { room: this.roomId });
    }, 250);
  }
  restore(p) {
    if (!p) return;
    this.editor?.cancelDrag();
    this.project = withWorldLayout(p);
    if (!this.room) this.roomId = p.rooms[0].id;
    this.selected = null;
    if (this.play.active) this.play.reset();
    this.changed();
    this.updateUI();
  }
  applySyncedProject(project) {
    if (this.atlasActive) return false;
    this.history.push(this.project);
    this.restore(project);
    this.fit();
    return true;
  }
  notify(event, payload) {
    if (window.parent !== window)
      window.parent.postMessage({ source: 'whaleforge', event, ...payload }, '*');
  }
  atlasMessage(msg) {
    if (msg?.protocol !== ATLAS_PROTOCOL) return;
    if (msg.type === 'saved') {
      if (this.atlasActive) this.toast(msg.ok ? '已保存回画板' : '保存失败，请重试');
      return;
    }
    if (this.atlasV2?.handleMessage(msg)) return;
    if (msg.type !== 'init') return;
    this.atlasActive = true;
    clearTimeout(this.timer);
    document.body.classList.add('embed', 'atlas-widget');
    this.ui.setDrawer('syncDrawer', 'syncBtn', false);
    const publishDialog = this.ui.syncPanel?.publishDialog;
    if (publishDialog?.open) publishDialog.close();
    const content = msg.content ?? msg.file?.content;
    let project = this.project;
    try {
      if (content != null && content !== '') {
        project = typeof content === 'string' ? JSON.parse(content) : structuredClone(content);
        const errors = validateStructure(project);
        if (errors.length) throw Error(errors.join('；'));
      }
    } catch (error) {
      this.toast(`无法打开画板工程：${error.message}`);
      return;
    }
    if (project !== this.project) {
      this.history = new History();
      this.project = withWorldLayout(project);
    }
    this.atlasV2?.handleInitMeta(msg);
    const { room, mode } = msg.params ?? {};
    const targetMode = mode ?? (this.atlasV2?.isInline ? 'play' : undefined);
    const current = this.room ? this.roomId : project.rooms[0].id;
    this.atlasV2.runSilently(() => {
      if (this.overview) this.setOverview(false);
      this.setRoom(project.rooms.some(({ id }) => id === room) ? room : current);
      if (['play', 'edit'].includes(targetMode) && (targetMode === 'play') !== this.play.active)
        this.play.toggle();
    });
    if (msg.focusTarget) this.atlasV2.focusTarget(msg.focusTarget);
    this.fit();
  }
  exportRoomThumbnail(scale = 3, room = this.room) {
    const width = room.cols * SIZE;
    const height = room.rows * SIZE;
    const renderScale = Math.min(scale, 4096 / Math.max(width, height));
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, Math.round(width * renderScale));
    canvas.height = Math.max(1, Math.round(height * renderScale));
    const context = canvas.getContext('2d');
    context.imageSmoothingEnabled = false;
    context.scale(canvas.width / width, canvas.height / height);
    this.renderer.roomArt(context, room, 0.8);
    return canvas.toDataURL('image/png');
  }
  async saveToAtlas() {
    const msg = this.atlasV2.buildSavePayload();
    const bridge = window.LivingAtlasWidget;
    if (typeof bridge?.send === 'function') {
      await bridge.send(msg);
      if (bridge.version === ATLAS_PROTOCOL && bridge.onMessage) return;
    } else {
      window.parent.postMessage(msg, '*');
    }
    this.toast('已保存回画板');
  }
  toast(text) {
    const toast = document.querySelector('#toast');
    toast.textContent = text;
    clearTimeout(this.toastTimer);
    this.toastTimer = setTimeout(() => {
      toast.textContent = '';
    }, 3000);
  }
  message(e) {
    if (e.source !== window.parent || !e.data || e.data.source !== 'whaleforge-host') return;
    const m = e.data;
    if (m.action === 'setRoom') this.setRoom(m.room);
    if (m.action === 'getProject') this.notify('project', { project: this.project });
    if (
      m.action === 'setMode' &&
      ['play', 'edit'].includes(m.mode) &&
      (m.mode === 'play') !== this.play.active
    )
      this.play.toggle();
  }
}
if (
  typeof document !== 'undefined' &&
  typeof window !== 'undefined' &&
  typeof Image !== 'undefined'
) {
  const app = new App();
  window.whaleForge = app;
  app.init().catch((e) => {
    console.error(e);
    document.querySelector('#status').textContent = e.message;
  });
}
