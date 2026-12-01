import { CampaignEngine, STEP, aim8 } from './campaign-engine.js';
import { Scene, loadArt, tints } from './campaign-scene.js';
import { mountInstrument } from './instrument-ui.js';
const storageKey = 'whaleforge-requiem-v1';
const numerals = ['I', 'II', 'III', 'IV', 'V', 'VI'];
const spirits = { shrimp: '手枪虾', puffer: '河豚', octopus: '章鱼' };
const skillTip = {
  shrimp: '瞄准身后的地面，按鼠标左键。虾钳会把你送向相反方向。',
  puffer: '按 E 鼓起，再按一次收身。去听风，也去试试水。',
  octopus: '按住 Shift 吸牢。贴墙用 W/S 爬，贴住箱子可向后拉。',
};
const timeLabel = (s) =>
  [Math.floor(s / 60), Math.floor(s % 60)]
    .map((n) => String(n).padStart(2, '0'))
    .join(':');
const pCenter = (p) => p.x + p.w / 2;
const box = (el, html) => {
  el.innerHTML = html;
  return el;
};
const markup = `<canvas class="rq-stage" aria-label="鲸魂曲游戏画面" tabindex="0"></canvas>
<header class="rq-hud"><div class="rq-location"><small></small><strong></strong></div><div class="rq-vitals"><span class="rq-health"></span><button data-action="map" title="海图 M"><canvas width="82" height="28"></canvas></button><button data-action="pause" aria-label="暂停">Ⅱ</button></div></header>
<div class="rq-whisper" role="status"></div><footer class="rq-tools"><div class="rq-skills"></div><span class="rq-prompt"></span><button data-action="reset">R 重置本房</button></footer>
<section class="rq-overlay"></section>`;
export class Adventure {
  constructor(sound, images) {
    this.sound = sound;
    this.baseImages = images;
  }
  async start(project, roomId) {
    if (!this.art) this.art = await loadArt();
    this.project = project;
    this.preview = Boolean(roomId);
    this.root = document.createElement('dialog');
    this.root.className = 'requiem';
    this.root.setAttribute('aria-label', '鲸魂曲');
    box(this.root, markup);
    document.body.append(this.root);
    this.root.showModal();
    this.open = true;
    const $ = (s) => this.root.querySelector(s);
    this.stage = $('.rq-stage');
    this.overlay = $('.rq-overlay');
    this.toast = $('.rq-whisper');
    this.scene = new Scene(this.stage, { ...this.baseImages, ...this.art });
    this.keys = new Set();
    this.presses = new Set();
    this.exploring = false;
    this.beforeDream = null;
    this.started = false;
    this.dirty = false;
    this.messageUntil = 0;
    this.saveError = false;
    this.record = null;
    this.aim = null;
    if (!this.preview) {
      try {
        this.record = JSON.parse(localStorage.getItem(storageKey));
      } catch {}
    }
    this.makeGame(roomId);
    this.focusPaused = false;
    this.abort = new AbortController();
    const signal = this.abort.signal;
    this.root.addEventListener(
      'cancel',
      (e) => {
        e.preventDefault();
        this.escape();
      },
      { signal },
    );
    this.root.addEventListener(
      'click',
      (e) => {
        const a = e.target.closest('[data-action]');
        if (a) this.action(a.dataset.action);
      },
      { signal },
    );
    for (const type of ['keydown', 'keyup'])
      window.addEventListener(type, (e) => this.keyboard(e), {
        capture: true,
        signal,
      });
    window.addEventListener(
      'blur',
      () => {
        this.focusPaused = true;
        if (this.mode === 'game') this.show('pause');
      },
      { signal },
    );
    window.addEventListener(
      'focus',
      () => {
        this.focusPaused = false;
        this.last = performance.now();
      },
      { signal },
    );
    window.addEventListener('pagehide', () => this.save(), { signal });
    document.addEventListener(
      'visibilitychange',
      () => {
        this.last = performance.now();
        if (document.hidden) {
          this.save();
          if (this.mode === 'game') this.show('pause');
        }
      },
      { signal },
    );
    this.stage.addEventListener('pointermove', (e) => this.pointer(e), {
      signal,
    });
    this.stage.addEventListener(
      'pointerdown',
      (e) => {
        if (e.button !== 0 || this.mode !== 'game') return;
        this.sound.unlock();
        this.pointer(e);
        this.presses.add('Fire');
        e.preventDefault();
      },
      { signal },
    );
    this.stage.addEventListener('contextmenu', (e) => e.preventDefault(), {
      signal,
    });
    if (this.preview) this.play();
    else this.show('title');
    this.last = performance.now();
    this.carry = 0;
    this.nextNote = 0;
    this.beat = 0;
    this.task = requestAnimationFrame((t) => this.frame(t));
  }
  makeGame(id, fresh = false) {
    const abilities = this.preview
      ? { shrimp: true, puffer: true, octopus: true }
      : undefined;
    this.game = new CampaignEngine(this.project, {
      save: fresh ? null : this.record,
      roomId: id,
      abilities,
      sound: (n) => this.sound.play(n),
    });
    if (this.preview)
      for (const a of [3, 4, 5]) this.game.progress.flags['memory_' + a] = true;
    if (this.preview && this.game.room.act === 6) {
      Object.assign(this.game.progress.flags, {
        awakened: true,
        chase: true,
        echo_shrimp: true,
        echo_puffer: true,
        echo_octopus: true,
      });
      this.game.startHead();
    }
    this.game.progress.timing ??= { acts: [0, 0, 0, 0, 0, 0], instruments: 0 };
    this.riteEnd = 0;
    this.elapsed = this.game.progress.elapsed ?? this.game.time;
    this.entered = this.game.time;
    this.scene.eating = 0;
  }
  clear() {
    this.keys.clear();
    this.presses.clear();
    this.aim = null;
    this.carry = 0;
  }
  play() {
    this.mode = 'game';
    this.overlay.hidden = true;
    this.root.dataset.screen = 'game';
    this.clear();
    this.stage.focus({ preventScroll: true });
    this.last = performance.now();
    this.renderHUD();
    if (this.game.progress.completed) this.show('ending');
  }
  save() {
    if (this.preview || (!this.started && this.mode === 'title')) return;
    this.game.progress.elapsed = this.elapsed;
    try {
      localStorage.setItem(
        this.exploring ? storageKey + '-exploration' : storageKey,
        JSON.stringify(this.game.snapshot()),
      );
      this.savedAt = performance.now();
    } catch {
      this.saveError = true;
      this.say('浏览器未能保存进度，请保持窗口开启。');
    }
  }
  leave() {
    this.save();
    const id = this.game.room.id;
    this.open = false;
    cancelAnimationFrame(this.task);
    this.abort.abort();
    this.root.close();
    this.root.remove();
    this.onLeave?.(id);
  }
  say(text, seconds = 4) {
    this.toast.textContent = text;
    this.messageUntil = this.game.time + seconds;
  }
  escape() {
    if (this.mode === 'title') this.leave();
    else if (this.mode === 'game') this.show('pause');
    else if (this.mode === 'instrument') {
      this.game.panelAction({ close: true });
      this.save();
      this.play();
    } else if (this.mode === 'ending') this.show('title');
    else if (this.mode === 'confirm') this.show('title');
    else this.play();
  }
  keyboard(e) {
    if (e.ctrlKey || e.metaKey || e.altKey) return;
    e.stopImmediatePropagation();
    if (e.type === 'keyup') {
      this.keys.delete(e.code);
      return;
    }
    if (e.code === 'Escape') {
      e.preventDefault();
      if (!e.repeat) this.escape();
      return;
    }
    if (this.mode === 'instrument' && this.boardKey?.(e)) {
      e.preventDefault();
      return;
    }
    if (this.mode === 'map' && e.code === 'KeyM') {
      e.preventDefault();
      this.play();
      return;
    }
    if (this.mode !== 'game') return;
    this.sound.unlock();
    if (e.code === 'KeyM' || e.code === 'Tab') {
      e.preventDefault();
      if (!e.repeat) this.show('map');
      return;
    }
    if (e.code === 'KeyH') {
      e.preventDefault();
      if (!e.repeat) this.show('controls');
      return;
    }
    e.preventDefault();
    this.keys.add(e.code);
    if (!e.repeat) this.presses.add(e.code);
  }
  pointer(e) {
    if (!this.scene.cam) return;
    const bounds = this.stage.getBoundingClientRect(),
      cam = this.scene.cam,
      p = this.game.player;
    const x =
      ((e.clientX - bounds.left) / bounds.width) * cam.w +
      cam.x -
      (p.x + p.w / 2) * 16;
    const y =
      ((e.clientY - bounds.top) / bounds.height) * cam.h +
      cam.y -
      (p.y + p.h / 2) * 16;
    this.aim = {
      angle: (Math.round(Math.atan2(y, x) / (Math.PI / 4)) * Math.PI) / 4,
      direction: aim8(x, y),
    };
  }
  action(id) {
    this.sound.unlock();
    if (id === 'start') {
      this.started = true;
      this.play();
      if (!this.record) this.say('A / D 行走　·　空格跳跃　·　M 海图', 6);
    }
    if (id === 'revisit') {
      let record = this.beforeDream;
      try {
        const latest = JSON.parse(
          localStorage.getItem(storageKey + '-exploration'),
        );
        record =
          latest && !latest.progress.completed
            ? latest
            : (JSON.parse(localStorage.getItem(storageKey + '-before-dream')) ??
              record);
      } catch {}
      if (record) {
        this.record = record;
        this.exploring = true;
        this.started = true;
        this.makeGame();
        this.play();
        this.say('回到破梦之前。海图记着那些还没有走过的房间。');
      }
    }
    if (id === 'new') this.show('confirm');
    if (id === 'fresh') {
      this.record = null;
      this.beforeDream = null;
      this.exploring = false;
      try {
        localStorage.removeItem(storageKey + '-exploration');
        localStorage.removeItem(storageKey + '-before-dream');
      } catch {}
      this.makeGame(null, true);
      this.started = true;
      this.play();
      this.save();
    }
    if (id === 'editor') this.leave();
    if (['pause', 'map', 'controls', 'title'].includes(id)) this.show(id);
    if (id === 'resume') this.play();
    if (id === 'reset') {
      this.game.step({ resetPressed: true });
      this.entered = this.game.time;
      this.save();
      this.play();
      this.say('机关已复位，体力保留。');
    }
    if (id === 'sound') {
      this.sound.toggle();
      this.show('pause');
    }
  }
  show(mode) {
    this.clear();
    this.mode = mode;
    this.root.dataset.screen = mode;
    this.overlay.hidden = false;
    const g = this.game,
      progress = g.progress;
    const button = (id, label, primary = false) =>
      `<button data-action="${id}" class="${primary ? 'rq-primary' : ''}">${label}</button>`;
    const close = button('resume', '返回旅程');
    if (mode === 'title') {
      const hasSave = Boolean(this.record || this.started);
      this.overlay.innerHTML = `<div class="rq-cover"><div class="rq-cover-copy"><small>W H A L E &nbsp; R E Q U I E M</small><h1>鲸魂曲</h1><div class="rq-title-rule"></div><div class="rq-title-actions">${button('start', progress.completed ? '再看终章' : hasSave ? '继续旅程' : '开始旅程', true)}${hasSave ? button('new', '重新开始') : ''}${button('editor', '进入关卡工坊')}</div></div></div>`;
    } else if (mode === 'confirm') {
      this.overlay.innerHTML = `<div class="rq-card"><h2>从一线天光重新出发？</h2><p>新旅程将覆盖当前浏览器里的冒险进度。</p><div>${button('title', '保留进度')}${button('fresh', '开始新旅程', true)}</div></div>`;
    } else if (mode === 'ending') {
      let revisit = Boolean(this.beforeDream);
      try {
        revisit ||= Boolean(localStorage.getItem(storageKey + '-before-dream'));
      } catch {}
      const memories = Object.keys(progress.flags).filter((s) =>
        s.startsWith('rubbing_'),
      ).length;
      this.overlay.innerHTML = `<div class="rq-ending"><img class="rq-farewell-hippo" src="assets/requiem/hippo-idle.png" alt=""><div class="rq-ending-copy"><small>W H A L E &nbsp; R E Q U I E M</small><h1>潮声回来了</h1><p>小河马踏上白布尽头的沙滩。海风从空空的领巾下穿过。<br>在它身后，三副小小的骨头，替鲸守住了最后一个梦。</p><div class="rq-end-stats"><b>${timeLabel(this.elapsed)}<small>旅程时长</small></b><b>${progress.visited.length} / ${this.project.rooms.length}<small>走过的房间</small></b><b>${memories} / ${this.project.rooms.filter((r) => r.instrument).length}<small>复原的遗迹</small></b><b>${progress.stats.falls} · ${progress.stats.hits}<small>失足 · 受伤</small></b></div><p class="rq-act-times">六幕用时　${progress.timing.acts.map((seconds, i) => numerals[i] + ' ' + timeLabel(seconds)).join('　')}<br>其中遗迹用时　${timeLabel(progress.timing.instruments)}</p>${revisit && !this.preview ? button('revisit', '回到破梦前，继续探索', true) : ''}${button('editor', '返回关卡工坊')}${button('title', '回到标题')}</div></div>`;
    } else if (mode === 'instrument') {
      this.boardKey = mountInstrument(
        this.overlay,
        g,
        (a) => {
          g.events = [];
          g.panelAction(a);
          this.handleEvents();
          this.dirty = true;
          if (!g.panel) {
            this.save();
            this.play();
          }
        },
        () => this.escape(),
      );
    } else if (mode === 'map') {
      this.overlay.innerHTML = `<div class="rq-card rq-atlas"><small>WHALE ATLAS</small><h2>鲸腹海图</h2><p>实心是已踏足的房间。菱形密室的另一端，会通往熟悉的地方。</p><div class="rq-map-grid"></div><footer>${close}</footer></div>`;
      const grid = this.overlay.querySelector('.rq-map-grid');
      const info = document.createElement('p');
      info.className = 'rq-map-detail';
      const details = (room) => {
        const paths = room.entities
          .filter(
            (e) =>
              e.type === 'exit' && progress.visited.includes(e.props.toRoom),
          )
          .map((e) => e.props.label);
        info.textContent =
          room.name +
          '　·　' +
          (paths.length
            ? '相通的房间　' + paths.join(' / ')
            : '通往海图尚未标记之处') +
          (room.instrument
            ? g.has('rubbing_' + room.id)
              ? '　·　遗迹已复原'
              : '　·　遗迹待复原'
            : '');
      };
      details(g.room);
      grid.after(info);
      for (let a = 1; a <= 6; a++) {
        const line = document.createElement('div');
        line.className = 'rq-map-row';
        const label = document.createElement('strong');
        label.textContent =
          numerals[a - 1] + ' ' + this.project.campaign.acts[a - 1];
        line.append(label);
        for (const r of this.project.rooms.filter((r) => r.act === a)) {
          const seen = progress.visited.includes(r.id);
          const node = document.createElement(seen ? 'button' : 'span');
          node.className =
            (seen ? 'visited ' : '') +
            (r.id === g.room.id ? 'current ' : '') +
            (r.optional ? 'secret' : '');
          node.textContent = seen
            ? r.name.split(' · ').pop()
            : r.optional
              ? '◇'
              : '·';
          if (seen) node.onclick = () => details(r);
          if (seen && r.optional)
            node.title = r.entities
              .filter((e) => e.type === 'exit')
              .map((e) => e.props.label)
              .join(' ↔ ');
          line.append(node);
        }
        grid.append(line);
      }
    } else if (mode === 'controls') {
      this.overlay.innerHTML = `<div class="rq-card"><small>FIELD NOTES</small><h2>动作与机关</h2><dl class="rq-controls"><dt>A / D · 空格</dt><dd>行走、跳跃。松开空格可以提早落下。</dd><dt>鼠标左键</dt><dd>虾钳朝指针最近的八方向开火。硬面反冲五格，打空气三格，每次滞空留一枪。</dd><dt>E</dt><dd>切换河豚。借风、免酸，在水底鼓起跃出水面。</dd><dt>长按 Shift</dt><dd>吸附粗糙墙顶、拉箱、拉杆。W/S 沿墙爬，A/D 在顶上移动。重物需要同时开钳。</dd><dt>F / ↑</dt><dd>读壁画或进入近旁的密道。</dd><dt>R · M · Esc</dt><dd>复位本房、查看海图、暂停。受伤回到亲自站过的安全点，祭坛回满三心。</dd></dl>${close}</div>`;
    } else {
      this.save();
      this.overlay.innerHTML = `<div class="rq-card"><small>WHALE REQUIEM</small><h2>潮声暂歇</h2><p class="rq-room-name"></p><div class="rq-menu">${close}${button('controls', '动作与机关 H')}${button('map', '鲸腹海图 M')}${button('sound', this.sound.enabled ? '关闭声音' : '开启声音')}${button('editor', '回到工坊')}</div></div>`;
      this.overlay.querySelector('.rq-room-name').textContent =
        g.room.name +
        '　·　' +
        timeLabel(this.elapsed) +
        '　·　已发现 ' +
        progress.knowledge.length +
        ' / 17 条生物习性' +
        (this.preview ? '　·　独立试玩' : '');
    }
    this.overlay.querySelector('button')?.focus({ preventScroll: true });
  }
  handleEvents() {
    for (const e of this.game.events) {
      if (e.type === 'room') {
        if (
          e.roomId === 'somnus' &&
          !this.game.progress.flags.chase &&
          !this.preview
        ) {
          this.game.progress.elapsed = this.elapsed;
          this.beforeDream = this.game.snapshot();
          try {
            localStorage.setItem(
              storageKey + '-before-dream',
              JSON.stringify(this.beforeDream),
            );
          } catch {}
        }
        this.entered = this.game.time;
        this.toast.textContent = '';
        this.aim = null;
      }
      if (e.type === 'save') this.dirty = true;
      if (e.type === 'reset') this.say('本房机关已复位。');
      if (e.type === 'ability') {
        this.riteEnd = this.game.time + 1.15;
        this.say(spirits[e.ability] + '灵已留下。' + skillTip[e.ability], 7);
      }
      if (e.type === 'checkpoint') this.say('祭坛亮起，三心已回满。');
      if (e.type === 'lore') this.say(e.text, 6);
      if (e.type === 'heal') {
        this.scene.eating = this.game.time + 1;
        this.say('橘子 · 恢复一心');
      }
      if (e.type === 'awakened') this.say('那只眼睛睁开了。回到鲸口！', 6);
      if (e.type === 'echo') {
        this.game.effect(
          'echo',
          this.game.player.x,
          this.game.player.y,
          '#d6ece5',
          1.4,
          { ability: e.ability },
        );
        this.say(spirits[e.ability] + '灵留在身后。它的力量仍在。');
      }
      if (e.type === 'fall') this.say('回到落脚点。');
      if (e.type === 'damage') this.say('受伤 · −' + e.amount + ' 心');
      if (e.type === 'revive') this.say('祭坛重新亮起。');
      if (e.type === 'mural') this.show('instrument');
      if (e.type === 'restored')
        this.say('「' + e.title + '」复原，出口亮起。');
      if (e.type === 'daylight') this.say('白布飘起来了。向左，走出鲸口。');
      if (e.type === 'ending') {
        this.save();
        this.show('ending');
      }
    }
  }
  renderHUD() {
    const g = this.game,
      r = g.room,
      root = this.root,
      hp = g.progress.hearts;
    root.style.setProperty('--rq-accent', tints[r.act - 1]);
    root.querySelector('.rq-location small').textContent =
      'ACT ' +
      numerals[r.act - 1] +
      '　/　' +
      this.project.campaign.acts[r.act - 1];
    root.querySelector('.rq-location strong').textContent = r.name;
    const health = root.querySelector('.rq-health');
    if (health.dataset.hp !== String(hp)) {
      health.dataset.hp = hp;
      health.setAttribute('aria-label', '体力 ' + hp + ' / 3');
      health.innerHTML = [0, 1, 2]
        .map(
          (i) =>
            `<i style="--fill:${Math.min(1, Math.max(0, hp - i)) * 100}%">♥</i>`,
        )
        .join('');
    }
    const mini = root.querySelector('.rq-vitals canvas'),
      ctx = mini.getContext('2d');
    const sx = 80 / r.cols,
      sy = 26 / r.rows;
    ctx.clearRect(0, 0, 82, 28);
    ctx.fillStyle = '#637974';
    g.terrain.forEach((row, y) => {
      for (let x = 0; x < row.length; x++)
        if (row[x] !== '.')
          ctx.fillRect(
            1 + x * sx,
            1 + y * sy,
            Math.max(1, sx),
            Math.max(1, sy),
          );
    });
    for (const door of g.exits) {
      if (door.props.secret && !g.progress.visited.includes(door.props.toRoom))
        continue;
      ctx.fillStyle = g.eligible(door) ? '#a6eddd' : '#d0987d';
      ctx.fillRect(1 + door.x * sx, 1 + (door.y + door.h - 2) * sy, 2, 3);
    }
    ctx.fillStyle = '#ffdf82';
    ctx.fillRect(g.player.x * sx, 1 + g.player.y * sy, 3, 3);
    const abilities = g.abilities;
    root.querySelector('.rq-skills').textContent = [
      abilities.shrimp ? '鼠标  虾钳' : '空格  跳跃',
      abilities.puffer ? 'E  河豚' : '',
      abilities.octopus ? 'Shift  吸附' : '',
    ]
      .filter(Boolean)
      .join('　 ');
    const near = g.entities.find(
      (e) =>
        (e.type === 'mural' || e.props?.manual) &&
        g.eligible(e) &&
        Math.abs(e.x + e.w / 2 - g.player.x - 0.5) < e.w / 2 + 1.2 &&
        Math.abs(e.y + e.h / 2 - g.player.y - 0.5) < e.h / 2 + 1,
    );
    const prompt = root.querySelector('.rq-prompt');
    const missing = r.memoryHint && !g.has('memory_' + r.act);
    const sealed = g.exits.find(
      (e) =>
        !e.props.secret &&
        !g.eligible(e) &&
        Math.abs(pCenter(g.player) - e.x) < 4,
    );
    prompt.textContent =
      missing && (g.time - this.entered < 10 || sealed || r.id === 'somnus')
        ? r.memoryHint
        : sealed && r.instrument
          ? '先修复旁边的「' + r.instrument.title + '」，按 F 查看。'
          : near
            ? near.type === 'mural'
              ? g.has(near.props.flag)
                ? '遗迹已复原'
                : r.instrument
                  ? 'F　查看' + r.instrument.title
                  : ''
              : 'F　' + near.props.label
            : g.time - this.entered < 7 && r.id !== 'lookingglass'
              ? r.hint
              : '';
    if (this.messageUntil < g.time) this.toast.textContent = '';
  }
  music(dt) {
    const ctx = this.sound.context;
    if (!this.sound.enabled || ctx?.state !== 'running') return;
    this.nextNote -= dt;
    if (this.nextNote > 0) return;
    const act = this.game.room.act,
      tones = [
        [0, 7, 12, 9, 4, 7, 2, 9],
        [0, 3, 7, 10, 2, 5, 7, 3],
        [0, 7, 14, 12, 9, 5, 7, 2],
        [0, 0, 7, 3, 0, 5, 7, 2],
        [0, 4, 11, 7, 3, 10, 7, 2],
        [0, 1, 7, 0, 6, 3, 1, 7],
      ][act - 1];
    const base = [146.83, 130.81, 174.61, 110, 164.81, 98][act - 1];
    const head = this.game.head,
      player = this.game.player;
    const chaseTempo =
      head && head.stun <= 0
        ? Math.min(
            1,
            0.72 + Math.hypot(head.x - player.x, head.y - player.y) * 0.025,
          )
        : 1;
    this.nextNote =
      [0.8, 0.69, 0.92, 0.52, 0.86, 0.32][act - 1] *
      (this.mode === 'instrument' ? 1.35 : 1) *
      chaseTempo;
    const now = ctx.currentTime,
      length = this.nextNote * 1.8,
      osc = ctx.createOscillator(),
      gain = ctx.createGain();
    osc.type = this.beat % 4 === 0 ? 'sine' : 'triangle';
    osc.frequency.value = base * 2 ** (tones[this.beat++ % 8] / 12);
    gain.gain.setValueAtTime(0.0001, now);
    gain.gain.exponentialRampToValueAtTime(0.035, now + 0.065);
    gain.gain.exponentialRampToValueAtTime(0.0001, now + length);
    osc.connect(gain).connect(this.sound.master);
    osc.start(now);
    osc.stop(now + length + 0.01);
    if (this.beat % 8 === 1) {
      const bass = ctx.createOscillator(),
        envelope = ctx.createGain(),
        end = now + this.nextNote * 5;
      bass.type = 'sine';
      bass.frequency.setValueAtTime(base * 0.5, now);
      bass.frequency.exponentialRampToValueAtTime(
        base * (act === 6 ? 0.47 : 0.505),
        end,
      );
      envelope.gain.setValueAtTime(0.001, now);
      envelope.gain.linearRampToValueAtTime(0.054, now + 0.21);
      envelope.gain.exponentialRampToValueAtTime(0.001, end);
      bass.connect(envelope).connect(this.sound.master);
      bass.start(now);
      bass.stop(end + 0.01);
    }
  }
  frame(now) {
    if (!this.open) return;
    const realDt = Math.max(0, (now - this.last) / 1000),
      dt = Math.min(0.1, realDt);
    this.last = now;
    if (
      !document.hidden &&
      !this.focusPaused &&
      ['game', 'instrument'].includes(this.mode)
    ) {
      this.elapsed += realDt;
      this.game.progress.timing.acts[this.game.room.act - 1] += realDt;
      if (this.mode === 'instrument')
        this.game.progress.timing.instruments += realDt;
      this.music(dt);
      if (this.mode === 'game') {
        this.carry += dt;
        const key = (...codes) => codes.some((k) => this.keys.has(k)),
          press = (...codes) => codes.some((k) => this.presses.has(k));
        while (this.carry >= STEP && this.mode === 'game') {
          this.carry -= STEP;
          this.game.step({
            x:
              Number(key('KeyD', 'ArrowRight')) -
              Number(key('KeyA', 'ArrowLeft')),
            y:
              Number(key('KeyS', 'ArrowDown')) - Number(key('KeyW', 'ArrowUp')),
            jump: key('Space'),
            jumpPressed: press('Space'),
            firePressed: press('Fire'),
            aim: this.aim?.direction,
            tentacle: key('ShiftLeft', 'ShiftRight'),
            puffPressed: press('KeyE'),
            resetPressed: press('KeyR'),
            interactPressed: press('KeyF', 'ArrowUp'),
          });
          this.presses.clear();
          this.handleEvents();
        }
        const rite = Math.max(0, (this.riteEnd ?? 0) - this.game.time);
        this.stage.style.filter = rite
          ? 'saturate(' +
            Math.max(0, 1 - rite) +
            ') brightness(' +
            (1 + rite * 0.45) +
            ')'
          : '';
        this.scene.draw(
          this.game,
          this.aim,
          key('ShiftLeft', 'ShiftRight'),
          this.game.time - this.entered,
        );
        this.renderHUD();
      }
      if (now - (this.savedAt ?? 0) > (this.dirty ? 750 : 15000)) {
        this.save();
        this.savedAt = now;
        this.dirty = false;
      }
    }
    this.task = requestAnimationFrame((t) => this.frame(t));
  }
}
