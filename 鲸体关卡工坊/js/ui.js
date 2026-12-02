import * as pixel from './pixel-art.js';
import { tr, t, locale, toggleLocale, setLocale, languageControls } from './requiem-i18n.js';
import { CAMPAIGN_TYPES, isCampaign } from './campaign-schema.js';
import {
  DECOS,
  roomsOverlap,
  TYPES,
  validate,
  validateStructure,
  withWorldLayout,
} from './schema.js';
import {
  createRoom,
  resizeRoom,
  deleteRoom,
  roomTemplates,
  roomFile,
  mergeRoomFiles,
} from './rooms.js';
import { drawTile, slots } from './autotile.js';
import { exportGodot } from './godot.js';
import { SyncPanel } from './sync-ui.js';
const $ = (s) => document.querySelector(s);
const escape = (s) =>
  String(s ?? '').replace(
    /[&<>"']/g,
    (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c],
  );
const sourceLabels = { ooo: 'Öoo 临摹', ai: 'AI 占位', art: '正式美术' };
export function download(name, data) {
  const blob =
    data instanceof Blob
      ? data
      : new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' });
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = name;
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
export class UI {
  constructor(a) {
    this.a = a;
    this.hud = $('#playHud');
    this.airShot = $('#airShot');
    this.playTip = $('#playTip');
    this.zoomLevel = $('#zoomLevel');
    this.pointerPosition = $('#pointerPosition');
    if (!a.atlasActive) this.syncPanel = new SyncPanel(a);
    this.bind();
    this.thumbs = new Map();
    a.packs.addEventListener('change', () => {
      this.thumbs.clear();
      this.update();
    });
  }
  thumb(slot) {
    if (this.thumbs.has(slot)) return this.thumbs.get(slot);
    const { packs } = this.a;
    const tile = Object.keys(slots).find((char) => slots[char] === slot);
    const img = packs.images[slot];
    let markup;
    const canvas = document.createElement('canvas');
    canvas.width = canvas.height = 32;
    const c = canvas.getContext('2d');
    c.imageSmoothingEnabled = false;
    let hasPixel = false;
    if (!packs.overrides[slot]) {
      if (tile) {
        c.save?.();
        c.scale(2, 2);
        hasPixel = pixel.wall(
          c,
          0,
          0,
          pixel.materialAt((x, y) => (x === 0 && y === 0 ? tile : '.'), []),
        );
        c.restore?.();
      } else if (slot === 'hippo_idle')
        hasPixel = pixel.animation(c, 'hippo_base_sheet', 'idle', 0, 0, 0, 32, 32);
      else if (slot === 'checkpoint') hasPixel = pixel.prop(c, 'altar_white', 0, 0, 0, 32, 32);
      else hasPixel = pixel.drawProp(c, { type: slot }, 0, 0, 0, 32, 32);
    }
    if (hasPixel || tile || img) {
      if (!hasPixel && tile) {
        c.scale(2, 2);
        drawTile(c, packs, { terrain: [tile] }, 0, 0, tile);
      } else if (!hasPixel) {
        const crop = packs.source(slot) === 'ooo' && packs.manifest.slots[slot]?.studyCrop;
        const [x, y, w, h] = crop || [0, 0, img.width, img.height];
        const scale = Math.min(32 / w, 32 / h);
        c.drawImage(
          img,
          x,
          y,
          w,
          h,
          Math.round((32 - w * scale) / 2),
          Math.round((32 - h * scale) / 2),
          Math.round(w * scale),
          Math.round(h * scale),
        );
      }
      markup = `<img src="${canvas.toDataURL()}" alt="">`;
    } else {
      markup = `<span>${{ wind: '≋', acid: '≈', mirror_line: '≍' }[slot] || '◆'}</span>`;
    }
    this.thumbs.set(slot, markup);
    return markup;
  }
  bind() {
    const a = this.a;
    $('#room').onclick = (e) => {
      const tab = e.target.closest('[data-room]');
      if (!tab) return;
      a.setRoom(tab.dataset.room);
      a.canvas.focus({ preventScroll: true });
    };
    $('#editorLanguage').onclick = $('#playLanguage').onclick = () => {
      toggleLocale();
      this.update();
      a.canvas.focus({ preventScroll: true });
    };
    document.querySelectorAll?.('[data-locale]').forEach((select) => {
      select.onchange = () => {
        setLocale(select.value);
        this.update();
        a.canvas.focus({ preventScroll: true });
      };
    });
    $('#patterns').onclick = () => {
      a.setPatterns(!a.patterns);
      a.canvas.focus({ preventScroll: true });
    };
    $('#campaignGo').onclick = () => {
      a.sfx.unlock();
      if (isCampaign(a.project)) a.openCampaign();
      else
        a.loadSample('samples/whale-requiem-full.whaleforge.json', { openAdventure: true }).catch(
          (err) => a.toast(`无法切换完整版 · ${err.message}`),
        );
    };
    $('#starterGo').onclick = (e) => {
      if (!a.atlasActive) return;
      e.preventDefault();
      a.loadSample('samples/whale-starter.whaleforge.json').catch((err) =>
        a.toast(`无法切换 5 房示范 · ${err.message}`),
      );
    };
    $('#overview').onclick = () => a.setOverview(!a.overview);
    $('#sound').onclick = () => {
      a.sfx.toggle();
      this.updateSound();
      a.canvas.focus({ preventScroll: true });
    };
    $('#templateOptions').innerHTML = Object.entries(roomTemplates)
      .map(
        ([id, template]) => `
      <label class="template-option">
        <input name="template" type="radio" value="${id}">
        <span class="template-preview" aria-hidden="true">${template.icon}</span>
        <span>${template.name}</span>
      </label>`,
      )
      .join('');
    $('#roomTemplates').onchange = (event) => this.setTemplate(event.target.value);
    $('#whitebox').checked = a.whitebox;
    $('#whitebox').onchange = (event) => {
      a.whitebox = event.target.checked;
      a.notify('whitebox', { whitebox: a.whitebox });
      a.canvas.focus({ preventScroll: true });
    };
    $('#addRoom').onclick = () => this.openRoomDialog('add');
    $('#resizeRoom').onclick = () => this.openRoomDialog('resize');
    $('#deleteRoom').onclick = () => {
      if (a.project.rooms.length <= 1) return;
      const id = a.roomId;
      const incoming = a.project.rooms
        .flatMap((room) => (room.id === id ? [] : room.entities))
        .filter((entity) => entity.type === 'exit' && entity.props?.toRoom === id).length;
      const links = incoming ? `\n有 ${incoming} 个出口会断开连接。` : '';
      if (!confirm(`删除「${a.room.name}」及其中的地形、实体和装饰？${links}`)) return;
      a.history.push(a.project);
      deleteRoom(a.project, id);
      a.setRoom(a.project.rooms[0].id);
      a.changed();
    };
    $('#exportRoom').onclick = () => download(`${a.roomId}.room.json`, roomFile(a.room));
    $('#mergeRooms').onclick = () => $('#fileRooms').click();
    $('#fileRooms').onchange = async ({ target }) => {
      const files = Array.from(target.files);
      target.value = '';
      if (!files.length) return;
      try {
        const parsed = await Promise.all(
          files.map(async (file) => {
            try {
              return { name: file.name, data: JSON.parse(await file.text()) };
            } catch {
              throw Error(`无法读取 ${file.name}，请重新导出该房间`);
            }
          }),
        );
        const project = mergeRoomFiles(a.project, parsed);
        a.history.push(a.project);
        a.restore(project);
        a.toast(`已合并 ${files.length} 间房`);
      } catch (error) {
        a.toast(`合并失败：${error.message}`);
      }
    };
    $('#cancelRoom').onclick = () => $('#roomDialog').close();
    $('#roomForm').onsubmit = (event) => this.submitRoom(event);
    $('#exportGodot').onclick = async () => {
      try {
        download('whale_godot.zip', await exportGodot(a.project));
        alert(
          '已下载关卡 JSON 和加载脚本。含贴图的完整目录可用 tools/whaleforge export-godot 导出。',
        );
      } catch (error) {
        alert(`Godot 导出失败：${error.message}`);
      }
    };
    this.hud.querySelectorAll('[data-ability]').forEach((input) => {
      input.onchange = () => {
        a.play.abilities[input.dataset.ability] = input.checked;
        a.canvas.focus({ preventScroll: true });
        this.updateHud();
      };
    });
    $('#editMode').onclick = () => {
      if (a.play.active) a.play.toggle();
      if (a.overview) a.setOverview(false);
    };
    $('#playMode').onclick = () => {
      a.play.toggle();
    };
    $('#grid').onchange = (e) => (a.grid = e.target.checked);
    $('#rulers').onchange = (e) => (a.rulers = e.target.checked);
    $('#fit').onclick = () => a.fit({ animate: true });
    $('#zoomOut').onclick = () => a.zoomCanvas(1 / 1.25);
    $('#zoomIn').onclick = () => a.zoomCanvas(1.25);
    $('#assetsBtn').onclick = () => {
      const opening = $('#assetDrawer').hidden;
      if (opening) this.setDrawer('syncDrawer', 'syncBtn', false);
      this.setDrawer('assetDrawer', 'assetsBtn', opening);
      if (opening) this.slots();
    };
    $('#closeDrawer').onclick = () => {
      this.setDrawer('assetDrawer', 'assetsBtn', false);
      $('#assetsBtn').focus();
    };
    $('#syncBtn').onclick = () => {
      if (!this.syncPanel || a.atlasActive) return;
      const opening = $('#syncDrawer').hidden;
      if (opening) this.setDrawer('assetDrawer', 'assetsBtn', false);
      this.setDrawer('syncDrawer', 'syncBtn', opening);
      if (opening) {
        this.syncPanel.opened();
        $('#closeSyncDrawer').focus({ preventScroll: true });
      }
    };
    $('#closeSyncDrawer').onclick = () => {
      this.setDrawer('syncDrawer', 'syncBtn', false);
      $('#syncBtn').focus({ preventScroll: true });
    };
    $('#undo').onclick = () => a.restore(a.history.undo(a.project));
    $('#redo').onclick = () => a.restore(a.history.redo(a.project));
    $('#save').onclick = () => {
      if (!a.atlasActive)
        download(
          isCampaign(a.project)
            ? 'whale-requiem-full.whaleforge.json'
            : 'whale-starter.whaleforge.json',
          a.project,
        );
      else a.saveToAtlas().catch(() => a.toast('保存失败，请重试'));
    };
    $('#open').onclick = () => $('#fileOpen').click();
    $('#fileOpen').onchange = async (e) => {
      try {
        const p = JSON.parse(await e.target.files[0].text());
        const errors = validateStructure(p);
        if (errors.length) throw Error(errors.join('\n'));
        a.history.push(a.project);
        a.restore(p);
        a.setRoom(p.rooms[0].id);
      } catch (err) {
        alert(`无法打开工程：${err.message}`);
      }
      e.target.value = '';
    };
    $('#exportPack').onclick = async () =>
      download('whale.whaleforge-assets.json', await a.packs.export());
    $('#importPack').onclick = () => $('#filePack').click();
    $('#filePack').onchange = async (e) => {
      try {
        await a.packs.import(JSON.parse(await e.target.files[0].text()));
      } catch (err) {
        alert(`无法导入覆盖包：${err.message}`);
      }
      e.target.value = '';
    };
    window.addEventListener(
      'keydown',
      (e) => {
        if (e.key !== 'Escape' || $('#roomDialog').open || $('#syncPublishDialog').open) return;
        const sync = !$('#syncDrawer').hidden && Boolean(this.syncPanel);
        if (!sync && $('#assetDrawer').hidden) return;
        const trigger = sync ? 'syncBtn' : 'assetsBtn';
        const drawerId = sync ? 'syncDrawer' : 'assetDrawer';
        const focused = $(`#${drawerId}`).contains(document.activeElement);
        this.setDrawer(drawerId, trigger, false);
        if (focused) $(`#${trigger}`).focus({ preventScroll: true });
        e.preventDefault();
        e.stopImmediatePropagation();
      },
      true,
    );
    window.addEventListener('keydown', (e) => {
      if (a.atlasActive && (e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 's') {
        e.preventDefault();
        if (!e.repeat) $('#save').click();
        return;
      }
      if (e.target.closest?.('input,select,textarea,[contenteditable]') || $('#roomDialog').open)
        return;
      if (e.code === 'KeyC' && !e.repeat && !e.metaKey && !e.ctrlKey && !e.altKey &&
          !e.target.closest?.('dialog, #syncDrawer')) {
        e.preventDefault();
        $('#patterns').click();
      }
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'z') {
        e.preventDefault();
        a.restore(e.shiftKey ? a.history.redo(a.project) : a.history.undo(a.project));
      }
    });
  }
  setDrawer(id, trigger, open) {
    $(`#${id}`).hidden = !open;
    $(`#${trigger}`).setAttribute('aria-expanded', String(open));
    if (!open && id === 'syncDrawer') this.syncPanel?.maskToken(true);
  }
  openRoomDialog(action) {
    const room = this.a.room;
    const form = $('#roomForm');
    const adding = action === 'add';
    this.roomAction = action;
    $('#roomDialogTitle').textContent = adding ? '新建房间' : '调整房间尺寸';
    $('#submitRoom').textContent = adding ? '新建房间' : '保存尺寸';
    $('#roomNameField').hidden = !adding;
    form.roomName.disabled = !adding;
    form.roomName.value = adding ? `房间 ${this.a.project.rooms.length + 1}` : room.name;
    $('#roomTemplates').hidden = !adding;
    if (adding) {
      form.querySelector('[value="blank"]').checked = true;
      this.setTemplate('blank');
    } else {
      for (const field of ['cols', 'rows']) {
        form[field].min = 1;
        form[field].value = room[field];
      }
    }
    $('#roomError').hidden = true;
    $('#roomDialog').showModal();
    (adding ? form.roomName : form.cols).focus();
    if (adding) form.roomName.select();
  }
  setTemplate(id) {
    const { size, min } = roomTemplates[id];
    const form = $('#roomForm');
    ['cols', 'rows'].forEach((field, i) => {
      form[field].min = min[i];
      form[field].value = size[i];
    });
  }
  submitRoom(event) {
    event.preventDefault();
    const a = this.a;
    const { roomName, cols, rows } = event.currentTarget;
    const [w, h] = [cols.valueAsNumber, rows.valueAsNumber];
    try {
      if (this.roomAction === 'add') {
        const name = roomName.value.trim();
        if (!name) throw Error('请输入房名');
        const room = createRoom(name, w, h, event.currentTarget.elements.template.value);
        a.history.push(a.project);
        a.project = withWorldLayout({ ...a.project, rooms: [...a.project.rooms, room] });
        a.setRoom(room.id);
      } else if (w !== a.room.cols || h !== a.room.rows) {
        const room = resizeRoom(a.room, w, h);
        if (a.project.rooms.some((other) => other !== a.room && roomsOverlap(room, other)))
          throw Error('改尺寸后会与其他房间重叠，请先移动房间');
        a.history.push(a.project);
        a.project.rooms[a.project.rooms.indexOf(a.room)] = room;
        a.setRoom(room.id);
      }
      $('#roomDialog').close();
      a.changed();
    } catch (error) {
      $('#roomError').textContent = error.message;
      $('#roomError').hidden = false;
    }
  }
  update() {
    const a = this.a,
      r = a.room;
    if (!r) return;
    document.querySelectorAll?.('[data-zh][data-en]').forEach((el) => {
      el.textContent = tr(el.dataset.zh, el.dataset.en);
    });
    document.documentElement.lang = locale.replace('_', '-');
    languageControls(document);
    this.patternLabels();
    for (const id of ['editorLanguage', 'playLanguage']) {
      const button = $('#' + id);
      button.textContent = locale === 'en' ? '中' : 'EN';
      button.setAttribute('aria-label', t('ui.language'));
    }
    const roomButtons = a.project.rooms
      .map(
        (q) =>
          `<button class="room-tab" data-room="${escape(q.id)}" aria-pressed="${q.id === r.id}" title="${escape(tr(q.name))}">${escape(tr(q.name))}</button>`,
      )
      .join('');
    if (this.roomButtons !== roomButtons) {
      this.roomButtons = roomButtons;
      $('#room').innerHTML = roomButtons;
      $('#room [aria-pressed="true"]')?.scrollIntoView({ block: 'nearest', inline: 'nearest' });
    }
    const slotNames = Object.keys(a.packs.manifest.slots);
    const art = slotNames.filter((key) => a.packs.source(key) === 'art').length;
    const ai = slotNames.filter((key) => a.packs.source(key) === 'ai').length;
    $('#assetsBtn').innerHTML =
      `🎨 ${tr('素材', 'Assets')} <small>${ai} AI / ${art} ${tr('美术', 'art')}</small>`;
    this.updateSound();
    $('#campaignGo').textContent = isCampaign(a.project)
      ? tr('继续冒险', 'Adventure')
      : tr('▶ 鲸魂曲完整版', '▶ Requiem');
    $('#starterGo').hidden = !isCampaign(a.project);
    $('#playMode').title = isCampaign(a.project)
      ? tr(
          '从本房试玩，三能力开放，使用独立临时进度',
          'Preview this room with all abilities and a separate save',
        )
      : tr('试玩示范', 'Play demo');
    $('#addRoom').disabled = a.play.active;
    $('#resizeRoom').disabled = a.play.active;
    $('#deleteRoom').disabled = a.play.active || a.project.rooms.length <= 1;
    $('#mergeRooms').disabled = a.play.active;
    $('#overview').disabled = a.play.active;
    $('#overview').setAttribute('aria-pressed', String(a.overview));
    $('#roomTitle').textContent = a.overview ? tr('大地图总览', 'World map') : tr(r.name);
    $('#dimensions').textContent = a.overview
      ? `${a.project.rooms.length} 间房`
      : `${r.cols} × ${r.rows}`;
    $('#playMode').setAttribute('aria-pressed', String(a.play.active));
    $('#editMode').setAttribute('aria-pressed', String(!a.play.active));
    $('#status').textContent = a.play.active
      ? ''
      : a.overview
        ? '拖动房间移动 · 双击房间返回编辑'
        : a.editor.tool === 'marquee'
          ? '拖拽框选 · ⌘/Ctrl+C 复制 · ⌘/Ctrl+V 粘贴 · Delete 清空'
          : tr(
              '拖动房名或 Alt 拖动房间 · Shift+Tab 从鼠标格试玩',
              'Drag the room label or Alt-drag the room · Shift+Tab to play from the pointer',
            );
    document.body.classList.toggle('playing', a.play.active);
    document.body.classList.toggle('overview', a.overview);
    a.canvas.setAttribute('aria-label', a.overview ? '总览画布' : '世界地图画布');
    $('.sidebar').inert = a.play.active || a.overview;
    $('#inspector').inert = a.play.active || a.overview;
    this.updateCanvasControls();
    this.hud.hidden = !a.play.active;
    this.updateHud();
    $('#tools').innerHTML = [
      ['select', '↖', '选择', 'V'],
      ['brush', '✎', '画笔', 'B'],
      ['rect', '□', '矩形', 'U'],
      ['fill', '▨', '填充', 'G'],
      ['eraser', '◩', '橡皮', 'E'],
      ['marquee', '⛶', '框选', 'M'],
    ]
      .map(
        ([id, icon, title, key]) =>
          `<button data-tool="${id}" aria-pressed="${a.editor.tool === id}" title="${tr(title)} · ${key}"><i aria-hidden="true">${icon}</i><span>${tr(title)}</span><kbd>${key}</kbd></button>`,
      )
      .join('');
    $('#tools')
      .querySelectorAll('button')
      .forEach(
        (b) =>
          (b.onclick = () => {
            a.editor.setTool(b.dataset.tool);
            a.canvas.focus({ preventScroll: true });
            this.update();
          }),
      );
    const groups = [
      [
        '地形',
        [
          ['S', '软肉壁', 'soft_wall'],
          ['H', '硬骨壁', 'hard_wall'],
          ['-', '单向台', 'oneway'],
          ['B', '脆岩', 'breakable'],
        ],
      ],
      [
        '机关与实体',
        Object.entries(TYPES)
          .filter(([key]) => isCampaign(a.project) || !Object.hasOwn(CAMPAIGN_TYPES, key))
          .map(([k, v]) => [k, v[0], k === 'spawn' ? 'hippo_idle' : k]),
      ],
      [
        '氛围装饰',
        Object.entries(DECOS).map(([k, v]) => [k, v, k === 'deco_candle' ? 'candle' : k]),
      ],
    ];
    $('#palette').innerHTML = groups
      .map(([title, items]) => {
        const buttons = items.map(([key, name, slot]) => {
          const active = a.editor.item === key ? 'active' : '';
          return `<button class="palette-item ${active}" data-item="${key}" aria-pressed="${Boolean(active)}" title="${escape(tr(name))}">
          <span class="thumb">${this.thumb(slot)}</span>
          <span>${escape(tr(name))}</span>
        </button>`;
        });
        return `<div class="group-title">${tr(title)}</div>
        <div class="palette-grid">${buttons.join('')}</div>`;
      })
      .join('');
    $('#palette')
      .querySelectorAll('button')
      .forEach(
        (b) =>
          (b.onclick = () => {
            a.editor.item = b.dataset.item;
            if (['select', 'eraser', 'marquee'].includes(a.editor.tool)) a.editor.setTool('brush');
            a.canvas.focus({ preventScroll: true });
            this.update();
          }),
      );
    this.properties();
    const errs = validate(a.project);
    $('#validation').innerHTML = errs.length
      ? errs.map((e) => `<p class="error">${escape(e)}</p>`).join('')
      : tr('工程校验通过', 'Project valid');
    if (!$('#assetDrawer').hidden) this.slots();
    this.syncPanel?.update();
  }
  patternLabels() {
    const button = $('#patterns');
    button.title = tr('高对比纹样') + ' (C)';
    button.setAttribute('aria-label', button.title);
    button.setAttribute('aria-pressed', String(this.a.patterns));
  }
  updateSound() {
    const enabled = this.a.sfx.enabled;
    const button = $('#sound');
    button.textContent = enabled ? '🔊' : '🔇';
    button.setAttribute('aria-pressed', String(enabled));
    button.title = enabled ? tr('关闭声音') : tr('开启声音');
  }
  updateCanvasControls() {
    const a = this.a;
    const zoom = a.view.zoom;
    const fit = $('#fit');
    fit.title = a.overview ? '适应全图视野 (⌘0)' : '适应当前房间 (⌘0)';
    fit.setAttribute('aria-label', fit.title);
    const level = `${Math.round(zoom * 100)}%`;
    if (this.zoomLevel.textContent !== level) this.zoomLevel.textContent = level;
    const { x, y, inside } = a.renderer.pointer;
    const col = Math.floor(x / 16);
    const row = Math.floor(y / 16);
    const inRoom = inside && col >= 0 && row >= 0 && col < a.room.cols && row < a.room.rows;
    const coords = inRoom ? `(${col}, ${row})` : '—';
    if (this.pointerPosition.textContent !== coords) this.pointerPosition.textContent = coords;
  }
  updateHud() {
    const world = this.a.play.world;
    if (!this.a.play.active || !world) return;
    const ready = world.player.airShot && world.abilities.shrimp;
    const label = !world.abilities.shrimp
      ? tr('手枪虾已停用', 'Claw disabled')
      : ready
        ? tr('空中虾可用', 'Air blast ready')
        : tr('空中虾已用', 'Air blast spent');
    this.airShot.classList.toggle('ready', ready);
    if (this.airShot.getAttribute('aria-label') !== label) {
      this.airShot.textContent = ready ? '●' : '○';
      this.airShot.setAttribute('aria-label', label);
    }
    const tip = tr(world.tip?.text ?? '');
    if (this.playTip.textContent !== tip) this.playTip.textContent = tip;
    this.playTip.hidden = !tip;
  }
  syncDimensions(entity) {
    for (const key of ['w', 'h']) {
      const field = $(`#properties [data-key="${key}"]`);
      if (field) field.value = entity[key];
    }
  }
  properties() {
    const a = this.a,
      o = a.selected,
      el = $('#properties');
    if (!o) {
      el.innerHTML = `<p class="muted">${tr('选择实体或装饰以编辑属性', 'Select an object to edit its properties.')}</p>`;
      return;
    }
    const name = TYPES[o.type]?.[0] || DECOS[o.type] || o.type;
    const position = `
      <h3>${escape(name)}</h3>
      <label for="prop-x">位置 X</label>
      <input id="prop-x" type="number" data-key="x" value="${escape(o.x)}" step="any">
      <label for="prop-y">位置 Y</label>
      <input id="prop-y" type="number" data-key="y" value="${escape(o.y)}" step="any">
    `;
    const dimensions = o.w
      ? `
        <label for="prop-width">宽度</label>
        <input id="prop-width" type="number" min="1" step="any" data-key="w" value="${escape(o.w)}">
        <label for="prop-height">高度</label>
        <input id="prop-height" type="number" min="1" step="any" data-key="h" value="${escape(o.h)}">
      `
      : `
        <label for="prop-scale">缩放</label>
        <input id="prop-scale" type="number" min="1" data-key="scale" value="${escape(o.scale || 1)}">
        <label for="prop-layer">图层</label>
        <select id="prop-layer" data-key="layer">
          <option value="bg" ${o.layer === 'bg' ? 'selected' : ''}>背景</option>
          <option value="fg" ${o.layer === 'fg' ? 'selected' : ''}>前景</option>
        </select>
      `;
    el.innerHTML =
      position +
      dimensions +
      Object.entries({ ...TYPES[o.type]?.[3], ...o.props })
        .map(([k, v]) => {
          const label =
            {
              dir: '方向',
              toRoom: '目标房间',
              toSpawnId: '目标出生点',
              label: '名称',
              channel: '频道',
              state: '状态',
              strength: '强度',
              active: '启用',
              risePerSalt: '每块盐上升格数',
              delay: '延时（秒）',
              requireCount: '所需压板数',
              lit: '点亮',
              period: '周期（秒）',
              phase: '相位',
            }[k] || k;
          if (k === 'toRoom') {
            const options = a.project.rooms.map((r) => {
              return `<option value="${escape(r.id)}" ${v === r.id ? 'selected' : ''}>${escape(r.name)}</option>`;
            });
            return `<label for="prop-room">${label}</label>
              <select id="prop-room" data-prop="toRoom">
                <option value="">选择房间</option>
                ${options.join('')}
              </select>`;
          }
          if (k === 'toSpawnId') {
            const target = a.project.rooms.find((r) => r.id === o.props?.toRoom);
            return `<label>${label}</label><select data-prop="${k}"><option value="">选择出生点</option>${(
              target?.entities || []
            )
              .filter((e) => e.type === 'spawn')
              .map(
                (e) =>
                  `<option value="${escape(e.id)}" ${v === e.id ? 'selected' : ''}>${escape(e.id)}</option>`,
              )
              .join('')}</select>`;
          }
          if (k === 'dir') {
            const directions = [
              ['up', '↑', '上'],
              ['down', '↓', '下'],
              ['left', '←', '左'],
              ['right', '→', '右'],
            ];
            return `<div class="direction-label">方向</div>
              <div class="direction-buttons" role="group" aria-label="方向">
                ${directions
                  .map(
                    ([dir, arrow, name]) =>
                      `<button type="button" data-direction="${dir}" aria-label="${name}"
                    aria-pressed="${v === dir}">${arrow}</button>`,
                  )
                  .join('')}
              </div>`;
          }
          if (k === 'state') {
            return `<label>状态</label><select data-prop="state">
              <option value="benign" ${v === 'benign' ? 'selected' : ''}>正常</option>
              <option value="corrupt" ${v === 'corrupt' ? 'selected' : ''}>腐化</option>
            </select>`;
          }
          const type =
            typeof v === 'boolean' ? 'checkbox' : typeof v === 'number' ? 'number' : 'text';
          const value = type === 'checkbox' ? (v ? 'checked' : '') : `value="${escape(v)}"`;
          return `<label for="prop-${escape(k)}">${escape(label)}</label>
            <input id="prop-${escape(k)}" data-prop="${escape(k)}" type="${type}"
              ${value} ${type === 'number' ? 'step="any"' : ''}>`;
        })
        .join('');
    const directionButtons = el.querySelectorAll('[data-direction]');
    directionButtons.forEach((button) => {
      button.onclick = () => {
        if (button.dataset.direction === o.props?.dir) return;
        a.history.push(a.project);
        (o.props ??= {}).dir = button.dataset.direction;
        directionButtons.forEach((item) => item.setAttribute('aria-pressed', item === button));
        a.changed();
      };
    });
    el.querySelectorAll('input,select').forEach((input) => {
      input.onchange = () => {
        a.history.push(a.project);
        let val =
          input.type === 'checkbox'
            ? input.checked
            : input.type === 'number'
              ? Number(input.value)
              : input.value;
        if (input.dataset.key) {
          if (['w', 'h', 'scale'].includes(input.dataset.key)) val = Math.max(1, val);
          o[input.dataset.key] = val;
        } else {
          if (Array.isArray(o.props?.[input.dataset.prop]))
            val = String(val)
              .split(/[,，]/)
              .map((part) => part.trim())
              .filter(Boolean);
          (o.props ??= {})[input.dataset.prop] = val;
          if (input.dataset.prop === 'toRoom') {
            const target = a.project.rooms.find((r) => r.id === val);
            o.props.toSpawnId = target?.entities.find((e) => e.type === 'spawn')?.id || '';
          }
        }
        a.changed();
        this.update();
      };
    });
  }
  slots() {
    $('#slots').innerHTML = Object.entries(this.a.packs.manifest.slots)
      .map(
        ([key, { label }]) =>
          `<div class="slot">
            <div class="thumb">${this.thumb(key)}</div>
            <div class="slot-main">
              <strong>${escape(label)} <span class="source-badge" data-source="${escape(this.a.packs.source(key))}">${sourceLabels[this.a.packs.source(key)]}</span></strong>
              <label class="drop" data-key="${key}">
                拖放 PNG 或选择文件
                <input type="file" accept="image/png" hidden>
              </label>
            </div>
            <button data-reset="${key}" ${this.a.packs.overrides[key] ? '' : 'disabled'}>还原</button>
          </div>`,
      )
      .join('');
    $('#slots')
      .querySelectorAll('.drop')
      .forEach((drop) => {
        const apply = async (f) => {
          try {
            await this.a.packs.replace(drop.dataset.key, f);
          } catch (err) {
            alert(err.message);
          }
        };
        drop.querySelector('input').onchange = (e) => apply(e.target.files[0]);
        drop.ondragover = (e) => {
          e.preventDefault();
          drop.classList.add('drag');
        };
        drop.ondragleave = () => drop.classList.remove('drag');
        drop.ondrop = (e) => {
          e.preventDefault();
          drop.classList.remove('drag');
          apply(e.dataTransfer.files[0]);
        };
      });
    $('#slots')
      .querySelectorAll('[data-reset]')
      .forEach((b) => (b.onclick = () => this.a.packs.reset(b.dataset.reset)));
  }
}