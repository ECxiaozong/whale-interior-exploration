'use strict';
(() => {
  const $ = (id) => document.getElementById(id);
  const px = 'assets/requiem/pixel/';
  const roman = ['I', 'II', 'III', 'IV', 'V', 'VI'];
  const acts = [
    [
      'Mouth',
      '口腔',
      'mouth',
      '01_mouth_daylight',
      'Mouth Daylight',
      '齿隙天光',
      72,
      '0:30',
    ],
    [
      'Stomach',
      '胃囊',
      'stomach',
      '02_stomach_acid_drip',
      'Acid Drip',
      '酸池滴漏',
      64,
      '0:30',
    ],
    [
      'Lungs',
      '肺气道',
      'lung',
      '03_lung_wind_chime',
      'Lung Wind Chime',
      '肋间的风',
      50,
      '0:29',
    ],
    [
      'Heart',
      '心脏',
      'heart',
      '04_heart_pulse_chamber',
      'Pulse Chamber',
      '第二声心跳',
      96,
      '0:30',
    ],
    [
      'Brain',
      '大脑',
      'brain',
      '05_brain_mirror_dream',
      'Mirror Dream',
      '镜下有梦',
      75,
      '0:32',
    ],
    [
      'Return',
      '鲸魂追逐',
      'return',
      '06_requiem_whale_chase',
      'Requiem Chase',
      '逆潮安魂曲',
      145,
      '0:36',
    ],
  ];
  const tracks = acts.map(([, , , file, en, zh, bpm, duration]) => ({
    file, en, zh, bpm, duration,
  }));
  tracks.push({
    file: '07_morning_shore_epilogue', en: 'Morning Shore Epilogue', zh: '海岸破晓尾声',
    bpm: 76, duration: '1:35',
  });
  const forms = [
    [
      'Hippo',
      '基础河马',
      'Eat an orange',
      '抱橘进食',
      'An orange restores one heart.',
      '一颗橘子回一颗心。',
      'hippo_eat_orange',
    ],
    [
      'Pufferfish',
      '河豚',
      'Inflate / deflate',
      '鼓起／收身',
      'Puff up to 1.5 × 1.5 and ride the current.',
      '鼓起至 1.5 × 1.5 格，乘着气流上升。',
      'puffer_inflate',
    ],
    [
      'Pistol shrimp',
      '手枪虾',
      'Fire the claw',
      '虾钳轰击',
      'Aim the claw in eight directions. Move over the sprite to aim.',
      '虾钳可八向瞄准。在精灵上移动指针来瞄准。',
      'shrimp_shoot_hard',
    ],
    [
      'Octopus',
      '章鱼',
      'Grip (hold)',
      '吸附（按住）',
      'Hold on to a rough wall and climb.',
      '贴住粗糙墙面，吸附后沿墙爬行。',
      'octo_hat_pop',
    ],
  ];
  const materials = [
    ['Hard bone', '硬骨壁', 0, 0, true, true],
    ['Soft flesh', '软肉壁', 160, 0, false, true],
    ['Slick hard', '光滑硬壁', 0, 80, true, false],
    ['Mucus soft', '粘液软壁', 160, 80, false, false],
  ];
  const effects = [
    ['hippo_eat_orange', 'Eat orange', '吃橘子'],
    ['puffer_inflate', 'Inflate', '鼓起'],
    ['shrimp_shoot_hard', 'Bone strike', '硬骨爆裂'],
    ['shrimp_shoot_soft_muffled', 'Flesh strike', '软肉闷响'],
    ['octo_hat_pop', 'Octopus crown', '章鱼头冠'],
    ['altar_save_chime', 'Altar chime', '祭坛钟声'],
  ];
  const factRows = [
    [
      'Genre',
      '类型',
      'Single-player 2D puzzle-platformer',
      '单人 2D 解谜平台游戏',
    ],
    [
      'Builds',
      '版本',
      '51-room browser campaign · Six-act Godot demo',
      '51 房网页战役 · 六幕 Godot 原型',
    ],
    [
      'Targets',
      '目标平台',
      'Windows, macOS and desktop browser',
      'Windows、macOS 和桌面浏览器',
    ],
    ['Input', '操作', 'Keyboard & mouse', '键盘与鼠标'],
    ['Demo languages', '试玩语言', 'English · Simplified Chinese', '英语 · 简体中文'],
    [
      'Status',
      '状态',
      'Demo in development. Release date and price unannounced.',
      '试玩版开发中。发售日期与售价待公布。',
    ],
  ];
  const artwork = [
    ['steam_header_capsule_920x430', 'Steam header', 'Steam 横幅', '920 × 430'],
    [
      'steam_main_capsule_1232x706',
      'Steam main capsule',
      'Steam 主宣传图',
      '1232 × 706',
    ],
    [
      'steam_library_hero_3840x1240',
      'Steam library hero',
      'Steam 库英雄图',
      '3840 × 1240',
    ],
    ['itch_cover_630x500', 'itch.io cover', 'itch.io 封面', '630 × 500'],
    ['social_og_card_1200x630', 'Social card', '社交分享卡', '1200 × 630'],
  ];
  const pressCopy = [
    'Inside a whale, a little hippo borrows a shrimp’s claw, a pufferfish’s buoyancy and an octopus’s grip. Read the walls, follow the currents and find a way back to daylight.',
    'There is still daylight between the whale’s teeth. A small blue hippo watches it disappear, then turns toward the dark. In Whale Requiem, each animal you meet gives you another way to move. A pistol shrimp can send you flying backwards. A pufferfish lets you rise through water, and an octopus can hold your weight against a rough ceiling. Every room asks you to look before you leap. A strip of pale bone, a ripple above an empty gap, even the wet shine on a wall can change your route. Keep an eye on the little red scarf heading home.',
  ];
  let locale = 'en';
  let chinese = false,
    act = 0,
    form = 0,
    material = 0,
    copy = 0,
    mural = 0;
  let revealed = false,
    formSince = 0,
    aim = null,
    gaze = [0, 0],
    track = 0;
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const t = (en, zh) => (chinese ? zh : en);
  const titleOf = (row) => t(row[0], row[1]);
  const actName = (i) => t('Act ' + roman[i], '第' + '一二三四五六'[i] + '幕');
  const pressed = (node, yes) => node.setAttribute('aria-pressed', String(yes));
  function createButton(host, cls, handler) {
    const el = document.createElement('button');
    el.type = 'button';
    el.className = cls;
    el.addEventListener('click', handler);
    $(host).append(el);
    return el;
  }
  const pictures = new Map();
  function picture(url) {
    if (!pictures.has(url)) {
      const img = new Image();
      img.src = url;
      pictures.set(url, img);
    }
    return pictures.get(url);
  }
  function draw(ctx, image, ...coords) {
    if (image.complete && image.naturalWidth) ctx.drawImage(image, ...coords);
  }
  function frame(ctx, name, col, row, w, h, x, y, scale = 1) {
    draw(
      ctx,
      picture(px + name + '.png'),
      col * w,
      row * h,
      w,
      h,
      Math.round(x),
      Math.round(y),
      w * scale,
      h * scale,
    );
  }
  const actButtons = acts.map((a, i) => {
    const btn = createButton('acts', 'act', () => {
      act = i;
      document.querySelector('.hero').classList.add('preview');
      [...$('world').children].forEach((img, n) => {
        img.src =
          'assets/scenes/' + (i + 1) + '-' + ['far', 'mid', 'near'][n] + '.png';
      });
      updateAct();
    });
    btn.innerHTML =
      '<img alt="" src="assets/scenes/' +
      (i + 1) +
      '-thumb.webp"><span class="act-num"></span><strong></strong>';
    return btn;
  });
  function updateAct() {
    actButtons.forEach((b, i) => {
      b.querySelector('span').textContent = actName(i);
      b.querySelector('strong').textContent = titleOf(acts[i]);
      pressed(b, i === act);
    });
    $('sceneLabel').textContent = actName(act) + ' / ' + titleOf(acts[act]);
  }
  const hero = document.querySelector('.hero');
  function parallax(x, y) {
    [...$('world').children].forEach((img, i) => {
      const depth = [2, 6, 12][i];
      img.style.transform =
        'translate(' +
        Math.round(x * depth) +
        'px,' +
        Math.round(y * depth) +
        'px)';
    });
  }
  hero.addEventListener('pointermove', (e) => {
    if (reduced.matches) return;
    const r = hero.getBoundingClientRect();
    parallax(
      ((e.clientX - r.left) / r.width) * 2 - 1,
      ((e.clientY - r.top) / r.height) * 2 - 1,
    );
  });
  hero.addEventListener('pointerleave', () => parallax(0, 0));
  const formButtons = forms.map((_, i) =>
    createButton('forms', '', () => {
      form = i;
      aim = null;
      formSince = performance.now();
      updateLab();
    }),
  );
  const wall = picture(px + 'wall_2x2_autotile_sheet.png');
  const materialButtons = materials.map((m, i) => {
    const btn = createButton('materials', 'mat', () => {
      material = i;
      updateLab();
      sfx(m[4] ? 'shrimp_shoot_hard' : 'shrimp_shoot_soft_muffled');
    });
    btn.innerHTML =
      '<canvas width="16" height="16" aria-hidden="true"></canvas><span></span>';
    const c = btn.firstChild.getContext('2d');
    c.imageSmoothingEnabled = false;
    const paint = () => draw(c, wall, m[2] + 48, m[3], 16, 16, 0, 0, 16, 16);
    wall.addEventListener('load', paint, { once: true });
    paint();
    return btn;
  });
  function updateLab() {
    formButtons.forEach((b, i) => {
      b.textContent = titleOf(forms[i]);
      pressed(b, i === form);
    });
    materialButtons.forEach((b, i) => {
      b.lastChild.textContent = titleOf(materials[i]);
      pressed(b, i === material);
    });
    const f = forms[form];
    $('formAction').textContent = t(f[2], f[3]);
    $('formHint').textContent = t(f[4], f[5]);
    ['recoil', 'grip'].forEach((id, i) => {
      const yes = materials[material][4 + i];
      $(id).textContent = yes ? t('✓ Yes', '✓ 可以') : t('✕ No', '✕ 不可');
      $(id).className = yes ? 'yes' : 'no';
    });
  }
  $('formSound').onclick = () => {
    formSince = performance.now();
    sfx(forms[form][6]);
  };
  $('actor').addEventListener('pointermove', (e) => {
    const r = $('actor').getBoundingClientRect();
    aim =
      (Math.round(
        Math.atan2(
          e.clientY - r.top - r.height * 0.52,
          e.clientX - r.left - r.width * 0.5,
        ) /
          (Math.PI / 4),
      ) *
        Math.PI) /
      4;
  });
  $('actor').addEventListener('pointerleave', () => {
    aim = null;
  });
  const actor = $('actor').getContext('2d');
  actor.imageSmoothingEnabled = false;
  function paintActor(seconds) {
    const f = (fps, n) => Math.floor(seconds * fps) % n;
    actor.clearRect(0, 0, 76, 52);
    if (form === 0)
      frame(actor, 'hippo_base_sheet', f(6, 4), 4, 32, 32, 22, 15);
    if (form === 1) {
      const inflating = seconds < 3 / 9;
      frame(
        actor,
        'hippo_puffer_sheet',
        inflating ? f(9, 3) : f(6, 4),
        inflating ? 0 : 1,
        48,
        48,
        14,
        1,
      );
    }
    if (form === 2) {
      frame(actor, 'hippo_base_sheet', f(6, 4), 0, 32, 32, 17, 14);
      actor.save();
      actor.translate(45, 30);
      actor.rotate(aim ?? ((Math.floor(seconds / 1.25) % 8) * Math.PI) / 4);
      frame(actor, 'shrimp_claw_vfx_sheet', f(16, 4), 0, 48, 48, -24, -24);
      actor.restore();
    }
    if (form === 3) {
      for (let y = -8; y < 52; y += 16)
        draw(actor, wall, 16, 16, 16, 16, 53, y, 16, 16);
      frame(actor, 'octopus_hat_cling_sheet', f(8, 4), 1, 32, 32, 21, 13);
    }
  }
  const cmp = document.querySelector('.comparison'),
    slider = $('curtain'),
    mirror = $('mirrorCanvas').getContext('2d');
  function toggleMirror(open) {
    revealed = open;
    $('reveal').setAttribute('aria-expanded', String(open));
    cmp.hidden = !open;
    document.querySelector('.veil').hidden = open;
    $('shield').hidden = !open;
    if (open) {
      slider.value = '50';
      splitChanged();
      slider.focus({ preventScroll: true });
    } else $('reveal').focus({ preventScroll: true });
  }
  $('shield').onclick = () => toggleMirror(false);
  $('reveal').onclick = () => toggleMirror(true);
  function splitChanged() {
    cmp.style.setProperty('--split', slider.value + '%');
    slider.setAttribute('aria-valuetext', slider.value + '%');
  }
  slider.oninput = splitChanged;
  slider.addEventListener('pointermove', (e) => {
    const r = cmp.getBoundingClientRect();
    gaze = [
      ((e.clientX - r.left) / r.width) * 2 - 1,
      ((e.clientY - r.top) / r.height) * 2 - 1,
    ];
  });
  const spirits = [
    'shrimp_spirit_sheet',
    'puffer_spirit_sheet',
    'octopus_spirit_sheet',
  ];
  function paintMirror(s) {
    const canvas = mirror.canvas,
      w = Math.max(
        208,
        Math.round((140 * cmp.clientWidth) / Math.max(1, cmp.clientHeight)),
      ),
      h = 140;
    if (canvas.width !== w) canvas.width = w;
    mirror.imageSmoothingEnabled = false;
    const boundary = Math.round((w * Number(slider.value)) / 100);
    function scene(side) {
      mirror.fillStyle = side ? '#111b2a' : '#283145';
      mirror.fillRect(0, 0, w, h);
      for (const layer of ['far', 'mid', 'near'])
        draw(
          mirror,
          picture('assets/scenes/' + (side ? 6 : 5) + '-' + layer + '.png'),
          0,
          0,
          w,
          h,
        );
      if (side) {
        const eye = w * 0.79;
        draw(
          mirror,
          picture(px + 'abyss_eye_socket.png'),
          Math.round(eye) - 32,
          2,
        );
        draw(
          mirror,
          picture(px + 'abyss_eye_pupil.png'),
          Math.round(eye - 8 + gaze[0] * 8),
          Math.round(14 + gaze[1] * 3),
        );
        const x = Math.round(w * (0.56 + 0.1 * Math.sin(s * 0.65))),
          y = 35 + Math.round(Math.sin(s) * 4);
        const size = Math.min(0.65, w / 590);
        mirror.save();
        mirror.globalAlpha = 0.72;
        for (let i = 3; i >= 0; i--)
          frame(
            mirror,
            'whale_ghost_body_segments',
            Math.floor(s * 6 + i) % 4,
            i,
            64,
            64,
            x + (94 + i * 63) * size,
            y + Math.sin(s * 2 - i * 0.8) * 3,
            size,
          );
        mirror.restore();
        frame(
          mirror,
          'whale_ghost_head_sheet',
          Math.floor(s * 8) % 6,
          0,
          96,
          64,
          x,
          y,
          size,
        );
      }
      spirits.forEach((name, i) =>
        frame(
          mirror,
          name,
          Math.floor(s * (side ? 3 : 8)) % (side ? 2 : 4),
          side ? 4 : 1,
          32,
          32,
          ((i + 0.5) * w) / 3 - 23,
          84,
          1.45,
        ),
      );
    }
    scene(false);
    mirror.save();
    mirror.beginPath();
    mirror.rect(boundary, 0, w - boundary, h);
    mirror.clip();
    scene(true);
    mirror.restore();
  }
  const muralButtons = acts.map((_, i) => {
    const b = createButton('murals', '', () => {
      mural = i;
      showMural();
      $('lightbox').showModal();
    });
    b.innerHTML =
      '<img loading="lazy" width="400" height="225" alt="" src="assets/murals/' +
      (i + 1) +
      '-thumb.webp">';
    return b;
  });
  function showMural() {
    $('fullMural').src = 'assets/murals/' + (mural + 1) + '.webp';
    $('fullMural').alt = t('Wordless mural ', '无字壁画 ') + roman[mural];
    $('muralCount').textContent = String(mural + 1).padStart(2, '0') + ' / 06';
  }
  function moveMural(n) {
    mural = (mural + n + 6) % 6;
    showMural();
  }
  $('prevMural').onclick = () => moveMural(-1);
  $('nextMural').onclick = () => moveMural(1);
  $('closeLight').onclick = () => $('lightbox').close();
  $('lightbox').addEventListener('click', (e) => {
    if (e.target !== $('lightbox')) return;
    const r = e.target.getBoundingClientRect();
    if (
      e.clientX < r.left ||
      e.clientX > r.right ||
      e.clientY < r.top ||
      e.clientY > r.bottom
    )
      e.target.close();
  });
  $('lightbox').addEventListener('keydown', (e) => {
    if (e.key === 'ArrowLeft') moveMural(-1);
    if (e.key === 'ArrowRight') moveMural(1);
  });
  const buffers = new Map();
  let context,
    analyser,
    spectrum,
    voice,
    looping = true,
    request = 0,
    elapsed = 0,
    startedAt = 0,
    audioIssue = false,
    pendingMusic = false;
  function unlock() {
    if (!context) {
      context = new (window.AudioContext || window.webkitAudioContext)();
      analyser = context.createAnalyser();
      analyser.fftSize = 256;
      spectrum = new Uint8Array(analyser.frequencyBinCount);
      const volume = context.createGain();
      volume.gain.value = 0.72;
      analyser.connect(volume).connect(context.destination);
    }
    return context.state === 'running' ? Promise.resolve() : context.resume();
  }
  async function buffer(name) {
    if (!buffers.has(name)) {
      buffers.set(
        name,
        readOpus(name)
          .then((bytes) => context.decodeAudioData(bytes))
          .catch((err) => {
            buffers.delete(name);
            throw err;
          }),
      );
    }
    return buffers.get(name);
  }
  async function sfx(name) {
    try {
      await unlock();
      const data = await buffer(name);
      const effect = context.createBufferSource();
      effect.buffer = data;
      effect.connect(analyser);
      effect.onended = () => effect.disconnect();
      effect.start();
      audioIssue = false;
    } catch {
      audioIssue = true;
    }
    updateMusic();
  }
  function stopMusic() {
    request++;
    pendingMusic = false;
    if (voice) {
      elapsed =
        (elapsed + context.currentTime - startedAt) % voice.buffer.duration;
      voice.onended = null;
      voice.stop();
      voice.disconnect();
      voice = null;
    }
  }
  async function playMusic(i) {
    const same = i === track;
    stopMusic();
    if (!same) elapsed = 0;
    track = i;
    const token = request;
    pendingMusic = true;
    audioIssue = false;
    updateMusic();
    try {
      await unlock();
      const data = await buffer(tracks[i].file);
      if (token !== request) return;
      voice = context.createBufferSource();
      voice.buffer = data;
      voice.loop = looping;
      voice.connect(analyser);
      voice.onended = () => {
        if (token === request) {
          voice.disconnect();
          voice = null;
          elapsed = 0;
          updateMusic();
        }
      };
      startedAt = context.currentTime;
      voice.start(0, elapsed % data.duration);
      pendingMusic = false;
    } catch {
      if (token === request) {
        voice?.disconnect();
        voice = null;
        pendingMusic = false;
        audioIssue = true;
      }
    }
    updateMusic();
  }
  function toggleMusic() {
    if (voice || pendingMusic) {
      stopMusic();
      updateMusic();
    } else playMusic(track);
  }
  $('playTrack').onclick = toggleMusic;
  $('loop').onclick = () => {
    looping = !looping;
    if (voice) voice.loop = looping;
    updateMusic();
  };
  const trackButtons = tracks.map((a, i) => {
    const b = createButton('tracks', 'track', () => {
      if (i === track && voice) toggleMusic();
      else playMusic(i);
    });
    b.innerHTML =
      '<span class="mono"></span><span></span><small>' + a.duration + '</small>';
    return b;
  });
  const effectButtons = effects.map((e) =>
    createButton('sfx', 'small-btn', () => sfx(e[0])),
  );
  function updateMusic() {
    const a = tracks[track];
    const chapter = track < acts.length ? actName(track) : t('Epilogue', '尾声');
    $('trackAct').textContent = chapter + ' / ' + a.bpm + ' BPM';
    $('trackName').textContent = t(a.en, a.zh);
    $('playTrack').textContent = pendingMusic
      ? t('Cancel', '取消')
      : voice
        ? t('Ⅱ  Pause', 'Ⅱ  暂停')
        : t('▶  Play track', '▶  播放');
    pressed($('loop'), looping);
    $('loop').textContent = looping
      ? t('Loop on', '循环开启')
      : t('Loop off', '循环关闭');
    $('audioStatus').textContent = audioIssue
      ? t(
          'Audio unavailable. Select a sound to retry.',
          '音频未能播放，点选声音重试。',
        )
      : '';
    trackButtons.forEach((b, i) => {
      pressed(b, i === track);
      b.firstChild.textContent =
        voice && track === i ? '♫' : String(i + 1).padStart(2, '0');
      b.children[1].textContent = t(tracks[i].en, tracks[i].zh);
    });
    effectButtons.forEach((b, i) => {
      b.textContent = '♪ ' + t(effects[i][1], effects[i][2]);
    });
  }
  const meter = $('meter').getContext('2d');
  function paintMeter() {
    meter.clearRect(0, 0, 200, 38);
    if (analyser) analyser.getByteFrequencyData(spectrum);
    for (let b = 0; b < 40; b++) {
      const bin = Math.floor(Math.pow(b / 39, 1.8) * 99);
      const height = spectrum ? Math.floor((spectrum[bin] / 256) * 12) : 0;
      for (let j = 0; j <= height; j++) {
        meter.fillStyle = j === 0 ? '#41635f' : j > 8 ? '#feb48d' : '#98dabb';
        meter.fillRect(b * 5, 36 - j * 3, 3, 2);
      }
    }
  }
  const visible = new Set();
  if ('IntersectionObserver' in window) {
    const observer = new IntersectionObserver((entries) =>
      entries.forEach((e) => {
        if (e.isIntersecting) visible.add(e.target.id);
        else visible.delete(e.target.id);
      }),
    );
    ['actor', 'mirrorStage', 'meter'].forEach((id) => observer.observe($(id)));
  } else ['actor', 'mirrorStage', 'meter'].forEach((id) => visible.add(id));
  let lastPaint = -100;
  function tick(ms) {
    if (ms - lastPaint >= 32 && !document.hidden) {
      lastPaint = ms;
      if (visible.has('actor'))
        paintActor(reduced.matches ? 1 : Math.max(0, ms - formSince) / 1000);
      if (revealed && visible.has('mirrorStage'))
        paintMirror(reduced.matches ? 0 : ms / 1000);
      if (visible.has('meter')) paintMeter();
    }
    requestAnimationFrame(tick);
  }
  const copyKeys = ['hook', 'description', 'points', 'title'];
  function copyValues() {
    const store = window.storeCopy[locale];
    return [store.trailer_hooks[0], store.short_description, store.key_features.join('\n'),
      store.title, ...pressCopy];
  }
  const copyButtons = [...copyKeys, '30', '100'].map((key, i) =>
    createButton('copyTabs', 'small-btn', () => copyStoreText(i)),
  );
  function updateCopy() {
    copyButtons.forEach((b, i) => {
      b.hidden = i >= copyKeys.length && locale !== 'en' && !chinese;
      b.textContent = i < copyKeys.length
        ? showroom.ui(copyKeys[i])
        : t('Copy ' + (i === 4 ? 30 : 100) + ' words', '复制英文 ' + (i === 4 ? 30 : 100) + ' 词');
      pressed(b, i === copy);
    });
    $('copyText').lang = copy < copyKeys.length ? document.documentElement.lang : 'en';
    $('copyText').textContent = copyValues()[copy];
    $('copyStatus').textContent = '';
  }
  let copyAttempt = 0;
  async function copyStoreText(i) {
    copy = i;
    updateCopy();
    const attempt = ++copyAttempt;
    const range = document.createRange();
    range.selectNodeContents($('copyText'));
    const select = () => {
      const s = getSelection();
      s.removeAllRanges();
      s.addRange(range);
    };
    let ok = false;
    try {
      await navigator.clipboard.writeText($('copyText').textContent);
      ok = true;
    } catch {
      if (attempt !== copyAttempt) return;
      select();
      try {
        ok = document.execCommand('copy');
      } catch {}
      if (ok) getSelection().removeAllRanges();
    }
    if (attempt === copyAttempt)
      $('copyStatus').textContent = ok
        ? showroom.ui('copied')
        : t(
            'Text selected. Copy with your keyboard or selection menu.',
            '文字已选中，请使用键盘或选区菜单复制。',
          );
  }
  // Chromium treats adjacent file URLs as separate origins. Deliver the original
  // PNG as a same-document Blob when the reviewer opens the folder offline.
  function savePNG(filename, blob) {
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = filename;
    document.body.append(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 10000);
  }
  window.savePressImage = (filename, encoded) => {
    const bytes = Uint8Array.from(atob(encoded), (c) => c.charCodeAt(0));
    savePNG(filename, new Blob([bytes], { type: 'image/png' }));
  };
  function renderPress() {
    $('facts').replaceChildren(
      ...factRows.map((row) => {
        const item = document.createElement('div');
        item.innerHTML = '<dt></dt><dd></dd>';
        item.firstChild.textContent = titleOf(row);
        item.lastChild.textContent = t(row[2], row[3]);
        return item;
      }),
    );
    $('downloads').replaceChildren(
      ...artwork.map(([file, en, zh, size]) => {
        const a = document.createElement('a');
        a.className = 'file';
        a.href = 'assets/press/' + file + '.png';
        a.download = file + '.png';
        a.addEventListener('click', async (event) => {
          if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey)
            return;
          event.preventDefault();
          if (location.protocol !== 'file:') {
            try {
              const response = await fetch(a.href);
              if (!response.ok) throw Error(response.statusText);
              savePNG(a.download, await response.blob());
            } catch {
              location.assign(a.href);
            }
            return;
          }
          const script = document.createElement('script');
          script.src = 'assets/press/' + file + '.js';
          script.onload = () => script.remove();
          script.onerror = () => {
            script.remove();
            location.assign(a.href);
          };
          document.head.append(script);
        });
        a.setAttribute(
          'aria-label',
          t('Download ', '下载 ') + t(en, zh) + ' PNG ' + size,
        );
        a.innerHTML =
          '<img loading="lazy" src="assets/press/' +
          file +
          '.webp" width="360" height="195" alt=""><div><strong>' +
          t(en, zh) +
          '</strong><span class="file-meta">' +
          size +
          ' · PNG ↓</span></div>';
        return a;
      }),
    );
    updateCopy();
  }
  function language(id) {
    locale = Object.hasOwn(window.storeCopy, id) ? id : 'en';
    chinese = locale === 'zh_CN';
    const store = window.storeCopy[locale];
    document.documentElement.lang = locale.replace('_', '-');
    document.title = store.title;
    document.querySelector('meta[name="description"]').content = store.short_description;
    $('language').value = locale;
    $('storeTitle').textContent = store.title;
    $('heroHook').textContent = store.trailer_hooks[0];
    $('heroLead').textContent = store.itch_tagline;
    $('pressIntro').textContent = store.short_description;
    $('features').replaceChildren(...store.key_features.map((text) => {
      const item = document.createElement('li');
      item.textContent = text;
      return item;
    }));
    ++copyAttempt;
    if (copy >= copyKeys.length && locale !== 'en' && !chinese) copy = 0;
    document.querySelectorAll('[data-zh]').forEach((el) => {
      el.dataset.en ??= el.textContent;
      el.textContent = t(el.dataset.en, el.dataset.zh);
    });
    document.querySelectorAll('[data-label-zh]').forEach((el) => {
      el.dataset.labelEn ??= el.getAttribute('aria-label');
      el.setAttribute('aria-label', t(el.dataset.labelEn, el.dataset.labelZh));
    });
    showroom.language(locale);
    pressed($('zh'), chinese);
    refreshDemoLinks();
    updateAct();
    updateLab();
    updateMusic();
    renderPress();
    muralButtons.forEach((b, i) =>
      b.setAttribute(
        'aria-label',
        t('Enlarge wordless mural ', '放大无字壁画 ') + roman[i],
      ),
    );
    if ($('lightbox').open) showMural();
  }
  $('language').onchange = (e) => language(e.target.value);
  $('zh').onclick = () => language('zh_CN');
  function refreshDemoLinks() {
    const repo =
      location.protocol !== 'file:' &&
      (new URLSearchParams(location.search).get('workshop') === 'repo' ||
        decodeURIComponent(location.pathname)
          .normalize('NFC')
          .includes('/whale-interior-exploration/官网与宣发展示页/'));
    document.querySelectorAll('.demo').forEach((a) => {
      a.href = repo
        ? '../鲸体关卡工坊/index.html'
        : 'play.html?lang=' + (chinese ? 'zh_CN' : 'en');
    });
  }
  language(new URLSearchParams(location.search).get('lang'));
  paintMeter();
  requestAnimationFrame(tick);
})();
