import { t, tr, locale, toggleLocale, setLocale, languageControls, translateTree } from './requiem-i18n.js';
import { GamepadInput, aimVector } from './gamepad.js';
import { icon } from './pixel-art.js';
import { CampaignEngine, STEP, aim8 } from './campaign-engine.js';
import { Scene, loadArt, tints } from './campaign-scene.js';
import { mountInstrument } from './instrument-ui.js';
const storageKey = 'whaleforge-requiem-v1';
const numerals = ['I', 'II', 'III', 'IV', 'V', 'VI'];
const skillTip = {
  shrimp: () =>
    t('stomach.aim', { fire: tr('鼠标左键', 'the left mouse button') }),
  puffer: () => t('lung.toggle', { inflate: 'E' }),
  octopus: () => t('heart.climb', { cling: 'Shift', vertical: 'W/S' }),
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
<header class="rq-hud"><div class="rq-location"><small></small><strong></strong></div><div class="rq-vitals"><canvas class="rq-health" width="48" height="16" role="img"></canvas><button data-action="map" title="海图 M"><canvas width="82" height="28"></canvas></button><button data-action="pause" aria-label="暂停">Ⅱ</button></div></header>
<div class="rq-whisper" role="status"></div><footer class="rq-tools"><div class="rq-inventory"><canvas class="rq-skills" width="64" height="16" role="img"></canvas><span class="rq-oranges"></span></div><span class="rq-prompt"></span><div class="rq-buttons"><button data-action="language"></button><label class="locale-picker"><select data-locale></select></label><button data-action="sound"></button><button data-action="view"></button><button data-action="patterns" aria-keyshortcuts="C">◈</button><button data-action="reset"></button></div></footer>
<section class="rq-overlay"></section>`;
export class Adventure {
  constructor(sound, images) {
    this.sound = sound;
    this.baseImages = images;
  }
  async start(project, roomId) {
    if (typeof document === 'undefined') return;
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
    this.scene.whitebox = this.whitebox;
    this.scene.patterns = this.patterns;
    this.gamepad = new GamepadInput();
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
    this.root.addEventListener('change', (event) => {
      if (event.target.matches('[data-locale]')) this.action('language', event.target.value);
    }, { signal });
    for (const type of ['keydown', 'keyup'])
      window.addEventListener(type, (e) => this.keyboard(e), {
        capture: true,
        signal,
      });
    window.addEventListener(
      'blur',
      () => {
        this.focusPaused = true;
        this.sound.setAct(0);
        if (this.mode === 'game') this.show('pause');
      },
      { signal },
    );
    window.addEventListener(
      'focus',
      () => {
        this.focusPaused = false;
        if (!document.hidden) this.syncMusic();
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
          this.sound.setAct(0);
          this.save();
          if (this.mode === 'game') this.show('pause');
        } else if (!this.focusPaused) this.syncMusic();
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
    this.labels();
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
    this.scene.eating = this.scene.hurt = this.scene.poke = 0;
  }
  clear() {
    this.keys.clear();
    this.presses.clear();
    this.padAim = null;
    this.padGrip = false;
    this.aim = null;
    this.carry = 0;
  }
  syncMusic() {
    const track = this.mode === 'ending' ? 7
      : ['game', 'instrument'].includes(this.mode) ? this.game.room.act : 0;
    this.sound.setAct(document.hidden || this.focusPaused ? 0 : track);
  }
  play() {
    if (this.game.progress.completed) {
      this.show('ending');
      return;
    }
    this.mode = 'game';
    this.syncMusic();
    this.overlay.hidden = true;
    this.root.dataset.screen = 'game';
    this.clear();
    this.stage.focus({ preventScroll: true });
    this.last = performance.now();
    this.renderHUD();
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
      this.say(t('ui.save_failed'));
    }
  }
  leave() {
    this.save();
    const id = this.game.room.id;
    this.sound.setAct(0);
    this.open = false;
    cancelAnimationFrame(this.task);
    this.abort.abort();
    this.root.close();
    this.root.remove();
    this.onLeave?.(id);
  }
  say(text, seconds = 4) {
    this.toast.textContent = tr(text);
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
    if (e.target?.matches?.('select')) return;
    if (e.code === 'KeyC' && this.mode === 'game') {
      e.preventDefault();
      if (!e.repeat) this.action('patterns');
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
  action(id, value) {
    this.sound.unlock();
    if (id === 'language') {
      if (value) setLocale(value);
      else toggleLocale();
      this.toast.textContent = '';
      this.labels();
      if (this.mode === 'game') this.renderHUD();
      else this.show(this.mode);
      if (this.mode === 'game') this.stage.focus({ preventScroll: true });
      return;
    }
    if (id === 'patterns') {
      this.scene.patterns = !this.scene.patterns;
      this.onPatterns?.(this.scene.patterns);
      this.labels();
      this.stage.focus({ preventScroll: true });
      return;
    }
    if (id === 'view') {
      this.whitebox = !this.whitebox;
      this.scene.whitebox = this.whitebox;
      this.onView?.(this.whitebox);
      this.labels();
      if (this.mode !== 'game') this.show(this.mode);
      return;
    }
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
      this.labels();
      if (this.mode !== 'game') this.show(this.mode);
    }
  }
  labels() {
    this.root.lang = locale.replace('_', '-');
    languageControls(this.root);
    this.root.setAttribute('aria-label', t('ui.title'));
    this.stage.setAttribute('aria-label', t('ui.title'));
    const button = (id) =>
      this.root.querySelector('.rq-buttons [data-action="' + id + '"]');
    button('language').textContent = locale === 'en' ? '中' : 'EN';
    button('language').setAttribute('aria-label', t('ui.language'));
    button('sound').textContent = this.sound.enabled ? '🔊' : '🔇';
    button('sound').setAttribute('aria-label', tr('声音', 'Sound'));
    button('sound').setAttribute('aria-pressed', String(this.sound.enabled));
    button('view').textContent = this.whitebox
      ? tr('美术', 'Art')
      : tr('白盒', 'Boxes');
    button('patterns').title = tr('高对比纹样') + ' (C)';
    button('patterns').setAttribute('aria-label', button('patterns').title);
    button('patterns').setAttribute('aria-pressed', String(Boolean(this.scene.patterns)));
    button('reset').textContent = 'R · ' + t('ui.reset_room');
    this.root
      .querySelector('[data-action="pause"]')
      .setAttribute('aria-label', t('ui.pause'));
    this.root.querySelector('[data-action="map"]').title = tr(
      '海图 M',
      'Atlas M',
    );
  }
  show(mode) {
    this.clear();
    this.mode = mode;
    this.syncMusic();
    this.root.dataset.screen = mode;
    this.overlay.hidden = false;
    const g = this.game,
      progress = g.progress;
    const button = (id, label, primary = false) =>
      `<button data-action="${id}" class="${primary ? 'rq-primary' : ''}">${label}</button>`;
    const close = button('resume', t('ui.resume'));
    const language = button(
      'language',
      locale === 'en' ? '简体中文' : 'English',
    ) + '<select data-locale></select>';
    if (mode === 'title') {
      const hasSave = Boolean(this.record || this.started);
      this.overlay.innerHTML = `<div class="rq-cover"><div class="rq-cover-copy"><h1><img class="rq-logo" src="assets/requiem/pixel/whale_requiem_title_logo.png" alt="${t('ui.title')}"></h1><div class="rq-title-rule"></div><div class="rq-title-actions">${button('start', progress.completed ? '再看终章' : hasSave ? t('ui.continue') : t('web.ui.start'), true)}${hasSave ? button('new', '重新开始') : ''}${button('editor', '进入关卡工坊')}${language}</div></div></div>`;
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
      this.overlay.innerHTML = `<div class="rq-ending"><img class="rq-farewell-hippo" src="assets/requiem/hippo-idle.png" alt=""><div class="rq-ending-copy"><small>W H A L E &nbsp; R E Q U I E M</small><h1>潮声回来了</h1><p>小河马踏上白布尽头的沙滩。海风从空空的领巾下穿过。<br>在它身后，三副小小的骨头，替鲸守住了最后一个梦。</p><div class="rq-end-stats"><b>${timeLabel(this.elapsed)}<small>旅程时长</small></b><b>${progress.visited.length} / ${this.project.rooms.length}<small>走过的房间</small></b><b>${memories} / ${this.project.rooms.filter((r) => r.instrument).length}<small>复原的遗迹</small></b><b>${progress.stats.falls} · ${progress.stats.hits}<small>失足 · 受伤</small></b></div><p class="rq-act-times">${tr('六幕用时', 'Act times')}　${progress.timing.acts.map((seconds, i) => numerals[i] + ' ' + timeLabel(seconds)).join('　')}<br>${tr('其中遗迹用时', 'Time with relics')}　${timeLabel(progress.timing.instruments)}</p>${revisit && !this.preview ? button('revisit', '回到破梦前，继续探索', true) : ''}${button('editor', '返回关卡工坊')}${button('title', '回到标题')}</div></div>`;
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
      this.overlay.innerHTML = `<div class="rq-card rq-atlas"><small>${t('ui.title')}</small><h2>鲸腹海图</h2><p>实心是已踏足的房间。菱形密室的另一端，会通往熟悉的地方。</p><div class="rq-map-grid"></div><footer>${close}</footer></div>`;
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
          tr(room.name) +
          '　·　' +
          (paths.length
            ? t('web.atlas.paths', { rooms: paths.map((s) => tr(s)).join(' / ') })
            : tr('通往海图尚未标记之处', 'Leads into uncharted territory')) +
          (room.instrument
            ? g.has('rubbing_' + room.id)
              ? ' · ' + t('web.atlas.restored')
              : ' · ' + t('web.atlas.unrestored')
            : '');
      };
      details(g.room);
      grid.after(info);
      for (let a = 1; a <= 6; a++) {
        const line = document.createElement('div');
        line.className = 'rq-map-row';
        const label = document.createElement('strong');
        label.textContent =
          numerals[a - 1] + ' ' + tr(this.project.campaign.acts[a - 1]);
        line.append(label);
        for (const r of this.project.rooms.filter((r) => r.act === a)) {
          const seen = progress.visited.includes(r.id);
          const node = document.createElement(seen ? 'button' : 'span');
          node.className =
            (seen ? 'visited ' : '') +
            (r.id === g.room.id ? 'current ' : '') +
            (r.optional ? 'secret' : '');
          node.textContent = seen
            ? tr(r.name).split(' · ').pop()
            : r.optional
              ? '◇'
              : '·';
          if (seen) node.onclick = () => details(r);
          if (seen && r.optional)
            node.title = r.entities
              .filter((e) => e.type === 'exit')
              .map((e) => tr(e.props.label))
              .join(' ↔ ');
          line.append(node);
        }
        grid.append(line);
      }
    } else if (mode === 'controls') {
      const padControls = [
        ['LS / ✥', 'controls.move'], ['A', 'controls.jump'], ['RS / LS', 'controls.aim'],
        ['RT / RB', 'controls.fire'], ['B / Y', 'controls.inflate'], ['LT / LB', 'controls.cling'],
        ['X', 'controls.interact'], ['Select / Back', 'ui.reset_room'],
      ].map(([key, id]) => `<dt>${key}</dt><dd>${t(id)}</dd>`).join('');
      this.overlay.innerHTML = `<div class="rq-card"><small>${t('web.controls.notes')}</small><h2>动作与机关</h2><dl class="rq-controls"><dt>A / D · 空格</dt><dd>行走、跳跃。松开空格可以提早落下。</dd><dt>鼠标左键</dt><dd>虾钳朝指针最近的八方向开火。硬面反冲五格，打空气三格，每次滞空留一枪。</dd><dt>E</dt><dd>切换河豚。借风、免酸，在水底鼓起跃出水面。</dd><dt>长按 Shift</dt><dd>吸附粗糙墙顶、拉箱、拉杆。W/S 沿墙爬，A/D 在顶上移动。重物需要同时开钳。</dd><dt>F / ↑</dt><dd>读壁画或进入近旁的密道。</dd><dt>R · M · Esc</dt><dd>复位本房、查看海图、暂停。受伤回到亲自站过的安全点，祭坛回满三心。</dd><dt>C</dt><dd>${tr('高对比纹样')}</dd></dl><h3>${tr('手柄')}</h3><dl class="rq-controls">${padControls}</dl>${close}</div>`;
    } else {
      this.save();
      this.overlay.innerHTML = `<div class="rq-card"><small>WHALE REQUIEM</small><h2>潮声暂歇</h2><p class="rq-room-name"></p><div class="rq-menu">${close}${button('controls', '动作与机关 H')}${button('map', '鲸腹海图 M')}${button('sound', this.sound.enabled ? '关闭声音' : '开启声音')}${language}${button('editor', '回到工坊')}</div></div>`;
      this.overlay.querySelector('.rq-room-name').textContent =
        tr(g.room.name) +
        '　·　' +
        timeLabel(this.elapsed) +
        ' · ' + t('web.atlas.traits', { count: progress.knowledge.length, max: 17 }) +
        (this.preview ? ' · ' + t('web.room.preview') : '');
    }
    translateTree(this.overlay);
    languageControls(this.overlay);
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
        this.syncMusic();
        this.entered = this.game.time;
        this.toast.textContent = '';
        this.aim = null;
      }
      if (e.type === 'save') this.dirty = true;
      if (e.type === 'reset') this.say('本房机关已复位。');
      if (e.type === 'ability') {
        this.riteEnd = this.game.time + 1.15;
        this.say(t('ability.' + e.ability) + ' · ' + skillTip[e.ability](), 7);
      }
      if (e.type === 'checkpoint') this.say(t('altar.full'));
      if (e.type === 'lore') this.say(e.text, 6);
      if (e.type === 'heal') {
        this.scene.eating = this.game.time + 2 / 3;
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
        this.say(t('ability.' + e.ability) + ' · ' + t('return.powers'));
      }
      if (e.type === 'fall') this.say('回到落脚点。');
      if (e.type === 'damage') {
        this.scene.hurt = this.game.time + 1 / 6;
        if (e.cause === 'spike' && e.amount === 0.5)
          this.scene.poke = this.scene.hurt;
        this.say(tr('受伤', 'Hit') + ' · −' + e.amount + ' ♥');
      }
      if (e.type === 'revive') this.say(t('altar.respawn'));
      if (e.type === 'mural') this.show('instrument');
      if (e.type === 'restored')
        this.say(
          t('web.relic.open', { relic: tr(e.title) }),
        );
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
      t('slice.act' + r.act) +
      '　/　' +
      tr(this.project.campaign.acts[r.act - 1]);
    root.querySelector('.rq-location strong').textContent = tr(r.name);
    const health = root.querySelector('.rq-health');
    const inflated = g.player.inflated;
    const healthKey = [hp, inflated, locale, this.whitebox].join('/');
    if (health.dataset.hp !== healthKey) {
      health.dataset.hp = healthKey;
      health.setAttribute(
        'aria-label',
        t('hud.health_value', { current: hp, max: 3 }),
      );
      const c = health.getContext('2d');
      c.imageSmoothingEnabled = false;
      c.clearRect(0, 0, 48, 16);
      for (let i = 0; i < 3; i++) {
        const state =
          hp <= i
            ? 'empty'
            : (inflated ? 'shield_' : '') + (hp - i >= 1 ? 'full' : 'half');
        if (!this.whitebox && icon(c, 'health', state, i * 16, 0)) continue;
        c.fillStyle = '#4a5361';
        c.fillRect(i * 16 + 1, 3, 14, 10);
        c.fillStyle = inflated ? '#f2c77d' : '#e67c89';
        c.fillRect(i * 16 + 1, 3, 14 * Math.min(1, Math.max(0, hp - i)), 10);
      }
    }
    const mini = root.querySelector('[data-action="map"] canvas'),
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
    const inventory = root.querySelector('.rq-skills'),
      ic = inventory.getContext('2d');
    const names = ['shrimp', 'puffer', 'octopus'];
    const active = [g.player.shotCooldown > 0, inflated, g.player.hatOn];
    const states = names.map((name, i) =>
      !abilities[name] ? 'locked' : active[i] ? 'active' : 'ready',
    );
    const key = [...states, locale, this.whitebox].join('/');
    if (inventory.dataset.state !== key) {
      inventory.dataset.state = key;
      ic.imageSmoothingEnabled = false;
      ic.clearRect(0, 0, 64, 16);
      names.forEach((name, i) => {
        if (!this.whitebox && icon(ic, name, states[i], 16 * i, 0)) return;
        ic.fillStyle = abilities[name] ? '#acf0df' : '#58616d';
        ic.fillRect(16 * i + 3, 4, 10, 8);
      });
      if (this.whitebox) {
        ic.fillStyle = '#edaa63';
        ic.fillRect(52, 4, 8, 8);
      } else icon(ic, 'orange', 'idle', 48, 0);
      const label = names
        .filter((n) => abilities[n])
        .map((n) => t('ability.' + n))
        .join(' · ');
      inventory.setAttribute(
        'aria-label',
        label || tr('尚未获得能力', 'No abilities yet'),
      );
    }
    const count = root.querySelector('.rq-oranges');
    count.textContent = '×' + g.progress.oranges;
    count.setAttribute(
      'aria-label',
      t('web.hud.orange_count', { count: g.progress.oranges }),
    );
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
        ? tr(r.memoryHint)
        : sealed && r.instrument
          ? tr('按 F 修复遗迹', 'Press F to restore') +
            ' · ' +
            tr(r.instrument.title)
          : near
            ? near.type === 'mural'
              ? g.has(near.props.flag)
                ? tr('遗迹已复原')
                : r.instrument
                  ? 'F · ' + tr(r.instrument.title)
                  : ''
              : 'F · ' + tr(near.props.label)
            : g.time - this.entered < 7 && r.id !== 'lookingglass'
              ? tr(r.hint)
              : '';
    if (this.messageUntil < g.time) this.toast.textContent = '';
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

      if (this.mode === 'game') {
        this.carry += dt;
        const key = (...codes) => codes.some((k) => this.keys.has(k)),
          press = (...codes) => codes.some((k) => this.presses.has(k));
        while (this.carry >= STEP && this.mode === 'game') {
          this.carry -= STEP;
          const pad = this.gamepad.read();
          if (pad.aim) {
            const [x, y] = aimVector(pad.aim);
            this.padAim = { direction: pad.aim, angle: Math.atan2(y, x) };
          } else this.padAim = null;
          this.padGrip = pad.tentacle;
          this.game.step({
            x:
              Number(key('KeyD', 'ArrowRight')) -
              Number(key('KeyA', 'ArrowLeft')) || pad.x,
            y:
              Number(key('KeyS', 'ArrowDown')) - Number(key('KeyW', 'ArrowUp')) || pad.y,
            jump: key('Space') || pad.jump,
            jumpPressed: press('Space') || pad.jumpPressed,
            firePressed: press('Fire') || pad.firePressed,
            aim: pad.firePressed ? pad.aim : this.aim?.direction,
            tentacle: key('ShiftLeft', 'ShiftRight') || pad.tentacle,
            puffPressed: press('KeyE') || pad.puffPressed,
            resetPressed: press('KeyR') || pad.resetPressed,
            interactPressed: press('KeyF', 'ArrowUp') || pad.interactPressed,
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
          this.padAim ?? this.aim,
          key('ShiftLeft', 'ShiftRight') || this.padGrip,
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
