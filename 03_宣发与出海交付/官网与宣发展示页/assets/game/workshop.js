(() => {
  // campaign/requiem-i18n.js
  var copy = { strings: {}, phrases: {} };
  var locale = "en";
  var preference = "whaleforge-locale";
  async function loadCopy() {
    if (typeof document === "undefined") return;
    copy = window.campaignData.copy;
    locale = copy.default_locale;
    try {
      const saved = globalThis.window?.localStorage?.getItem(preference);
      if (["en", "zh_CN"].includes(saved)) locale = saved;
    } catch {
    }
  }
  function toggleLocale() {
    locale = locale === "en" ? "zh_CN" : "en";
    try {
      globalThis.window?.localStorage?.setItem(preference, locale);
    } catch {
    }
  }
  var tr = (source, english) => locale === "en" ? english ?? (Object.hasOwn(copy.phrases, source) ? copy.phrases[source] : source) : source;
  function t(id, values = {}) {
    const entry = copy.strings[id];
    return (entry?.[locale] ?? entry?.en ?? id).replace(
      /\{(\w+)\}/g,
      (token, key) => values[key] ?? token
    );
  }
  function translateTree(root) {
    if (locale !== "en" || !root?.ownerDocument) return;
    const walker = root.ownerDocument.createTreeWalker(root, 4);
    while (walker.nextNode()) {
      const node = walker.currentNode, trimmed = node.data.trim();
      if (trimmed && Object.hasOwn(copy.phrases, trimmed))
        node.data = node.data.replace(trimmed, copy.phrases[trimmed]);
    }
  }

  // campaign/pixel-art.js
  var directory = "assets/requiem/pixel/";
  var sheets = {};
  var images = {};
  var loading;
  async function loadPixels() {
    if (typeof Image === "undefined") return;
    loading ??= (async () => {
      const manifest = window.campaignData.pixels;
      const entries = await Promise.all(
        Object.entries(manifest.sheets).map(
          ([key, sheet]) => new Promise((resolve, reject) => {
            const image = new Image();
            image.onload = () => resolve([key, image]);
            image.onerror = () => reject(Error("Pixel sheet: " + sheet.image));
            image.src = directory + sheet.image;
          })
        )
      );
      sheets = manifest.sheets;
      images = Object.fromEntries(entries);
    })().catch((error) => {
      loading = void 0;
      throw error;
    });
    return loading;
  }
  function region(c, key, rect2, x, y, w, h) {
    if (!images[key] || !rect2 || !w || !h) return false;
    c.drawImage(
      images[key],
      ...rect2,
      Math.round(x),
      Math.round(y),
      Math.round(w),
      Math.round(h)
    );
    return true;
  }
  function frame(key, clip, seconds) {
    const a = sheets[key]?.animations?.[clip];
    if (!a) return;
    const index = Math.floor(Math.max(0, seconds) * a.fps);
    return a.frames[a.loop ? index % a.frames.length : Math.min(index, a.frames.length - 1)];
  }
  function animation(c, key, clip, seconds, x, y, w, h) {
    return region(c, key, frame(key, clip, seconds)?.rect, x, y, w, h);
  }
  var neighbors = [
    [0, -1],
    [1, -1],
    [1, 0],
    [1, 1],
    [0, 1],
    [-1, 1],
    [-1, 0],
    [-1, -1]
  ];
  function materialAt(tileAt, slicks) {
    return (x, y) => {
      const tile = tileAt(x, y);
      if (tile !== "H" && tile !== "S") return null;
      const slick = slicks.some(
        (e) => x < e.x + e.w && x + 1 > e.x && y < e.y + e.h && y + 1 > e.y
      );
      if (tile === "H") return slick ? "slick_hard" : "hard_bone";
      return slick ? "mucus_soft" : "soft_flesh";
    };
  }
  function wall(c, x, y, at) {
    const key = "wall_2x2_autotile_sheet", sheet = sheets[key];
    if (!sheet) return false;
    const material = at(x, y);
    if (!material) return false;
    let mask = 0;
    for (let i = 0; i < 8; i++) {
      const [dx, dy] = neighbors[i];
      if (at(x + dx, y + dy) === material) mask |= 1 << i;
    }
    for (let i = 1; i < 8; i += 2) {
      if (!(mask & 1 << i - 1) || !(mask & 1 << (i + 1) % 8))
        mask &= ~(1 << i);
    }
    const [mx, my] = sheet.materials[material], [cx2, cy2] = sheet.mask_cells[mask];
    return region(
      c,
      key,
      [(mx + cx2) * 16, (my + cy2) * 16, 16, 16],
      x * 16,
      y * 16,
      16,
      16
    );
  }
  function fluid(c, x, y, w, h, seconds, acid) {
    const key = "fluid_water_acid_sheet";
    if (!images[key]) return false;
    const { row, fps } = sheets[key][acid ? "acid" : "water"];
    c.save();
    c.beginPath();
    c.rect(x, y, w, h);
    c.clip();
    for (let j = 0; j < h; j += 16)
      for (let i = 0; i < w; i += 16) {
        const col = j ? 4 : Math.floor(seconds * fps) % 4;
        region(c, key, [col * 16, row * 16, 16, 16], x + i, y + j, 16, 16);
      }
    c.restore();
    return true;
  }
  function prop(c, name, index, x, y, w, h) {
    const frames = sheets.props_sheet?.sprites[name]?.frames;
    return region(c, "props_sheet", frames?.[index]?.rect, x, y, w, h);
  }
  function icon(c, group, state, x, y) {
    return region(
      c,
      "hud_icons_sheet",
      sheets.hud_icons_sheet?.groups[group]?.frames[state]?.rect,
      x,
      y,
      16,
      16
    );
  }
  function eye(c, x, y, w, h, targetX, targetY) {
    if (!images.abyss_eye_socket) return false;
    const dx = targetX - x - w / 2, dy = targetY - y - h / 2, d = Math.max(32, Math.hypot(dx, dy));
    region(c, "abyss_eye_socket", [0, 0, 64, 40], x, y, w, h);
    region(
      c,
      "abyss_eye_pupil",
      [0, 0, 16, 16],
      x + w * (0.375 + dx / d / 8),
      y + h * (0.3 + dy / d / 20),
      w / 4,
      h * 0.4
    );
    return true;
  }
  function spirit(c, ability, clip, t2, x, y, w, h) {
    return animation(c, ability + "_spirit_sheet", clip, t2, x, y, w, h);
  }
  function whale(c, head, time) {
    const age = time - (head.born ?? 0);
    const bite = time - (head.biteAt ?? -1);
    const clip = age < 0.8 ? "roar_telegraph" : head.stun > 0 ? "stunned_held" : bite < 1 / 3 ? "chomp_lunge" : "chase_glide";
    const f = frame(
      "whale_ghost_head_sheet",
      clip,
      clip === "chomp_lunge" ? bite : age
    );
    if (!f) return;
    const [hx, hy, hw, hh] = f.hurtbox_rect;
    c.save();
    const scale = head.w * 16 / hw;
    c.translate(
      (head.x + (head.facing > 0 ? head.w : 0)) * 16,
      (head.y + head.h / 2) * 16
    );
    c.scale((head.facing > 0 ? -1 : 1) * scale, scale);
    c.translate(-hx, -hy - hh / 2);
    let x = 96, y = 32;
    for (const [i, clip2] of [
      "shoulder",
      "ribcage",
      "peduncle",
      "flukes"
    ].entries()) {
      const body = frame("whale_ghost_body_segments", clip2, time + i / 6);
      c.save();
      c.translate(x, y);
      const angle = Math.sin(time * 3 - i * 0.9) * 0.085;
      c.rotate(angle);
      const [ix, iy] = body.socket_in_px;
      region(c, "whale_ghost_body_segments", body.rect, -ix, -iy, 64, 64);
      c.restore();
      if (!body.socket_out_px) break;
      const [ox, oy] = body.socket_out_px;
      x += (ox - ix) * Math.cos(angle) - (oy - iy) * Math.sin(angle);
      y += (ox - ix) * Math.sin(angle) + (oy - iy) * Math.cos(angle);
    }
    region(c, "whale_ghost_head_sheet", f.rect, 0, 0, 96, 64);
    c.restore();
  }
  function player(c, p, time, { hat = false, eating = 0, hurt = 0, poke = 0 } = {}) {
    if (!images.hippo_base_sheet) return false;
    const ceiling = p.cling?.axis === "y", moving = Math.abs(p.vx) > 0.4;
    let key = "hippo_base_sheet", clip = moving ? "walk" : "idle", age = time;
    if (poke > time || p.inflated) {
      key = "hippo_puffer_sheet";
      age = time - (p.inflatedAt ?? -1);
      clip = age < 1 / 3 ? "inflate" : "float_glide";
      if (poke > time) {
        clip = "spike_poke";
        age = time + 1 / 6 - poke;
      }
    } else if (hurt > time) {
      clip = "hurt";
      age = time + 1 / 6 - hurt;
    } else if (eating > time) {
      clip = "eat_orange";
      age = time + 2 / 3 - eating;
    } else if (!ceiling && (p.cling || p.pullBox || hat)) {
      key = "octopus_hat_cling_sheet";
      clip = p.cling ? "wall_cling_climb" : p.pullBox ? "pull_box" : "hat_pop";
      if (clip === "hat_pop") {
        age = time - (p.hatAt ?? 0);
        if (age >= 3 / 8) {
          const idle = sheets[key].subclips.hat_idle;
          age = idle.indices[Math.floor(age * idle.fps) % idle.indices.length] / sheets[key].animations[clip].fps;
        }
      }
    } else if (ceiling) clip = "walk";
    else if (p.pushing) clip = "push";
    else if (!p.grounded || time < (p.landedAt ?? -1) + 0.1) {
      clip = "jump_fall_land";
      age = (p.grounded ? 3 : p.vy < -3 ? 0 : p.vy > 3 ? 2 : 1) / 10;
    }
    const f = frame(key, clip, age);
    c.save();
    c.translate(
      Math.round((p.x + p.w / 2) * 16),
      Math.round((p.y + (ceiling ? 0 : p.h)) * 16)
    );
    c.scale(p.facing < 0 ? -1 : 1, ceiling ? -1 : 1);
    const [ax, ay] = f.anchor_px;
    region(c, key, f.rect, -ax / 2, -ay / 2, f.rect[2] / 2, f.rect[3] / 2);
    if (ceiling) {
      const hat2 = sheets.octopus_hat_cling_sheet.hat_overlay;
      region(c, "octopus_hat_cling_sheet", hat2.rect, -2.5, -15.5, 4, 3);
    }
    c.restore();
    return true;
  }
  function pixelEffect(c, e) {
    const x = e.x * 16, y = e.y * 16;
    if (e.kind === "trace" && images.shrimp_claw_vfx_sheet) {
      const ox = e.origin.x * 16, oy = e.origin.y * 16;
      c.save();
      c.translate(ox, oy);
      c.rotate(
        Math.round(Math.atan2(y - oy, x - ox) / (Math.PI / 4)) * Math.PI / 4
      );
      animation(
        c,
        "shrimp_claw_vfx_sheet",
        "claw_flash",
        e.age / e.duration / 4,
        -12,
        -12,
        24,
        24
      );
      c.restore();
      return true;
    }
    if (e.kind === "ring" && e.shot && !e.soft) {
      const clip = sheets.shrimp_claw_vfx_sheet?.subclips[e.hard ? "ring_solid" : "ring_air"];
      if (clip) {
        const index = clip.indices[Math.min(1, Math.floor(2 * e.age / e.duration))];
        const ring = sheets.shrimp_claw_vfx_sheet.animations[clip.source].frames[index];
        return region(
          c,
          "shrimp_claw_vfx_sheet",
          ring.rect,
          x - 12,
          y - 12,
          24,
          24
        );
      }
    }
    const combat = {
      flash: "shrimp_hard_hitstop",
      chips: "rock_shatter",
      hurt: "hippo_hurt_flash",
      soft: "shrimp_soft_muffle"
    };
    const magic = {
      ripple: "mirror_ripple",
      stream: "wind_streak",
      breach: "water_breach_spray",
      acidSplash: "acid_splash_bubble",
      heal: "orange_heal_sparkle",
      save: "altar_white_cleanse",
      corrupt: "altar_purple_corrupt",
      yank: "k17_anchor_spark"
    };
    const kind = e.soft ? "soft" : e.kind;
    return animation(
      c,
      combat[kind] ? "vfx_combat_impact_sheet" : "vfx_world_magic_sheet",
      combat[kind] || magic[kind],
      e.age,
      x - 12,
      y - 12,
      24,
      24
    );
  }
  function drawProp(c, e, t2, x, y, w, h) {
    const props = e.props ?? {};
    switch (e.type) {
      case "candle":
        return prop(
          c,
          "candle",
          props.lit ? 1 + Math.floor(t2 * 8) % 3 : 0,
          x,
          y,
          w,
          h
        );
      case "orange":
        return e.taken || prop(c, "orange", Math.floor(t2 * 4) % 2, x, y, w, h);
      case "trapdoor":
        return prop(c, "heavy_hatch", Number(Boolean(e.shake)), x, y, w, h);
      case "heavy_anchor":
        return prop(c, "rust_anchor", Number(Boolean(e.shake)), x, y, w, h);
      case "bone_box":
        return prop(c, "bone_crate", 0, x, y, w, h);
      case "salt_block":
        return prop(c, "salt", e.dissolve ? 1 : 0, x, y, w, h);
      case "spike": {
        const dir = props.dir ?? "up", sideways = dir === "left" || dir === "right";
        const count = Math.max(1, Math.round((sideways ? h : w) / 16));
        const sw = sideways ? w : w / count, sh = sideways ? h / count : h;
        if (!images.props_sheet) return false;
        for (let i = 0; i < count; i++)
          prop(
            c,
            "fishbone",
            ["up", "down", "left", "right"].indexOf(dir),
            x + (sideways ? 0 : i * sw),
            y + (sideways ? i * sh : 0),
            sw,
            sh
          );
        return true;
      }
      default:
        return false;
    }
  }
  var pixelsReady = () => Boolean(images.hippo_base_sheet);

  // campaign/campaign-schema.js
  var CAMPAIGN_TYPES = {
    tongue: ["舌脊", 5, 2, {}],
    mural: ["潮痕壁画", 3, 4, { pattern: "orange", flag: "" }],
    water: ["清水", 5, 3, {}],
    spirit: ["灵体神像", 2, 3, { ability: "shrimp" }],
    orange: ["橘子", 1, 1, {}],
    heavy_anchor: ["巨型船锚", 2, 3, { channel: "", flag: "" }],
    trapdoor: ["沉重活板门", 3, 1, { channel: "", flag: "" }],
    valve: ["柔性肉瓣", 1, 3, { channel: "", flag: "" }],
    vent: ["三通风口", 2, 2, { channel: "", flag: "" }],
    lever: ["拉杆", 1, 2, { channel: "", flag: "" }],
    moving_platform: ["搏动平台", 3, 1, { axis: "x", distance: 3, period: 3 }],
    crumble_platform: ["一次性踏板", 3, 1, {}],
    acid_rain: ["间歇酸雨", 2, 5, { period: 3 }],
    slick: ["覆膜墙", 1, 3, { hard: false }],
    fake_wall: ["藏有通道的墙", 2, 3, {}],
    mirror_platform: ["镜中桥", 4, 1, {}],
    mirror_wall: ["镜中硬壁", 1, 3, {}],
    brain: ["沉睡大脑", 3, 3, {}],
    final_tooth: ["透光的门牙", 2, 4, {}],
    spirit_echo: ["断后分身", 2, 2, { ability: "octopus" }],
    lore: ["壁画线索", 2, 2, { text: "" }],
    whale_head: ["鲸魂头部", 3, 2, {}]
  };

  // campaign/schema.js
  var TYPES = {
    ...CAMPAIGN_TYPES,
    spawn: ["出生点", 1, 1, {}],
    exit: ["出口", 1, 2, { toRoom: "", toSpawnId: "", label: "" }],
    checkpoint: ["存档点", 1, 2, { state: "benign" }],
    spike: ["尖刺", 1, 1, { dir: "up" }],
    acid: ["消化液", 4, 2, { risePerSalt: 2, channel: "A1" }],
    wind: ["风道", 4, 3, { dir: "right", strength: 1, active: true, channel: "" }],
    bone_box: ["硬骨箱", 1, 1, {}],
    salt_block: ["可溶盐块", 1, 1, { channel: "" }],
    float_platform: ["漂浮板", 3, 1, { channel: "A1" }],
    pressure_plate: ["延时压板", 1, 1, { channel: "G1", delay: 1.5 }],
    gate: ["机关门", 1, 3, { channel: "G1", requireCount: 2 }],
    bone_plug: ["骨刺栓", 1, 2, { channel: "W1" }],
    candle: ["祭坛蜡烛", 1, 1, { lit: false }],
    teeth: ["合闭牙齿", 2, 2, { period: 2.4, phase: 0 }],
    mirror_line: ["镜像轴", 1, 1, {}]
  };
  var clone = (x) => structuredClone(x);
  var solidTile = (tile) => tile === "S" || tile === "H" || tile === "B";
  var roomX = (room) => room.worldX ?? 0;
  var roomY = (room) => room.worldY ?? 0;
  var roomRight = (room) => roomX(room) + room.cols;
  var roomBottom = (room) => roomY(room) + room.rows;
  function containsCell(room, x, y) {
    return x >= roomX(room) && x < roomRight(room) && y >= roomY(room) && y < roomBottom(room);
  }
  function roomAt(rooms, x, y) {
    return rooms.find((room) => containsCell(room, x, y));
  }
  function roomsOverlap(a, b) {
    return roomX(a) < roomRight(b) && roomRight(a) > roomX(b) && roomY(a) < roomBottom(b) && roomBottom(a) > roomY(b);
  }
  function layoutRooms(rooms) {
    const positioned = rooms.filter(
      (room) => Number.isInteger(room.worldX) && Number.isInteger(room.worldY)
    );
    if (positioned.length === rooms.length) return rooms;
    const columnWidth = Math.max(...rooms.map((room) => room.cols)) + 2;
    const rowHeight = Math.max(...rooms.map((room) => room.rows)) + 2;
    return rooms.map((room) => {
      if (Number.isInteger(room.worldX) && Number.isInteger(room.worldY)) return room;
      const legacy = room.overview;
      const right = positioned.length ? Math.max(...positioned.map(roomRight)) : 0;
      const placed = {
        ...room,
        // Legacy overview positions measured thumbnail cards spaced 328 × 242 pixels apart.
        worldX: room.worldX ?? (Number.isFinite(legacy?.x) ? Math.round(legacy.x * columnWidth / 328) : right),
        worldY: room.worldY ?? (Number.isFinite(legacy?.y) ? Math.round(legacy.y * rowHeight / 242) : 0)
      };
      while (positioned.some((other) => roomsOverlap(placed, other))) {
        placed.worldX = Math.max(
          ...positioned.filter((other) => roomsOverlap(placed, other)).map(roomRight)
        );
      }
      positioned.push(placed);
      return placed;
    });
  }
  function withWorldLayout(project) {
    const rooms = layoutRooms(project.rooms);
    return rooms === project.rooms ? project : { ...project, rooms };
  }

  // campaign/physics.js
  var physics_default = {
    "revision": "12/01",
    "units": "tiles-seconds",
    "simulationHz": 60,
    "movement": {
      "gravity": 46,
      "fallSpeed": 22,
      "walkSpeed": 6.8,
      "jumpHeight": 3.01,
      "apexSpeed": 2.2,
      "apexGravityMultiplier": 0.62,
      "jumpCut": 0.48,
      "jumpBufferSeconds": 0.12,
      "coyoteSeconds": 0.09
    },
    "shrimp": {
      "reach": 1.35,
      "airRecoilTiles": 3,
      "hardRecoilTiles": 5,
      "hardSideLiftTiles": 2.8,
      "recoilSeconds": 0.18,
      "glideSeconds": 0.14,
      "glideGravityMultiplier": 0.08,
      "fireBufferSeconds": 0.1,
      "sweepWidth": 0.75,
      "inflatedMultiplier": 0.75,
      "cooldownSeconds": 0.12,
      "hardHitstopFrames": 2,
      "boneBoxSlideTiles": 3,
      "boneBoxSlideSpeed": 14
    },
    "puffer": {
      "size": 1.5,
      "walkSpeed": 4.8,
      "fallGravityMultiplier": 0.24,
      "fallSpeedMultiplier": 0.28,
      "horizontalWindSpeed": 12,
      "verticalWindSpeed": 10.5,
      "verticalWindAcceleration": 65,
      "maxWindStrength": 5
    },
    "octopus": {
      "clingReach": 0.42,
      "clingSpeed": 2.6,
      "plugReach": 0.65,
      "plugHoldSeconds": 0.35,
      "releaseCooldownSeconds": 0.22,
      "shotReleaseCooldownSeconds": 0.15,
      "boxPullReach": 0.38
    }
  };

  // campaign/play.js
  var { movement, shrimp, puffer, octopus } = physics_default;
  var STEP = 1 / physics_default.simulationHz;
  var DIRECTIONS = { up: [0, -1], down: [0, 1], left: [-1, 0], right: [1, 0] };
  var EPSILON = 1e-6;
  var { gravity: GRAVITY, fallSpeed: FALL_SPEED, walkSpeed: WALK_SPEED } = movement;
  var BLOCK_TYPES = /* @__PURE__ */ new Set(["bone_box", "salt_block"]);
  var ABILITIES = ["shrimp", "puffer", "octopus"];
  var clamp = (value, min, max) => Math.max(min, Math.min(max, value));
  var approach = (value, target, change) => value + clamp(target - value, -change, change);
  var centerX = (box2) => box2.x + box2.w / 2;
  var centerY = (box2) => box2.y + box2.h / 2;
  var bottom = (box2) => box2.y + box2.h;
  var recoilProgress = (t2) => 0.3 * t2 + 0.7 * (1 - (1 - t2) ** 3);
  var recoilSpeed = (t2) => 0.3 + 2.1 * (1 - t2) ** 2;
  function spans(a, aSize, b, bSize) {
    return a + aSize > b + EPSILON && b + bSize > a + EPSILON;
  }
  function overlaps(a, b) {
    return spans(a.x, a.w, b.x, b.w) && spans(a.y, a.h, b.y, b.h);
  }
  function teethGeometry(entity, time) {
    const period = Math.max(0.25, entity.props?.period ?? 2.4);
    const phase = ((time / period + (entity.props?.phase ?? 0)) % 1 + 1) % 1;
    const closure = Math.max(0, Math.cos(phase * Math.PI * 2));
    const openJaw = Math.min(0.2, entity.h * 0.16);
    const h = openJaw + (entity.h / 2 - openJaw) * closure;
    return [
      { x: entity.x, y: entity.y, w: entity.w, h },
      { x: entity.x, y: bottom(entity) - h, w: entity.w, h }
    ];
  }
  function spikeBounds(entity) {
    const { x, y, w, h } = entity;
    switch (entity.props.dir) {
      case "down":
        return { x: x + w * 0.15, y, w: w * 0.7, h: h * 0.78 };
      case "left":
        return { x: x + w * 0.22, y: y + h * 0.15, w: w * 0.78, h: h * 0.7 };
      case "right":
        return { x, y: y + h * 0.15, w: w * 0.78, h: h * 0.7 };
      default:
        return { x: x + w * 0.15, y: y + h * 0.22, w: w * 0.7, h: h * 0.78 };
    }
  }
  var PlayWorld = class {
    constructor(room, options = {}) {
      this.rooms = layoutRooms(options.project?.rooms ?? [room]);
      this.room = this.rooms.find(({ id }) => id === room.id) ?? room;
      this.sound = options.sound ?? (() => {
      });
      this.abilities = options.abilities ?? Object.fromEntries(ABILITIES.map((key) => [key, true]));
      this.reset(options);
    }
    stateFor(room) {
      if (this.roomStates.has(room)) return this.roomStates.get(room);
      const entities = room.entities.map((original) => {
        const entity = clone(original);
        const [, w, h, defaults] = TYPES[entity.type] ?? ["", 1, 1, {}];
        entity.w ??= w;
        entity.h ??= h;
        entity.props = { ...defaults, ...entity.props };
        entity.startY = entity.y;
        entity.vy = 0;
        entity.slide = null;
        entity.open = 0;
        entity.timer = 0;
        entity.dissolve = 0;
        entity.rise = 0;
        entity.targetRise = 0;
        if (entity.type === "bone_plug") {
          entity.pull = 0;
          entity.shake = 0;
        }
        return entity;
      });
      const ofType = (type) => entities.filter((entity) => entity.type === type);
      const state = {
        room,
        terrain: [...room.terrain],
        entities,
        blocks: entities.filter((entity) => BLOCK_TYPES.has(entity.type)),
        acids: ofType("acid"),
        winds: ofType("wind"),
        platforms: ofType("float_platform"),
        plates: ofType("pressure_plate"),
        gates: ofType("gate"),
        exits: ofType("exit"),
        plugs: ofType("bone_plug"),
        mirrors: ofType("mirror_line"),
        mirrorTiles: /* @__PURE__ */ new Map(),
        mirrorWinds: [],
        hazards: entities.filter((entity) => ["spike", "teeth"].includes(entity.type))
      };
      this.roomStates.set(room, state);
      this.refreshMirrors(state);
      return state;
    }
    enterRoom(room, spawnId) {
      Object.assign(this, this.stateFor(room));
      this.spawn = this.entities.find((entity) => entity.type === "spawn" && entity.id === spawnId) ?? this.entities.find((entity) => entity.type === "spawn") ?? { x: 1, y: 1 };
    }
    reset({ spawnId, drop } = {}) {
      this.roomStates = /* @__PURE__ */ new Map();
      this.enterRoom(this.room, spawnId);
      this.effects = [];
      this.time = 0;
      this.hitstop = 0;
      this.shake = 0;
      this.deathFrames = 0;
      this.queuedJump = false;
      this.fireBuffer = 0;
      this.queuedAim = null;
      this.tip = null;
      this.transition = null;
      this.respawn(drop);
    }
    respawn(drop) {
      const position = drop && this.findDrop(drop) || this.spawn;
      this.player = {
        x: position.x,
        y: position.y,
        w: 1,
        h: 1,
        vx: 0,
        vy: 0,
        grounded: false,
        facing: 1,
        coyote: 0,
        buffer: 0,
        jumpCut: false,
        airShot: true,
        shotCooldown: 0,
        inflated: false,
        puff: 1,
        puffVelocity: 0,
        pose: null,
        trail: [],
        glide: 0,
        rippleAt: 0,
        cling: null,
        clingCooldown: 0,
        recoil: null,
        mirrorContact: false
      };
      const floor = this.sweep(this.player, "y", 0.015);
      this.player.grounded = Boolean(floor.hit);
      this.player.mirrorContact = Boolean(floor.hit?.mirror);
      this.fireBuffer = 0;
      this.exitLock = this.exits.some((exit) => overlaps(exit, this.player));
    }
    findDrop(point) {
      const x = clamp(Math.floor(point.x), 0, this.room.cols - 1);
      const y = clamp(Math.floor(point.y), 0, this.room.rows - 1);
      for (let distance = 0; distance <= 4; distance++) {
        for (let dx = -distance; dx <= distance; dx++) {
          const dy = distance - Math.abs(dx);
          for (const sign of dy === 0 ? [1] : [-1, 1]) {
            const box2 = { x: x + dx, y: y + dy * sign, w: 1, h: 1 };
            if (this.fits(box2)) return box2;
          }
        }
      }
      return null;
    }
    refreshMirrors({ room, mirrorTiles, mirrorWinds, mirrors, terrain, winds } = this) {
      mirrorTiles.clear();
      mirrorWinds.length = 0;
      for (const line of mirrors) {
        const axis = line.y + 0.5;
        const left = Math.max(0, Math.floor(line.x));
        const right = Math.min(room.cols, Math.ceil(line.x + line.w));
        for (let y = Math.floor(axis) + 1; y < room.rows; y++) {
          const projectedY = Math.round(2 * axis - y - 1);
          if (projectedY < 0) break;
          for (let x = left; x < right; x++) {
            const tile = terrain[y]?.[x];
            if (solidTile(tile) || tile === "-") {
              const cells = mirrorTiles.get(projectedY) ?? /* @__PURE__ */ new Set();
              cells.add(x);
              mirrorTiles.set(projectedY, cells);
            }
          }
        }
        for (const wind of winds) {
          const x = Math.max(line.x, wind.x);
          const w = Math.min(line.x + line.w, wind.x + wind.w) - x;
          const h = Math.min(bottom(wind) - axis, wind.h);
          if (w <= 0 || h <= 0) continue;
          const y = 2 * axis - bottom(wind);
          const dir = wind.props.dir;
          mirrorWinds.push({
            x,
            y,
            w,
            h,
            wind,
            dir: dir === "up" ? "down" : dir === "down" ? "up" : dir
          });
        }
      }
    }
    *colliders(bounds, exclude, platforms = true, acrossRooms = exclude === this.player) {
      const minX = Math.floor(bounds.x - EPSILON);
      const maxX = Math.floor(bounds.x + bounds.w + EPSILON);
      const minY = Math.floor(bounds.y - EPSILON);
      const maxY = Math.floor(bottom(bounds) + EPSILON);
      const states = /* @__PURE__ */ new Set([this]);
      for (let y = minY; y <= maxY; y++) {
        for (let x = minX; x <= maxX; x++) {
          const outside = x < 0 || x >= this.room.cols || y < 0 || y >= this.room.rows;
          const wx = roomX(this.room) + x;
          const wy = roomY(this.room) + y;
          const neighbor2 = outside && acrossRooms && roomAt(this.rooms, wx, wy);
          const state = neighbor2 ? this.stateFor(neighbor2) : this;
          states.add(state);
          const col = wx - roomX(state.room);
          const row = wy - roomY(state.room);
          const tile = outside && !neighbor2 && (x < 0 || x >= this.room.cols || y < 0) ? "S" : state.terrain[row]?.[col];
          if (solidTile(tile)) yield { x, y, w: 1, h: 1, tile, state, col, row };
          else if (platforms && tile === "-") yield { x, y, w: 1, h: 1, oneWay: true };
          else if (platforms && state.mirrorTiles.get(row)?.has(col)) {
            yield { x, y, w: 1, h: 1, oneWay: true, mirror: true };
          }
        }
      }
      for (const state of states) {
        const dx = roomX(state.room) - roomX(this.room);
        const dy = roomY(state.room) - roomY(this.room);
        for (const entity of this.entityColliders(state, exclude, platforms)) {
          yield state === this ? entity : { ...entity, x: entity.x + dx, y: entity.y + dy, remote: entity };
        }
      }
    }
    *entityColliders(state, exclude, platforms) {
      for (const entity of state.blocks) {
        if (entity !== exclude && !entity.removed && !entity.dissolve) yield entity;
      }
      for (const gate of state.gates) {
        if (gate.open < 1 - EPSILON) yield { ...gate, h: gate.h * (1 - gate.open) };
      }
      for (const plug of state.plugs) if (!plug.removed) yield plug;
      if (platforms) {
        for (const platform of state.platforms) yield { ...platform, oneWay: true, source: platform };
      }
    }
    fits(box2, acrossRooms = false) {
      if (acrossRooms) {
        for (let y = Math.floor(box2.y + EPSILON); y < Math.ceil(bottom(box2) - EPSILON); y++) {
          for (let x = Math.floor(box2.x + EPSILON); x < Math.ceil(box2.x + box2.w - EPSILON); x++) {
            if (!roomAt(this.rooms, roomX(this.room) + x, roomY(this.room) + y)) return false;
          }
        }
        return ![...this.colliders(box2, this.player, false, true)].some(
          (solid) => overlaps(box2, solid)
        );
      }
      return box2.x >= 0 && box2.y >= 0 && box2.x + box2.w <= this.room.cols && bottom(box2) <= this.room.rows && ![...this.colliders(box2, null, false)].some((solid) => overlaps(box2, solid));
    }
    sweep(box2, axis, delta, exclude = box2) {
      if (Math.abs(delta) < EPSILON) return { distance: 0, hit: null };
      const vertical = axis === "y";
      const across = vertical ? "x" : "y";
      const size = vertical ? "h" : "w";
      const otherSize = vertical ? "w" : "h";
      const forward = delta > 0;
      const bounds = {
        ...box2,
        [axis]: box2[axis] + Math.min(0, delta),
        [size]: box2[size] + Math.abs(delta)
      };
      let distance = delta;
      let hit = null;
      for (const solid of this.colliders(bounds, exclude, vertical && forward)) {
        if (!spans(box2[across], box2[otherSize], solid[across], solid[otherSize])) continue;
        const gap = forward ? solid[axis] - (box2[axis] + box2[size]) : solid[axis] + solid[size] - box2[axis];
        if (forward ? gap >= -EPSILON && gap <= distance + EPSILON : gap <= EPSILON && gap >= distance - EPSILON) {
          distance = forward ? Math.max(0, gap) : Math.min(0, gap);
          hit = solid;
        }
      }
      return { distance, hit };
    }
    move(box2, axis, delta) {
      const result = this.sweep(box2, axis, delta);
      box2[axis] += result.distance;
      return result;
    }
    isPressed(plate, box2) {
      const surface = bottom(plate);
      return spans(plate.x + 0.08, plate.w - 0.16, box2.x, box2.w) && Math.abs(bottom(box2) - surface) < 0.19;
    }
    updatePlates() {
      for (const plate of this.plates) {
        const wasPressed = plate.pressed;
        const previousTimer = plate.timer;
        plate.pressed = !this.deathFrames && this.isPressed(plate, this.player) || this.blocks.some(
          (block) => block.type === "bone_box" && !block.removed && this.isPressed(plate, block)
        );
        plate.timer = plate.pressed ? Math.max(0, plate.props.delay) : Math.max(0, plate.timer - STEP);
        plate.active = plate.pressed || plate.timer > EPSILON;
        if (plate.pressed && !wasPressed) this.sound("plate");
        if (!plate.pressed && plate.timer > EPSILON && Math.ceil(previousTimer * 4) !== Math.ceil(plate.timer * 4))
          this.sound("tick");
      }
      for (const gate of this.gates) {
        const wasActive = gate.active;
        gate.active = this.plates.filter((plate) => plate.active && plate.props.channel === gate.props.channel).length >= gate.props.requireCount;
        if (gate.active && !wasActive) this.sound("gate");
        const open = approach(gate.open, gate.active ? 1 : 0, STEP * 5);
        const closingShape = { ...gate, h: gate.h * (1 - open) };
        if (gate.active || ![this.player, ...this.blocks].some(
          (box2) => !box2.removed && !box2.dissolve && overlaps(box2, closingShape)
        )) {
          gate.open = open;
        }
      }
    }
    acidShape(entity) {
      return { x: entity.x, y: entity.startY - entity.rise, w: entity.w, h: entity.h + entity.rise };
    }
    moveBlock(block, axis, delta) {
      const p = this.player;
      const size = axis === "x" ? "w" : "h";
      const across = axis === "x" ? "y" : "x";
      const otherSize = axis === "x" ? "h" : "w";
      const movement3 = this.sweep(block, axis, delta);
      if (spans(block[across], block[otherSize], p[across], p[otherSize])) {
        const gap = delta > 0 ? p[axis] - block[axis] - block[size] : p[axis] + p[size] - block[axis];
        if (delta > 0 ? gap >= -EPSILON && gap < movement3.distance : gap <= EPSILON && gap > movement3.distance) {
          movement3.distance = delta > 0 ? Math.max(0, gap) : Math.min(0, gap);
          movement3.hit = p;
        }
      }
      block[axis] += movement3.distance;
      return movement3;
    }
    updateBlocks() {
      for (const block of this.blocks) {
        if (block.removed) continue;
        if (block.dissolve > 0) {
          block.dissolve += STEP;
          if (block.dissolve >= 0.4) block.removed = true;
          continue;
        }
        const verticalSlide = block.slide?.axis === "y";
        if (block.slide) {
          const { axis, remaining } = block.slide;
          const delta = Math.sign(remaining) * Math.min(Math.abs(remaining), STEP * shrimp.boneBoxSlideSpeed);
          const slide = this.moveBlock(block, axis, delta);
          block.slide.remaining -= slide.distance;
          if (slide.hit || Math.abs(block.slide.remaining) < EPSILON) block.slide = null;
        }
        if (verticalSlide) {
          block.vy = 0;
        } else {
          block.vy = Math.min(FALL_SPEED, block.vy + GRAVITY * STEP);
          const drop = this.moveBlock(block, "y", block.vy * STEP);
          if (drop.hit) block.vy = 0;
        }
        if (block.y > this.room.rows + 2) block.removed = true;
        if (block.type !== "salt_block") continue;
        const acid = this.acids.find(
          (entity) => (!block.props.channel || block.props.channel === entity.props.channel) && overlaps(block, this.acidShape(entity))
        );
        if (acid) {
          block.dissolve = STEP;
          this.sound("dissolve");
          for (const basin of this.acids.filter(
            (entity) => entity === acid || acid.props.channel && entity.props.channel === acid.props.channel
          )) {
            basin.targetRise = clamp(
              basin.targetRise + Math.max(0, basin.props.risePerSalt),
              0,
              basin.startY
            );
          }
          this.effect("acidSplash", centerX(block), centerY(block), "#b8ffe1", 0.55);
        }
      }
    }
    updateLiquids() {
      for (const acid of this.acids) acid.rise = approach(acid.rise, acid.targetRise, STEP * 3.4);
      for (const platform of this.platforms) {
        const acids = this.acids.filter(
          (acid) => acid.props.channel && acid.props.channel === platform.props.channel
        );
        const local = acids.filter((acid) => spans(acid.x, acid.w, platform.x, platform.w));
        const rise = Math.max(0, ...(local.length ? local : acids).map((acid) => acid.rise));
        const dy = Math.max(0, platform.startY - rise) - platform.y;
        if (Math.abs(dy) < EPSILON) continue;
        for (const box2 of [
          this.player,
          ...this.blocks.filter((item) => !item.removed && !item.dissolve)
        ]) {
          if (spans(box2.x, box2.w, platform.x, platform.w) && bottom(box2) <= platform.y + EPSILON && bottom(box2) >= platform.y + dy - EPSILON) {
            this.move(box2, "y", platform.y + dy - bottom(box2));
          }
        }
        platform.y += dy;
      }
    }
    resizePlayer(inflate) {
      const p = this.player;
      const size = inflate ? puffer.size : 1;
      if (size === p.w) return;
      const anchor = { x: centerX(p) - size / 2, y: bottom(p) - size, w: size, h: size };
      if (inflate) {
        for (const dy of [0, 0.25, 0.5, -0.25]) {
          for (const dx of [0, -0.25, 0.25, -0.5, 0.5]) {
            const resized = { ...anchor, x: anchor.x + dx, y: anchor.y + dy };
            if (this.fits(resized, true)) {
              Object.assign(p, resized, { inflated: true });
              return;
            }
          }
        }
      } else {
        Object.assign(p, anchor, { inflated: false });
      }
    }
    findWall() {
      const p = this.player;
      for (const [axis, direction] of [
        ["x", -1],
        ["x", 1],
        ["y", -1]
      ]) {
        const gap = this.sweep(p, axis, direction * octopus.clingReach);
        if (gap.hit?.tile === "S" || gap.hit?.tile === "H") return { axis, direction, ...gap };
      }
      return null;
    }
    updatePlugs(held) {
      const p = this.player;
      for (const plug of this.plugs) {
        if (plug.removed) continue;
        plug.shake = Math.max(0, plug.shake - STEP);
        const reach = octopus.plugReach;
        const range = {
          x: plug.x - reach,
          y: plug.y - reach,
          w: plug.w + 2 * reach,
          h: plug.h + 2 * reach
        };
        const pulling = plug.pull > 0;
        plug.pull = held && overlaps(range, p) ? plug.pull + STEP : 0;
        if (plug.pull > 0 && !pulling) this.sound("suction");
        if (plug.pull + EPSILON < octopus.plugHoldSeconds) continue;
        plug.removed = true;
        this.hitstop = 2;
        this.sound("unplug");
        this.effect("chips", centerX(plug), centerY(plug), "#ffdfb5");
        if (plug.props.channel) {
          for (const wind of this.winds) {
            if (wind.props.channel !== plug.props.channel) continue;
            wind.props.active = true;
            this.effect("flash", wind.x, wind.y, "#a8fff4", 0.45, { w: wind.w, h: wind.h });
          }
        }
      }
    }
    ray(dir) {
      const p = this.player;
      const [dx, dy] = dir;
      const reach = shrimp.reach;
      const origin = {
        x: centerX(p) + dx * p.w / 2,
        y: centerY(p) + dy * p.h / 2
      };
      const half = shrimp.sweepWidth / 2;
      const bounds = {
        x: origin.x + Math.min(0, dx * reach) - (dx ? 0 : half),
        y: origin.y + Math.min(0, dy * reach) - (dy ? 0 : half),
        w: dx ? reach : shrimp.sweepWidth,
        h: dy ? reach : shrimp.sweepWidth
      };
      const intersections = [];
      const targets = [
        ...this.colliders(bounds, p, false),
        ...this.entities.filter((entity) => entity.type === "candle")
      ];
      for (const target of targets) {
        const across = dx ? "y" : "x";
        const size = dx ? "h" : "w";
        const axis = dx ? "x" : "y";
        const length = dx ? "w" : "h";
        const sign = dx || dy;
        if (!spans(origin[across] - half, shrimp.sweepWidth, target[across], target[size])) continue;
        const near = sign > 0 ? target[axis] : target[axis] + target[length];
        const far = sign > 0 ? target[axis] + target[length] : target[axis];
        const distance2 = (near - origin[axis]) * sign;
        if ((far - origin[axis]) * sign <= EPSILON || distance2 > reach + EPSILON) continue;
        intersections.push({ target, distance: Math.max(0, distance2) });
      }
      intersections.sort((a, b) => a.distance - b.distance);
      let distance = reach;
      let hit = null;
      for (const intersection of intersections) {
        if (intersection.target.type === "candle") {
          intersection.target.props.lit = true;
          continue;
        }
        ({ target: hit, distance } = intersection);
        break;
      }
      return { hit, x: origin.x + dx * distance, y: origin.y + dy * distance, origin };
    }
    effect(kind, x, y, color, duration = 0.32, extra = {}) {
      this.effects.push({ kind, x, y, color, age: 0, duration, ...extra });
    }
    showTip(text) {
      this.tip = { text, until: this.time + 1.5 };
    }
    startRecoil(p, distance, duration = shrimp.recoilSeconds) {
      p.recoil = { distance, duration, elapsed: 0 };
      p.vx = recoilSpeed(0) * distance / duration;
    }
    fire(aim) {
      const p = this.player;
      const [dx, dy] = DIRECTIONS[aim] ?? [p.facing, 0];
      const { hit, x, y, origin } = this.ray([dx, dy]);
      const hard = hit?.tile === "H" || hit?.type === "bone_box" || hit?.type === "gate";
      const soft = hit?.tile === "S";
      p.shotCooldown = shrimp.cooldownSeconds;
      if (dx) p.facing = dx;
      const color = soft ? "#d49ae8" : hard ? "#e4ffff" : "#7cf7ef";
      this.effect("trace", x, y, color, 0.13, { origin });
      this.effect("ring", x, y, color, soft ? 0.28 : 0.36, { soft, hard: Boolean(hard), shot: true });
      p.pose = { kind: dx ? "side" : "vertical", until: this.time + 0.15 };
      this.effect("chips", x, y, color, 0.19);
      const brittle = hit?.tile === "B";
      this.sound(
        brittle ? "crack" : hard ? "hard" : soft || hit?.type === "bone_plug" ? "soft" : "air"
      );
      if (brittle) {
        const { state, col, row } = hit;
        const terrain = state.terrain;
        terrain[row] = terrain[row].slice(0, col) + "." + terrain[row].slice(col + 1);
        this.refreshMirrors(state);
        this.effect("chips", hit.x + 0.5, hit.y + 0.5, "#f2af91");
      }
      const entity = hit?.remote ?? hit;
      if (entity?.type === "bone_box" && !entity.slide) {
        entity.slide = { axis: dx ? "x" : "y", remaining: (dx || dy) * shrimp.boneBoxSlideTiles };
      }
      if (hit?.type === "bone_plug") {
        entity.shake = 0.36;
        entity.shakeDir = [dx, dy];
        this.showTip("虾打不碎，需章鱼按住 L 拔出");
        return false;
      }
      if (soft) {
        this.showTip("软肉壁无法借力");
        return false;
      }
      if (!hard && !p.airShot && !p.grounded) return false;
      if (!hard) p.airShot = false;
      const distance = (hard ? shrimp.hardRecoilTiles : shrimp.airRecoilTiles) * (p.inflated ? shrimp.inflatedMultiplier : 1);
      if (hard) {
        this.hitstop = shrimp.hardHitstopFrames;
        this.shake = 0.19;
        this.effect("flash", hit.x, hit.y, "#f0ffff", 0.13, { w: hit.w, h: hit.h });
      }
      p.recoil = null;
      if (dx) this.startRecoil(p, -dx * distance);
      else p.vx = 0;
      p.glide = dx ? shrimp.glideSeconds : 0;
      p.trail = [this.trailSample(p)];
      p.downRecoil = dy === -1 ? distance : 0;
      p.vy = dy ? -dy * Math.sqrt(2 * GRAVITY * distance) : 0;
      if (dx && hard)
        p.vy = -Math.sqrt(
          2 * GRAVITY * shrimp.hardSideLiftTiles * (p.inflated ? shrimp.inflatedMultiplier : 1)
        );
      if (dx && p.cling && !hard) p.vy = -7;
      p.grounded = false;
      p.coyote = 0;
      p.jumpCut = false;
      p.skillFlight = true;
      p.cling = null;
      p.clingCooldown = octopus.shotReleaseCooldownSeconds;
      if (dy === 1) p.mirrorContact = false;
      return true;
    }
    trailSample(p) {
      return { x: p.x, y: p.y, w: p.w, h: p.h, facing: p.facing, puff: p.puff };
    }
    windAt(p) {
      let x = 0;
      let y = 0;
      const apply = (zone, wind, dir) => {
        if (wind.removed || wind.props.active === false || !overlaps(p, zone)) return;
        const direction = DIRECTIONS[dir] ?? DIRECTIONS.right;
        const strength = clamp(Number(wind.props.strength) || 0, 0, puffer.maxWindStrength);
        x += direction[0] * strength;
        y += direction[1] * strength;
      };
      for (const wind of this.winds) apply(wind, wind, wind.props.dir);
      for (const projection of this.mirrorWinds) apply(projection, projection.wind, projection.dir);
      return { x, y };
    }
    walk(p, dx, tentacle) {
      const direction = Math.sign(dx);
      if (direction === 0) return;
      const movement3 = this.sweep(p, "x", dx);
      const hit = movement3.hit;
      const canPush = !p.inflated && hit && BLOCK_TYPES.has(hit.type) && !hit.slide && !hit.remote;
      p.pushing = Boolean(canPush);
      if (canPush) {
        hit.x += this.sweep(hit, "x", dx - movement3.distance).distance;
      }
      const travel = this.move(p, "x", dx);
      if (tentacle && !p.inflated && Math.abs(travel.distance) > EPSILON) {
        const previous = { ...p, x: p.x - travel.distance };
        const grab = this.sweep(previous, "x", -direction * octopus.boxPullReach, p).hit;
        if (grab?.type === "bone_box" && !grab.slide && !grab.remote) {
          const movement4 = this.sweep(grab, "x", travel.distance).distance;
          grab.x += movement4;
          p.pullBox = grab;
        }
      }
      if (travel.hit && Math.abs(travel.distance - dx) > EPSILON) p.vx = 0;
    }
    updatePlayer(input, jumpPressed) {
      const p = this.player;
      const horizontal = clamp(input.x ?? 0, -1, 1);
      const vertical = clamp(input.y ?? 0, -1, 1);
      const tentacle = this.abilities.octopus && input.tentacle;
      const wasGrounded = p.grounded;
      const wasMirrored = p.mirrorContact;
      const wasInflated = p.inflated;
      const wasClinging = p.cling;
      p.pullBox = null;
      p.pushing = false;
      const hat = Boolean(tentacle && !input.inflate);
      if (hat && !p.hatOn) {
        p.hatAt = this.time;
        this.sound("hat");
      }
      p.hatOn = hat;
      this.resizePlayer(this.abilities.puffer && input.inflate);
      p.puffVelocity = (p.puffVelocity + ((p.inflated ? puffer.size : 1) - p.puff) * 420 * STEP) * Math.exp(-(p.inflated ? 13 : 24) * STEP);
      p.puff += p.puffVelocity * STEP;
      if (p.inflated && !wasInflated) {
        this.effect("ring", centerX(p), centerY(p), "#a1ffe8", 0.28);
        this.effect("bubbles", centerX(p), centerY(p), "#b5ffeb", 0.32);
        p.inflatedAt = this.time;
        this.sound("puff");
      } else if (wasInflated && !p.inflated) this.sound("deflate");
      p.buffer = jumpPressed ? movement.jumpBufferSeconds : Math.max(0, p.buffer - STEP);
      p.coyote = p.grounded ? movement.coyoteSeconds : Math.max(0, p.coyote - STEP);
      p.clingCooldown = Math.max(0, p.clingCooldown - STEP);
      p.shotCooldown = Math.max(0, p.shotCooldown - STEP);
      p.cling = tentacle && !p.recoil && !p.downRecoil && p.clingCooldown <= EPSILON ? this.findWall() : null;
      if (p.cling && !wasClinging) this.sound("suction");
      if (p.cling?.axis === "x") p.facing = p.cling.direction;
      const trigger = this.abilities.shrimp && this.fireBuffer > 0 && p.shotCooldown <= EPSILON;
      if (trigger) this.fireBuffer = 0;
      const fired = trigger && this.fire(this.queuedAim);
      if (fired && this.hitstop) return;
      if (trigger && !fired && p.cling) {
        if (p.cling.axis === "x") this.startRecoil(p, -p.cling.direction * 0.4, 0.08);
        p.vy = p.cling.axis === "x" ? -3 : 4;
        p.cling = null;
        p.clingCooldown = octopus.releaseCooldownSeconds;
      }
      if (fired) p.buffer = 0;
      if (p.buffer > 0 && (p.coyote > 0 || p.cling)) {
        if (p.cling?.axis === "x") p.vx = -p.cling.direction * WALK_SPEED;
        const ceiling = p.cling?.axis === "y";
        p.vy = (ceiling ? 1 : -1) * Math.sqrt(2 * GRAVITY * movement.jumpHeight);
        p.grounded = false;
        p.coyote = 0;
        p.buffer = 0;
        p.cling = null;
        p.clingCooldown = octopus.releaseCooldownSeconds;
        p.jumpCut = !ceiling;
        p.skillFlight = false;
        p.pose = { kind: "vertical", until: this.time + 0.12 };
        this.sound("jump");
      }
      if (p.jumpCut && !input.jump && p.vy < 0) {
        p.vy *= movement.jumpCut;
        p.jumpCut = false;
      }
      if (p.cling) {
        p[p.cling.axis] += p.cling.distance;
        p.vx = 0;
        p.vy = 0;
        if (p.cling.axis === "x") this.move(p, "y", vertical * octopus.clingSpeed * STEP);
        else this.move(p, "x", horizontal * octopus.clingSpeed * STEP);
        p.grounded = Boolean(this.sweep(p, "y", 0.015).hit);
        if (p.grounded) p.airShot = true;
        p.mirrorContact = false;
        if ((p.cling.axis === "x" ? vertical : horizontal) && this.time >= (p.nextClimb ?? 0)) {
          this.sound("climb");
          p.nextClimb = this.time + 0.32;
        }
        return;
      }
      const wind = p.inflated ? this.windAt(p) : { x: 0, y: 0 };
      if (horizontal && !fired) p.facing = horizontal;
      if (p.recoil) {
        const { distance, duration, elapsed } = p.recoil;
        const before = elapsed / duration;
        const after = Math.min(1, (elapsed + STEP) / duration);
        const travel = this.move(p, "x", distance * (recoilProgress(after) - recoilProgress(before)));
        p.recoil.elapsed += STEP;
        p.vx = travel.hit ? 0 : recoilSpeed(after) * distance / duration;
        if (travel.hit || after === 1) p.recoil = null;
      } else {
        const target = horizontal * (p.inflated ? puffer.walkSpeed : WALK_SPEED) + wind.x * puffer.horizontalWindSpeed;
        p.vx = approach(p.vx, target, STEP * (wind.x || p.grounded ? 105 : 67));
        this.walk(p, p.vx * STEP, tentacle);
      }
      let gravity = p.inflated && p.vy >= 0 ? GRAVITY * puffer.fallGravityMultiplier : GRAVITY;
      if (!p.grounded && !p.skillFlight && Math.abs(p.vy) < movement.apexSpeed)
        gravity *= movement.apexGravityMultiplier;
      if (p.glide > 0) {
        const fraction = Math.min(1, p.glide / STEP);
        gravity *= 1 - fraction * (1 - shrimp.glideGravityMultiplier);
        p.glide = Math.max(0, p.glide - STEP);
      }
      const previous = p.vy;
      if (p.downRecoil > EPSILON) {
        p.vy = Math.max(0, p.vy - GRAVITY * STEP);
      } else if (wind.y) {
        p.vy = approach(
          p.vy,
          wind.y * puffer.verticalWindSpeed,
          STEP * puffer.verticalWindAcceleration
        );
      } else {
        const limit = p.inflated ? FALL_SPEED * puffer.fallSpeedMultiplier : FALL_SPEED;
        if (p.vy > limit && p.inflated) {
          const excess = (p.vy - limit) * Math.exp(-38 * STEP);
          p.vy = limit + (excess < 0.12 ? 0 : excess);
        } else p.vy = Math.min(limit, p.vy + gravity * STEP);
      }
      let dy = (p.vy + previous) * 0.5 * STEP;
      if (p.downRecoil > EPSILON) {
        dy = p.vy <= EPSILON ? p.downRecoil : Math.min(dy, p.downRecoil);
        p.downRecoil = Math.max(0, p.downRecoil - dy);
      }
      const verticalTravel = this.move(p, "y", dy);
      p.grounded = dy > 0 && Boolean(verticalTravel.hit);
      p.mirrorContact = p.grounded && Boolean(verticalTravel.hit.mirror);
      if (p.mirrorContact && (!wasMirrored || Math.abs(p.vx) > 0.5 && this.time >= p.rippleAt)) {
        this.effect("ripple", centerX(p), bottom(p), "#adfff7", 0.38);
        p.rippleAt = this.time + 0.2;
      }
      if (verticalTravel.hit) {
        p.vy = 0;
        p.downRecoil = 0;
      }
      if (p.grounded) {
        if (horizontal && Math.abs(p.vx) > 0.4 && this.time >= (p.nextStep ?? 0)) {
          const floor = verticalTravel.hit;
          this.sound(
            p.pushing || p.pullBox ? "push" : floor?.tile === "S" ? "stepFlesh" : "stepBone"
          );
          p.nextStep = this.time + 0.31;
        }
        p.airShot = true;
        p.skillFlight = false;
        if (!wasGrounded && previous > 2.4) {
          p.pose = { kind: "side", until: this.time + 0.12 };
          this.effect("dust", centerX(p), bottom(p), "#c9abbf", 0.21);
          p.landedAt = this.time;
          this.sound("land");
        }
      }
      if (p.trail.length) {
        if (p.skillFlight && (p.recoil || p.glide > 0 || this.time < (p.pose?.until ?? 0)))
          p.trail = [this.trailSample(p), ...p.trail].slice(0, 4);
        else p.trail.pop();
      }
      if (p.inflated && (wind.x || wind.y) && this.time >= (p.windTrailAt ?? 0)) {
        if (this.time >= (p.nextWind ?? 0)) {
          this.sound("wind");
          p.nextWind = this.time + 1.2;
        }
        const speed = Math.max(1, Math.hypot(p.vx, p.vy));
        this.effect(
          "stream",
          centerX(p) - p.vx / speed * 0.72,
          centerY(p) - p.vy / speed * 0.72,
          "#a0f5ef",
          0.27,
          { vx: p.vx / speed, vy: p.vy / speed }
        );
        p.windTrailAt = this.time + 0.045;
      }
    }
    crossRoomEdge() {
      const p = this.player;
      const from = this.room;
      const x = roomX(from) + centerX(p);
      const y = roomY(from) + centerY(p);
      if (containsCell(from, x, y)) return;
      const target = roomAt(this.rooms, x, y);
      if (!target) return;
      const state = this.stateFor(target);
      const dx = roomX(from) - roomX(target);
      const dy = roomY(from) - roomY(target);
      if (solidTile(state.terrain[Math.floor(centerY(p) + dy)]?.[Math.floor(centerX(p) + dx)]))
        return;
      const rebase = (point) => {
        point.x += dx;
        point.y += dy;
      };
      rebase(p);
      for (const point of p.trail) rebase(point);
      for (const effect of this.effects) {
        rebase(effect);
        if (effect.origin) rebase(effect.origin);
      }
      p.pullBox = null;
      this.enterRoom(target);
    }
    updateHazards() {
      const p = this.player;
      if (p.y > this.room.rows + 0.5 || this.acids.some((acid) => overlaps(p, this.acidShape(acid))) || this.hazards.some(
        (hazard) => hazard.type === "spike" ? overlaps(p, spikeBounds(hazard)) : teethGeometry(hazard, this.time).some((jaw) => overlaps(p, jaw))
      )) {
        this.deathFrames = 9;
        this.sound("death");
        return;
      }
      const exit = this.exits.find((entity) => overlaps(p, entity));
      if (!exit) this.exitLock = false;
      else if (!this.exitLock) {
        this.exitLock = true;
        this.sound("exit");
        this.transition = { room: exit.props.toRoom, spawnId: exit.props.toSpawnId };
      }
    }
    step(input = {}) {
      this.queuedJump ||= Boolean(input.jumpPressed);
      if (input.firePressed) {
        this.fireBuffer = shrimp.fireBufferSeconds;
        this.queuedAim = input.aim ?? (input.y ? input.y < 0 ? "up" : "down" : input.x ? input.x < 0 ? "left" : "right" : this.player.facing < 0 ? "left" : "right");
      }
      this.shake = Math.max(0, this.shake - STEP);
      for (const effect of this.effects) effect.age += STEP;
      this.effects = this.effects.filter((effect) => effect.age < effect.duration);
      if (this.hitstop > 0) {
        this.hitstop--;
        this.fireBuffer = Math.max(0, this.fireBuffer - STEP);
        return;
      }
      this.time += STEP;
      for (const jaw of this.hazards) {
        if (jaw.type !== "teeth" || Math.abs(jaw.x - this.player.x) > 10) continue;
        const period = Math.max(0.25, jaw.props.period ?? 2.4);
        const cycle = Math.floor(this.time / period + (jaw.props.phase ?? 0));
        if (jaw.lastCycle !== void 0 && cycle !== jaw.lastCycle) this.sound("snap");
        jaw.lastCycle = cycle;
      }
      if (this.tip && this.time >= this.tip.until) this.tip = null;
      this.updateBlocks();
      this.updateLiquids();
      if (this.deathFrames) {
        if (!--this.deathFrames) this.respawn();
      } else {
        this.updatePlayer(input, this.queuedJump);
        if (!this.hitstop) {
          this.crossRoomEdge();
          this.updatePlugs(this.abilities.octopus && input.tentacle);
          this.updateHazards();
        }
      }
      this.queuedJump = false;
      this.fireBuffer = Math.max(0, this.fireBuffer - STEP);
      this.updatePlates();
    }
  };
  var aimByKey = {
    KeyW: "up",
    ArrowUp: "up",
    KeyS: "down",
    ArrowDown: "down",
    KeyA: "left",
    ArrowLeft: "left",
    KeyD: "right",
    ArrowRight: "right"
  };
  var playKeys = /* @__PURE__ */ new Set([...Object.keys(aimByKey), "Space", "KeyJ", "KeyK", "KeyL", "KeyR"]);

  // campaign/instruments.js
  var rotate = (mask) => (mask << 1 | mask >> 3) & 15;
  function dimensions(board) {
    if (board.kind === "organ") return [board.width, board.height];
    if (board.kind === "hold")
      return [board.layout[0].length, board.layout.length];
    return [board.cols.length, board.rows.length];
  }
  function initialBoard(board) {
    const [w, h] = dimensions(board);
    if (board.kind === "organ") return { cells: [...board.pipes] };
    if (board.kind === "hold")
      return { boxes: [...board.boxes], player: board.player };
    return { cells: Array(w * h).fill(0) };
  }
  function neighbor(cell, d, w, h) {
    if (d === 0 && cell < w || d === 1 && cell % w === w - 1 || d === 2 && cell >= w * (h - 1) || d === 3 && cell % w === 0)
      return -1;
    return cell + [-w, 1, w, -1][d];
  }
  function flow(board, cells) {
    const [w, h] = dimensions(board), filled = /* @__PURE__ */ new Set([board.root]), queue = [board.root];
    let leaks = 0;
    for (const cell of queue)
      for (let d = 0; d < 4; d++) {
        if (!(cells[cell] & 1 << d)) continue;
        const next = neighbor(cell, d, w, h);
        if (next < 0 || !(cells[next] & 1 << (d + 2) % 4)) {
          leaks++;
          continue;
        }
        if (!filled.has(next)) {
          filled.add(next);
          queue.push(next);
        }
      }
    return { filled, leaks };
  }
  var groups = (values) => values.map((n) => n === 1 ? "#" : ".").join("").split(/\.+/).filter(Boolean).map((s) => s.length).join(",");
  function solved(board, state) {
    if (board.kind === "hold")
      return board.targets.every((t2) => state.boxes.includes(t2));
    if (board.kind === "organ") {
      const { filled, leaks } = flow(board, state.cells);
      return !leaks && filled.size === board.pipes.filter(Boolean).length;
    }
    const [w, h] = dimensions(board);
    return board.rows.every(
      (clue, y) => groups(state.cells.slice(y * w, (y + 1) * w)) === clue.join(",")
    ) && board.cols.every(
      (clue, x) => groups(Array.from({ length: h }, (_, y) => state.cells[x + y * w])) === clue.join(",")
    );
  }
  function operate(board, state, action) {
    const [w, h] = dimensions(board);
    if (board.kind === "hold") {
      const d = action.direction;
      if (!Number.isInteger(d) || d < 0 || d > 3) return false;
      const free = (i) => i >= 0 && board.layout[Math.floor(i / w)]?.[i % w] !== "#";
      const next = neighbor(state.player, d, w, h);
      if (!free(next)) return false;
      const box2 = state.boxes.indexOf(next);
      if (box2 >= 0) {
        const to = neighbor(next, d, w, h);
        if (!free(to) || state.boxes.includes(to)) return false;
        state.boxes[box2] = to;
      }
      state.player = next;
    } else {
      const i = action.cell;
      if (!Number.isInteger(i) || i < 0 || i >= w * h) return false;
      if (board.kind === "organ") {
        if (!state.cells[i] || rotate(state.cells[i]) === state.cells[i])
          return false;
        state.cells[i] = rotate(state.cells[i]);
      } else {
        if (![-1, 0, 1].includes(action.mark) || state.cells[i] === action.mark)
          return false;
        state.cells[i] = action.mark;
      }
    }
    return true;
  }

  // campaign/campaign-engine.js
  var { movement: movement2, shrimp: shrimp2, octopus: octopus2 } = physics_default;
  var skills = ["shrimp", "puffer", "octopus"];
  var directions = [
    "right",
    "downRight",
    "down",
    "downLeft",
    "left",
    "upLeft",
    "up",
    "upRight"
  ];
  var normals = [
    [1, 0],
    [1, 1],
    [0, 1],
    [-1, 1],
    [-1, 0],
    [-1, -1],
    [0, -1],
    [1, -1]
  ];
  var unit = normals.map(([x, y]) => [
    x / Math.hypot(x, y),
    y / Math.hypot(x, y)
  ]);
  var clamp2 = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
  var cx = (b) => b.x + b.w / 2;
  var cy = (b) => b.y + b.h / 2;
  var bottom2 = (b) => b.y + b.h;
  var touch = (a, b, pad = 0) => a.x + a.w + pad > b.x && b.x + b.w + pad > a.x && bottom2(a) + pad > b.y && bottom2(b) + pad > a.y;
  var feetOn = (p, b) => p.x + p.w > b.x + 0.02 && p.x < b.x + b.w - 0.02 && Math.abs(bottom2(p) - b.y) < 0.06;
  var copy2 = (value) => structuredClone(value);
  var dynamicKeys = [
    "x",
    "y",
    "vy",
    "slide",
    "dissolve",
    "open",
    "timer",
    "rise",
    "targetRise",
    "removed",
    "active",
    "pressed",
    "latched",
    "crumble",
    "opened",
    "taken",
    "seen",
    "pull",
    "blocked",
    "discovered"
  ];
  var playerFields = [
    "x",
    "y",
    "w",
    "h",
    "vx",
    "vy",
    "inflated",
    "facing",
    "airShot",
    "grounded",
    "puff",
    "puffVelocity",
    "coyote",
    "buffer",
    "jumpCut",
    "skillFlight",
    "hardLaunch",
    "shotCooldown",
    "downRecoil",
    "recoil",
    "glide",
    "trail",
    "pose",
    "clingCooldown",
    "mirrorContact",
    "rippleAt"
  ];
  var activePhase = (e, t2) => !e.props.period || (t2 / Math.max(0.2, e.props.period) + (e.props.phase || 0)) % 1 < (e.props.duty ?? 0.42);
  function aim8(dx, dy) {
    return directions[(Math.round(Math.atan2(dy, dx) / (Math.PI / 4)) + 8) % 8];
  }
  function vector(aim, facing) {
    if (Array.isArray(aim)) aim = aim8(...aim);
    if (typeof aim === "object" && aim) aim = aim8(aim.x, aim.y);
    return unit[directions.indexOf(aim)] ?? [Math.sign(facing) || 1, 0];
  }
  function rayDistance(origin, dx, dy, b, pad, reach) {
    let near = 0, far = reach;
    for (const [key, size, d] of [
      ["x", "w", dx],
      ["y", "h", dy]
    ]) {
      const a = b[key] - pad - origin[key], z = b[key] + b[size] + pad - origin[key];
      if (!d) {
        if (a > 0 || z < 0) return Infinity;
        continue;
      }
      near = Math.max(near, Math.min(a / d, z / d));
      far = Math.min(far, Math.max(a / d, z / d));
      if (near > far) return Infinity;
    }
    return near;
  }
  var CampaignEngine = class extends PlayWorld {
    constructor(project, { save, sound, roomId, abilities: overrides } = {}) {
      if (project.rooms.some(
        (r) => !Number.isInteger(r.act) || r.act < 1 || r.act > 6
      )) {
        project = {
          ...project,
          rooms: project.rooms.map((r) => ({
            ...r,
            act: Number.isInteger(r.act) && r.act >= 1 && r.act <= 6 ? r.act : 1
          }))
        };
      }
      const id = project.campaign?.id ?? project.name ?? "whale-requiem";
      const record = save?.version === 1 && save.campaign === id ? save : null;
      const start = project.rooms.find((r) => r.id === project.campaign?.startRoom) ?? project.rooms[0];
      const current = project.rooms.find((r) => r.id === (roomId ?? record?.roomId)) ?? start;
      const abilities = Object.fromEntries(
        skills.map((s) => [
          s,
          Boolean(overrides?.[s] ?? record?.progress?.abilities?.[s])
        ])
      );
      super(current, { project, sound, abilities });
      this.campaignId = id;
      this.progress = {
        flags: {},
        knowledge: [],
        visited: [current.id],
        spirits: [],
        hearts: 3,
        completed: false,
        checkpoint: {
          roomId: start.id,
          spawnId: start.entities.find((e) => e.type === "spawn")?.id
        },
        ...copy2(record?.progress ?? {}),
        abilities
      };
      this.progress.stats ??= {
        falls: 0,
        hits: 0,
        resets: 0,
        deaths: 0,
        shots: 0
      };
      this.progress.oranges ??= project.rooms.reduce(
        (count, r) => count + r.entities.filter(
          (e) => e.type === "orange" && this.progress.flags[r.id + "/" + e.id]
        ).length,
        0
      );
      this.progress.rubbings ??= {};
      this.events = [];
      this.archived = copy2(record?.rooms ?? {});
      this.time = Number(record?.time) || 0;
      this.go(current.id, record?.spawnId, record?.player);
      if (record?.player && this.fits(record.player)) {
        for (const field of playerFields)
          if (record.player[field] !== void 0)
            this.player[field] = copy2(record.player[field]);
        this.puffed = this.player.inflated;
        const resume = record.resume ?? {};
        for (const field of [
          "maxDepth",
          "hitstop",
          "cargoTime",
          "altarContact",
          "exitLock",
          "lastWall"
        ])
          if (resume[field] !== void 0) this[field] = resume[field];
        this.cargo = this.blocks.find((b) => b.id === resume.cargoId && !b.removed) ?? null;
      }
      if (record?.safe && this.fits({ ...record.safe, w: 1, h: 1 }))
        this.safe = record.safe;
      if (record?.head && this.progress.flags.chase)
        this.head = copy2(record.head);
      this.immune = record?.immune ?? 0;
      this.resonance = record?.resonance ?? null;
      this.events = [];
    }
    publish(type, fields = {}) {
      this.events.push({ type, ...fields });
    }
    know(id) {
      if (!id || this.progress.knowledge.includes(id)) return;
      this.progress.knowledge.push(id);
      this.publish("knowledge", { id });
    }
    key(e) {
      return this.room.id + "/" + e.id;
    }
    has(key) {
      return Boolean(this.abilities[key] || this.progress.flags[key]);
    }
    eligible(e) {
      const keys = e.props.requires ?? [];
      return (Array.isArray(keys) ? keys : [keys]).every((key) => this.has(key));
    }
    mark(e) {
      this.progress.flags[this.key(e)] = true;
      if (e.props.flag) this.progress.flags[e.props.flag] = true;
      this.know(e.props.knowledge);
      this.publish("save");
    }
    captureRoom(state) {
      return {
        terrain: [...state.terrain],
        entities: Object.fromEntries(
          state.entities.map((e) => [
            e.id,
            {
              ...Object.fromEntries(
                dynamicKeys.filter((k) => e[k] !== void 0).map((k) => [k, copy2(e[k])])
              ),
              lit: e.props.lit,
              windActive: e.type === "wind" ? e.props.active : void 0
            }
          ])
        )
      };
    }
    snapshot() {
      const rooms = { ...this.archived };
      for (const state of this.roomStates.values())
        rooms[state.room.id] = this.captureRoom(state);
      const player2 = Object.fromEntries(
        playerFields.filter((k) => this.player[k] !== void 0).map((k) => [k, this.player[k]])
      );
      const resume = {
        maxDepth: this.maxDepth,
        hitstop: this.hitstop,
        cargoTime: this.cargoTime,
        cargoId: this.cargo?.id,
        altarContact: this.altarContact,
        exitLock: this.exitLock,
        lastWall: this.lastWall
      };
      return copy2({
        version: 1,
        campaign: this.campaignId,
        roomId: this.room.id,
        spawnId: this.spawn?.id,
        progress: this.progress,
        time: this.time,
        rooms,
        player: player2,
        resume,
        head: this.head,
        safe: this.safe,
        immune: this.immune,
        resonance: this.resonance
      });
    }
    restoreRoom(record) {
      if (record?.terrain?.length === this.room.rows && record.terrain.every(
        (row) => typeof row === "string" && row.length === this.room.cols
      )) {
        this.terrain.splice(0, this.terrain.length, ...record.terrain);
        this.refreshMirrors();
      }
      for (const e of this.entities) {
        const state = record?.entities?.[e.id];
        if (state) {
          for (const k of dynamicKeys)
            if (state[k] !== void 0) e[k] = copy2(state[k]);
          if (state.lit !== void 0) e.props.lit = state.lit;
          if (state.windActive !== void 0) e.props.active = state.windActive;
        }
        if (!this.progress.flags[this.key(e)]) continue;
        switch (e.type) {
          case "spirit":
          case "spirit_echo":
          case "orange":
          case "lore":
            e.taken = true;
            break;
          case "gate":
            e.latched = true;
            e.open = 1;
            break;
          case "candle":
            e.props.lit = true;
            break;
          case "exit":
            e.latched = true;
            break;
          case "valve":
          case "lever":
            e.opened = true;
            break;
          case "heavy_anchor":
          case "trapdoor":
          case "bone_plug":
          case "brain":
          case "final_tooth":
            e.removed = true;
            break;
        }
      }
      for (const plug of this.entities.filter(
        (e) => e.removed && ["heavy_anchor", "bone_plug"].includes(e.type)
      ))
        this.openWind(plug);
    }
    go(roomId, spawnId, position) {
      const room = this.rooms.find((r) => r.id === roomId);
      if (!room) return false;
      this.enterRoom(room, spawnId);
      this.restoreRoom(this.archived[roomId]);
      delete this.archived[roomId];
      this.respawn();
      if (position && this.fits({ x: position.x, y: position.y, w: 1, h: 1 }))
        Object.assign(this.player, { x: position.x, y: position.y });
      this.safe = { x: this.player.x, y: this.player.y };
      this.puffed = false;
      this.held = null;
      this.cargo = null;
      this.resonance = null;
      this.maxDepth = 0;
      this.lastWall = null;
      this.altarContact = null;
      this.effects = [];
      this.tip = null;
      this.transition = null;
      this.hitstop = 0;
      this.queuedJump = false;
      this.immune = 0.8;
      this.head = null;
      this.panel = null;
      this.startHead();
      if (!this.progress.visited.includes(roomId))
        this.progress.visited.push(roomId);
      this.publish("room", { roomId });
      this.publish("save");
      return true;
    }
    resetRoom() {
      this.progress.stats.resets++;
      this.panel = null;
      const room = this.room;
      for (const e of room.entities) {
        if (![
          "gate",
          "lever",
          "exit",
          "valve",
          "heavy_anchor",
          "trapdoor",
          "bone_plug",
          "candle"
        ].includes(e.type))
          continue;
        delete this.progress.flags[room.id + "/" + e.id];
        if (e.props?.flag) delete this.progress.flags[e.props.flag];
      }
      this.roomStates.delete(room);
      delete this.archived[room.id];
      this.go(room.id, this.spawn.id);
      this.publish("reset");
    }
    // Campaign rooms connect through authored doors. Physical seams belong to the workshop sandbox.
    crossRoomEdge() {
    }
    *colliders(bounds, exclude, platforms = true) {
      yield* super.colliders(bounds, exclude, platforms, false);
    }
    *entityColliders(state, exclude, platforms) {
      for (const solid of super.entityColliders(state, exclude, platforms)) {
        if (solid !== this.cargo || exclude !== this.player) yield solid;
      }
      for (const e of state.entities) {
        if (e.removed || e === exclude) continue;
        switch (e.type) {
          case "mirror_wall":
            yield { ...e, tile: "H", mirror: true };
            break;
          case "heavy_anchor":
          case "trapdoor":
          case "final_tooth":
            yield e;
            break;
          case "valve":
            if (!e.opened) yield e;
            break;
          case "mirror_platform":
          case "moving_platform":
          case "crumble_platform":
            if (platforms)
              yield {
                ...e,
                oneWay: true,
                mirror: e.type === "mirror_platform",
                source: e
              };
            break;
        }
      }
    }
    findWall() {
      for (const [axis, direction] of [
        ["x", -1],
        ["x", 1],
        ["y", -1]
      ]) {
        const gap = this.sweep(this.player, axis, direction * octopus2.clingReach);
        if (!gap.hit || !["H", "S"].includes(gap.hit.tile)) continue;
        if (this.entities.some((e) => e.type === "slick" && touch(e, gap.hit)))
          continue;
        return { axis, direction, ...gap };
      }
      return null;
    }
    submerged(p = this.player) {
      return this.entities.find(
        (e) => e.type === "water" && cx(p) >= e.x && cx(p) < e.x + e.w && cy(p) >= e.y && cy(p) < bottom2(e)
      );
    }
    openWind(e) {
      for (const w of this.winds)
        if (e.props.channel && w.props.channel === e.props.channel)
          w.props.active = true;
    }
    channelCount(channel) {
      if (!channel) return 0;
      return this.entities.filter(
        (e) => e.props.channel === channel && (e.type === "pressure_plate" && e.active || e.type === "candle" && e.props.lit || ["lever", "valve"].includes(e.type) && e.opened || ["bone_plug", "heavy_anchor", "trapdoor"].includes(e.type) && e.removed || e.type === "vent" && (e.blocked || e.latched) || e.type === "acid" && e.targetRise > 0)
      ).length;
    }
    updatePlates() {
      const gates = this.gates;
      this.gates = [];
      super.updatePlates();
      this.gates = gates;
      for (const e of gates) {
        const channel = e.props.channel;
        let paired = true;
        if (e.props.impactWindow) {
          const shot = this.resonance, plates = this.plates.filter((p) => p.props.channel === channel);
          paired = false;
          if (shot && this.time - shot.at <= e.props.impactWindow) {
            const box2 = this.blocks.find((b) => b.id === shot.box);
            for (const plate of plates) {
              if (this.isPressed(plate, this.player)) shot.playerPlate = plate.id;
              if (box2 && this.isPressed(plate, box2)) shot.boxPlate = plate.id;
            }
            paired = shot.playerPlate && shot.boxPlate && shot.playerPlate !== shot.boxPlate;
          }
        }
        const on = e.latched || paired && this.eligible(e) && (!channel || this.channelCount(channel) >= (e.props.requireCount ?? 1));
        if (on && !e.active) {
          this.sound("gate");
          if (this.plates.filter((p) => p.props.channel === channel && p.active).length >= 2)
            this.know("K5");
          if (e.props.latch && !e.latched) {
            e.latched = true;
            this.mark(e);
          }
        }
        e.active = on;
        const next = clamp2(e.open + (on ? 5 : -5) * STEP, 0, 1);
        if (on || ![this.player, ...this.blocks].some(
          (b) => !b.removed && touch(b, { ...e, h: e.h * (1 - next) })
        ))
          e.open = next;
      }
    }
    updatePlugs(held) {
      const before = this.plugs.filter((e) => !e.removed);
      super.updatePlugs(held && !this.player.inflated);
      for (const e of before)
        if (e.removed) {
          this.mark(e);
          this.know("K10");
        }
    }
    resizePlayer(inflate) {
      if (inflate && !this.player.inflated) {
        const nearby = this.entities.filter(
          (e) => e.type === "valve" && !e.opened && touch(this.player, e, 0.5)
        );
        const lift = this.blocks.filter(
          (e) => !e.removed && feetOn(e, this.player)
        );
        const old = lift.map((e) => e.y);
        nearby.forEach((e) => {
          e.opened = true;
        });
        lift.forEach((e) => {
          this.move(e, "y", -0.5);
        });
        super.resizePlayer(true);
        if (this.player.inflated) {
          for (const e of nearby) {
            this.mark(e);
            this.know("K15");
          }
          if (lift.length) this.know("K15");
        } else {
          nearby.forEach((e) => {
            e.opened = false;
          });
          lift.forEach((e, i) => {
            e.y = old[i];
          });
        }
      } else super.resizePlayer(inflate);
    }
    windAt(p) {
      const result = super.windAt(p);
      for (const w of this.winds) {
        if (!touch(p, w) || w.props.active === false) continue;
        const [x, y] = vector(w.props.dir, 1);
        const strength = w.props.strength ?? 1;
        if (!activePhase(w, this.time)) {
          result.x -= x * strength;
          result.y -= y * strength;
        } else if (w.props.channel && this.entities.some(
          (e) => e.type === "vent" && (e.blocked || e.latched) && e.props.channel === w.props.channel
        )) {
          result.x += x * strength;
          result.y += y * strength;
        }
      }
      return result;
    }
    updateLiquids() {
      super.updateLiquids();
      for (const e of this.acids) if (e.targetRise > 0) this.know("K9");
      for (const e of this.entities) {
        if (e.removed || !["moving_platform", "crumble_platform"].includes(e.type))
          continue;
        const riders = [
          this.player,
          ...this.blocks.filter((b) => !b.removed)
        ].filter((b) => feetOn(b, e));
        if ((e.type === "crumble_platform" || e.props.crumble) && (riders.length || e.crumble)) {
          e.crumble = (e.crumble || 0) + STEP;
          if (e.crumble >= (e.props.delay ?? 0.85)) {
            e.removed = true;
            continue;
          }
        }
        const distance = e.props.distance ?? (e.type === "moving_platform" ? 3 : 0);
        if (!distance) continue;
        const axis = e.props.axis === "y" ? "y" : "x";
        const original = this.room.entities.find((src) => src.id === e.id);
        const cycle = (this.time / Math.max(0.3, e.props.period ?? 4) + (e.props.phase ?? 0)) * 2 * Math.PI;
        const delta = original[axis] + (1 - Math.cos(cycle)) * 0.5 * distance - e[axis];
        for (const b of riders) {
          const swept = this.sweep(b, axis, delta);
          b[axis] += swept.distance;
          if (b === this.player && swept.hit && axis === "y" && delta < 0 && Math.abs(swept.distance - delta) > 5e-3)
            this.revive();
        }
        e[axis] += delta;
      }
    }
    ray(dir) {
      const [dx, dy] = dir;
      const p = this.player, reach = 2.5, pad = 0.12;
      const offset = Math.min(
        dx ? p.w * 0.5 / Math.abs(dx) : Infinity,
        dy ? p.h * 0.5 / Math.abs(dy) : Infinity
      );
      const origin = {
        x: cx(p) + dx * (offset + 0.01),
        y: cy(p) + dy * (offset + 0.01)
      };
      const bounds = {
        x: origin.x + Math.min(0, dx * reach) - pad,
        y: origin.y + Math.min(0, dy * reach) - pad,
        w: Math.abs(dx) * reach + 2 * pad,
        h: Math.abs(dy) * reach + 2 * pad
      };
      const targets = [
        ...this.colliders(bounds, p, false),
        ...this.entities.filter(
          (e) => !e.removed && ["candle", "brain", "final_tooth"].includes(e.type)
        )
      ];
      for (const line of this.mirrors) {
        for (const source of this.entities.filter(
          (e) => e.type === "candle" && e.x >= line.x && e.x < line.x + line.w && e.y > line.y
        )) {
          targets.push({
            ...source,
            y: 2 * (line.y + 0.5) - bottom2(source),
            source,
            mirror: true
          });
        }
      }
      const ordered = targets.map((target) => ({
        target,
        distance: rayDistance(origin, dx, dy, target, pad, reach)
      })).filter(
        ({ target, distance: distance2 }) => Number.isFinite(distance2) && (cx(target) - cx(p)) * dx + (cy(target) - cy(p)) * dy > 0
      ).sort(
        (a, b) => a.distance - b.distance || Number(b.target.type === "candle") - Number(a.target.type === "candle")
      );
      let hit = null, distance = reach;
      for (const item of ordered) {
        if (item.target.type === "candle") {
          const candle = item.target.source ?? item.target;
          if (!candle.props.lit) {
            candle.props.lit = true;
            this.sound("ignite");
            this.mark(candle);
            this.know("K12");
            if (item.target.mirror) this.know("K13");
          }
        } else {
          hit = item.target;
          distance = item.distance;
          break;
        }
      }
      return {
        hit,
        x: origin.x + dx * distance,
        y: origin.y + dy * distance,
        origin
      };
    }
    fire(aim) {
      this.progress.stats.shots++;
      const p = this.player;
      const [dx, dy] = vector(aim, p.facing);
      const { hit, origin, x, y } = this.ray([dx, dy]);
      const heavy = this.held && ["heavy_anchor", "trapdoor"].includes(this.held.type);
      const carry = this.held?.type === "bone_box" ? this.held : null;
      const hard = heavy || carry || hit?.tile === "H" || [
        "bone_box",
        "gate",
        "brain",
        "final_tooth",
        "heavy_anchor",
        "trapdoor"
      ].includes(hit?.type);
      const soft = !heavy && !carry && (hit?.tile === "S" || hit?.type === "bone_plug");
      const tint = soft ? "#d49ae8" : hard ? "#e4ffff" : "#7cf7ef";
      p.shotCooldown = shrimp2.cooldownSeconds;
      if (dx) p.facing = Math.sign(dx);
      p.pose = { kind: dx ? "side" : "vertical", until: this.time + 0.17 };
      this.effect("trace", x, y, tint, 0.16, { origin });
      this.effect("ring", x, y, tint, 0.32, {
        soft,
        hard: Boolean(hard),
        shot: true
      });
      if (hit?.tile !== "B")
        this.sound(
          soft ? "soft" : hard ? "hard" : this.submerged() ? "waterShot" : "air"
        );
      if (hit?.tile === "B") {
        const { state, col, row } = hit;
        state.terrain[row] = state.terrain[row].slice(0, col) + "." + state.terrain[row].slice(col + 1);
        this.refreshMirrors(state);
        this.effect("chips", x, y, "#f4ac84");
        this.sound("crack");
      }
      if (hit?.type === "brain" && skills.every((s) => this.abilities[s]) && this.eligible(hit) && (!hit.props.channel || this.channelCount(hit.props.channel) >= (hit.props.requireCount ?? 1))) {
        hit.removed = true;
        Object.assign(this.progress.flags, {
          brain: true,
          awakened: true,
          chase: true
        });
        this.mark(hit);
        this.startHead();
        this.publish("awakened");
      }
      if (hit?.type === "final_tooth" && this.progress.flags.awakened && this.eligible(hit)) {
        hit.removed = true;
        this.mark(hit);
        this.effect("chips", x, y, "#ffe4ac", 0.7);
        this.publish("daylight");
      }
      if (heavy) {
        this.held.removed = true;
        this.mark(this.held);
        this.openWind(this.held);
        this.know("K17");
        this.sound("yank");
        this.effect("yank", cx(this.held), cy(this.held), "#ffecb5");
      }
      if (hit?.type === "bone_box" && hit !== carry && !hit.slide) {
        const axis = Math.abs(dx) >= Math.abs(dy) ? "x" : "y";
        this.resonance = { at: this.time, box: hit.id };
        hit.slide = {
          axis,
          remaining: Math.sign(axis === "x" ? dx : dy) * shrimp2.boneBoxSlideTiles
        };
      }
      if (heavy)
        this.effect("heave", this.held.x, this.held.y, "#fff1cb", 0.7, {
          item: this.held.type
        });
      if (soft) {
        this.know("K2");
        return false;
      }
      if (!hard && !p.airShot && !p.grounded) return false;
      if (!hard) {
        if (!p.grounded) this.know("K1");
        if (p.hardLaunch && dy > 0.9) this.know("K3");
        p.airShot = false;
      }
      if (hard && hit?.tile === "H") {
        this.know("K2");
        if (dx && this.lastWall === -Math.sign(dx) && !p.grounded)
          this.know("K4");
        if (dx) this.lastWall = Math.sign(dx);
      }
      if (hard && dy > 0.9) p.hardLaunch = true;
      if (hit?.mirror) this.know("K13");
      if (p.inflated && !p.grounded && dx) this.know("K6");
      if (carry) {
        this.cargo = carry;
        carry.slide = null;
        this.cargoTime = 0.65;
        p.pullBox = carry;
        this.know("K16");
      }
      const distance = (hard ? shrimp2.hardRecoilTiles : shrimp2.airRecoilTiles) * (p.inflated ? shrimp2.inflatedMultiplier : 1) * (this.submerged() ? 0.65 : 1);
      p.recoil = null;
      p.vx = 0;
      p.downRecoil = 0;
      if (dx) {
        const duration = dy ? 2.4 * Math.abs(dx) * distance / Math.sqrt(2 * movement2.gravity * distance * Math.abs(dy)) : shrimp2.recoilSeconds;
        this.startRecoil(p, -dx * distance, duration);
      }
      p.vy = dy ? -Math.sign(dy) * Math.sqrt(2 * movement2.gravity * distance * Math.abs(dy)) : 0;
      if (dy < 0) p.downRecoil = distance * Math.abs(dy);
      if (carry && !dy) p.vy = -Math.sqrt(2 * movement2.gravity * 0.8);
      if (hard && !dy && hit?.tile === "H")
        p.vy = -Math.sqrt(2 * movement2.gravity * shrimp2.hardSideLiftTiles);
      if (p.cling && !hard && !dy) p.vy = -7;
      p.trail = [this.trailSample(p)];
      p.glide = dx && !dy ? shrimp2.glideSeconds : 0;
      p.grounded = false;
      p.coyote = 0;
      p.jumpCut = false;
      p.skillFlight = true;
      p.cling = null;
      p.clingCooldown = octopus2.shotReleaseCooldownSeconds;
      if (hard) {
        this.effect("flash", x, y, tint, 0.12);
        this.hitstop = 2;
        this.shake = 0.19;
      }
      return true;
    }
    updatePlayer(input, jumpPressed) {
      const p = this.player;
      const old = { x: p.x, y: p.y };
      const water = this.submerged();
      const holding = input.tentacle && this.abilities.octopus && !input.inflate;
      this.held = holding ? this.entities.filter(
        (e) => !e.removed && ["heavy_anchor", "trapdoor", "bone_box", "lever"].includes(
          e.type
        ) && touch(p, e, 0.48)
      ).sort(
        (a, b) => Math.hypot(cx(p) - cx(a), cy(p) - cy(a)) - Math.hypot(cx(p) - cx(b), cy(p) - cy(b))
      )[0] : null;
      if (this.held?.type === "lever" && !this.held.opened) {
        this.held.opened = true;
        this.mark(this.held);
        this.openWind(this.held);
        this.sound("suction");
      }
      if (this.held && ["trapdoor", "heavy_anchor"].includes(this.held.type))
        this.held.shake = 0.18;
      const vxInput = water ? input.inflate ? 0 : (input.x || 0) * 0.57 : input.x;
      if (water && !p.recoil && !p.downRecoil) {
        if (input.inflate) {
          p.vx = 0;
          this.maxDepth = Math.max(this.maxDepth, cy(p) - water.y);
          const launchSpeed = Math.sqrt(
            2 * movement2.gravity * Math.min(10, 2.7 + this.maxDepth * 0.95)
          );
          p.vy = Math.max(
            -launchSpeed - movement2.gravity * STEP,
            Math.min(1, p.vy) - 75 * STEP
          );
        } else {
          this.maxDepth = 0;
          p.vy = clamp2(p.vy + (input.y || 0) * 18 * STEP, -10, 5);
          if (jumpPressed && p.grounded) p.waterJump = true;
        }
      }
      super.updatePlayer(
        { ...input, x: vxInput, tentacle: holding },
        jumpPressed
      );
      if (water && !p.inflated && p.waterJump && p.vy < 0) {
        p.vy *= 0.82;
        p.waterJump = false;
      }
      if (water && cy(p) < water.y && p.inflated && p.vy < 0) {
        this.sound("breach");
        this.effect("breach", cx(p), water.y, "#a6eafc");
        if (this.maxDepth >= 1) this.know("K8");
      }
      if (!water) this.maxDepth = 0;
      if (p.pullBox) this.know("K10");
      if (p.mirrorContact) this.know("K13");
      if (p.grounded) {
        this.lastWall = null;
        p.hardLaunch = false;
      }
      for (const e of this.entities) {
        if (e.type === "vent") {
          e.blocked = p.inflated && touch(e, p, 0.14);
          if (e.blocked) {
            if (e.props.latch) e.latched = true;
            this.know("K7");
          }
        }
        if (e.type === "slick" && p.inflated && touch(e, p, 0.65))
          this.know("K11");
      }
      const slipping = holding && !p.cling && this.entities.some((e) => e.type === "slick" && touch(e, p, 0.12));
      if (slipping && !p.slipping) this.sound("slip");
      p.slipping = slipping;
      if (this.cargo) {
        const b = this.cargo;
        this.cargoTime -= STEP;
        if (!holding || this.cargoTime <= 0 || b.removed) {
          this.cargo = null;
          return;
        }
        const dx = p.x - old.x, dy = p.y - old.y;
        const tx = this.move(b, "x", dx), ty = this.move(b, "y", dy);
        b.vy = 0;
        if (Math.abs(tx.distance - dx) > 1e-3 || Math.abs(ty.distance - dy) > 1e-3) {
          p.x = old.x + tx.distance;
          p.y = old.y + ty.distance;
          this.cargo = null;
          p.recoil = null;
        } else p.pullBox = b;
      }
    }
    updateBlocks() {
      const box2 = this.cargo;
      if (box2) this.blocks = this.blocks.filter((b) => b !== box2);
      try {
        super.updateBlocks();
      } finally {
        if (box2) this.blocks = this.roomStates.get(this.room).blocks;
      }
      for (const b of this.blocks) {
        if (b === box2 || b.removed || b.dissolve) continue;
        for (const wind of this.winds.filter(
          (w) => w.props.channel && w.props.active !== false && touch(w, b)
        )) {
          const plugged = this.entities.some(
            (e) => e.type === "vent" && (e.blocked || e.latched) && e.props.channel === wind.props.channel
          );
          if (plugged && activePhase(wind, this.time)) {
            const [dx, dy] = vector(wind.props.dir, 1);
            this.moveBlock(b, "x", dx * STEP * 4);
            this.moveBlock(b, "y", dy * STEP * 5);
            if (dy < 0) b.vy = 0;
          }
        }
      }
    }
    moveBlock(block, axis, delta) {
      let impact = this.sweep(block, axis, delta);
      if (impact.hit?.tile === "B" && block.type === "bone_box" && (block.slide || block.vy > 9)) {
        const { state, col, row } = impact.hit;
        state.terrain[row] = state.terrain[row].slice(0, col) + "." + state.terrain[row].slice(col + 1);
        this.refreshMirrors(state);
        this.sound("crack");
      }
      return super.moveBlock(block, axis, delta);
    }
    startHead() {
      if (!this.progress.flags.chase || this.progress.completed) return;
      const marker = this.entities.find((e) => e.type === "whale_head");
      if (!marker && this.room.act !== 6 && !this.entities.some((e) => e.type === "brain" && e.removed))
        return;
      const facing = marker?.props.dir === "left" ? -1 : 1;
      this.head = {
        born: this.time,
        x: marker?.x ?? this.player.x - facing * 10,
        y: marker?.y ?? this.player.y - 1,
        w: marker?.w ?? 2.2,
        h: marker?.h ?? 1.7,
        facing,
        stun: this.room.act === 6 ? 0.85 : 1.1,
        speed: marker?.props.speed ?? 2.15
      };
    }
    updateHead() {
      if (!this.head) return;
      const h = this.head, p = this.player;
      if (!h.roared) {
        h.roared = true;
        this.sound("roar");
      }
      if (h.stun > 0) {
        h.stun -= STEP;
        return;
      }
      const dx = cx(p) - cx(h), dy = cy(p) - cy(h);
      const d = Math.max(0.01, Math.hypot(dx, dy));
      if (Math.abs(dx) > 0.2) h.facing = Math.sign(dx);
      const pursuit = h.speed + clamp2((d - 4) * 0.65, 0, 6);
      h.x += dx / d * pursuit * STEP;
      h.y += dy / d * pursuit * STEP;
      if (d < h.w + 1 && this.time >= (h.biteAt ?? -1) + 0.7)
        h.biteAt = this.time;
      if (touch(p, h) && this.damage(1, "head", true) && this.head) {
        this.head.stun = 2.5;
        this.head.x -= h.facing * 2;
      }
    }
    backToSafety() {
      const safe = this.safe;
      this.respawn();
      if (safe && this.fits({ ...safe, w: 1, h: 1 }))
        Object.assign(this.player, safe);
      this.puffed = false;
      this.cargo = null;
      this.held = null;
      this.player.grounded = Boolean(this.sweep(this.player, "y", 0.04).hit);
      this.immune = 1.15;
    }
    revive() {
      this.progress.stats.deaths++;
      const point = this.progress.checkpoint;
      this.roomStates.delete(this.room);
      delete this.archived[this.room.id];
      this.progress.hearts = 3;
      this.go(
        point.roomId,
        point.spawnId,
        Number.isFinite(point.x) ? point : null
      );
      this.sound("death");
      this.publish("revive");
    }
    damage(amount, cause, rewind) {
      if (this.immune > 0 || !amount) return false;
      this.progress.stats.hits++;
      this.progress.hearts = Math.max(0, this.progress.hearts - amount);
      this.immune = 1.15;
      this.effect(
        cause === "acid" ? "acidSplash" : "hurt",
        cx(this.player),
        cy(this.player),
        "#ffb5b8"
      );
      this.publish("damage", { amount, cause });
      this.sound(cause === "spike" && amount === 0.5 ? "poke" : "hurt");
      if (!this.progress.hearts) this.revive();
      else if (rewind) this.backToSafety();
      else {
        this.player.vy = -6;
        this.player.vx = -this.player.facing * 5;
      }
      this.publish("save");
      return true;
    }
    contacts() {
      const p = this.player;
      const altar = this.entities.find(
        (e) => e.type === "checkpoint" && touch(e, p)
      );
      for (const e of this.entities) {
        if (e.removed || !touch(e, p) || !this.eligible(e)) continue;
        switch (e.type) {
          case "checkpoint":
            if (this.altarContact !== e.id && altar === e) {
              this.progress.hearts = 3;
              this.progress.checkpoint = {
                roomId: this.room.id,
                spawnId: this.spawn.id,
                x: p.x,
                y: p.y
              };
              this.mark(e);
              this.sound("altar");
              this.effect(
                e.props.state === "corrupt" ? "corrupt" : "save",
                cx(e),
                cy(e),
                "#ddffdc"
              );
              this.publish("checkpoint", { id: e.id });
              if (e.props.ability) this.grant(e);
            }
            break;
          case "spirit":
            if (!e.taken) {
              e.taken = true;
              this.grant(e);
              this.mark(e);
            }
            break;
          case "orange":
            if (!e.taken && this.progress.hearts < 3) {
              e.taken = true;
              this.progress.hearts = Math.min(3, this.progress.hearts + 1);
              this.mark(e);
              this.progress.oranges++;
              this.sound("orange");
              this.effect("heal", cx(p), cy(p), "#ffe09a");
              this.publish("heal", { amount: 1 });
            }
            break;
          case "fake_wall":
            this.know("K14");
            e.discovered = true;
            break;
          case "mural":
            if (this.command.interactPressed && !this.has(e.props.flag) && this.room.instrument) {
              this.panel = {
                entity: e,
                board: this.room.instrument,
                history: []
              };
              this.progress.rubbings[this.room.id] ??= initialBoard(
                this.room.instrument
              );
              this.publish("mural", { id: e.id });
            }
            break;
          case "lore":
            if (!e.taken) {
              e.taken = true;
              this.mark(e);
              this.publish("lore", { id: e.id, text: e.props.text });
            }
            break;
          case "spirit_echo":
            if (!e.taken && this.progress.flags.chase && this.abilities[e.props.ability]) {
              e.taken = true;
              this.progress.flags["echo_" + e.props.ability] = true;
              this.mark(e);
              this.publish("echo", { ability: e.props.ability });
              if (this.head) this.head.stun = 5;
            }
            break;
          case "tongue":
            if (!this.progress.flags.awakened && (p.vx < 0 || this.command.x < 0)) {
              this.move(p, "x", 0.17);
              p.vx = 6;
            }
            break;
        }
      }
      this.altarContact = altar?.id;
    }
    grant(e) {
      const ability = e.props.ability;
      if (!skills.includes(ability) || this.abilities[ability]) return;
      this.abilities[ability] = true;
      if (!this.progress.spirits.includes(ability))
        this.progress.spirits.push(ability);
      this.publish("ability", { ability });
    }
    updateHazards() {
      const p = this.player;
      this.immune = Math.max(0, this.immune - STEP);
      if (p.y > this.room.rows + 0.5) {
        this.progress.stats.falls++;
        this.backToSafety();
        this.publish("fall");
        return;
      }
      const acid = this.acids.some((e) => touch(p, this.acidShape(e))) || this.entities.some(
        (e) => e.type === "acid_rain" && activePhase(e, this.time) && touch(p, e)
      );
      const teeth = this.hazards.find(
        (e) => e.type === "teeth" && teethGeometry(e, this.time).some((jaw) => touch(p, jaw))
      );
      const spike = this.hazards.find(
        (e) => e.type === "spike" && touch(p, { x: e.x + 0.1, y: e.y + 0.16, w: e.w - 0.2, h: e.h - 0.16 })
      );
      const danger = acid && !p.inflated ? "acid" : teeth ? "teeth" : spike ? "spike" : null;
      if (danger) {
        if (!this.damage(p.inflated ? 0.5 : 1, danger, true)) this.backToSafety();
        return;
      }
      if (p.grounded && !acid && !teeth && !spike && !this.submerged() && !this.headContact() && !this.entities.some((e) => e.type === "acid_rain" && touch(p, e))) {
        const surface = this.sweep(p, "y", 0.03).hit;
        const footing = this.sweep(
          { x: cx(p) - 0.14, y: p.y, w: 0.28, h: p.h },
          "y",
          0.03
        ).hit;
        if (footing && surface && !surface.source && !surface.type)
          this.safe = { x: cx(p) - 0.5, y: bottom2(p) - 1 };
      }
      this.contacts();
      this.updateHead();
      if (p !== this.player || this.progress.completed) return;
      const tooth = this.entities.find(
        (e) => e.type === "final_tooth" && e.removed
      );
      if (tooth && p.x + p.w <= tooth.x && this.progress.flags.awakened) {
        this.progress.completed = true;
        this.head = null;
        this.publish("save");
        this.publish("ending");
        return;
      }
      const exit = this.exits.find(
        (e) => touch(p, e) && (!e.props.manual || this.command.interactPressed)
      );
      if (!exit) this.exitLock = false;
      else if (!this.exitLock && this.eligible(exit)) {
        const { channel, requireCount } = exit.props;
        if (!exit.latched && channel && this.channelCount(channel) < (requireCount ?? 1))
          return;
        if (channel && !exit.latched) {
          exit.latched = true;
          this.mark(exit);
        }
        this.know(exit.props.knowledge);
        this.exitLock = true;
        const motion = {
          vx: p.vx,
          vy: p.vy,
          airShot: p.airShot,
          facing: p.facing,
          grounded: p.grounded
        };
        const lift = clamp2(bottom2(p) - bottom2(exit), -3, 0), inflated = p.inflated;
        const oldAct = this.room.act;
        if (!this.go(exit.props.toRoom, exit.props.toSpawnId)) return;
        if (!exit.props.manual && oldAct === this.room.act) {
          const candidate = { ...this.player, y: this.player.y + lift };
          if (this.fits(candidate)) this.player.y = candidate.y;
          Object.assign(this.player, motion);
          if (inflated) {
            this.resizePlayer(true);
            this.puffed = this.player.inflated;
          }
        }
      }
    }
    headContact() {
      return this.head && touch(this.player, this.head);
    }
    panelAction(action) {
      if (!this.panel) return false;
      const { board, entity, history } = this.panel, key = this.room.id;
      const state = this.progress.rubbings[key];
      if (action.close) {
        this.panel = null;
        return true;
      }
      if (action.undo) {
        if (!history.length) return false;
        this.progress.rubbings[key] = history.pop();
      } else {
        const before = copy2(state);
        if (action.restart) this.progress.rubbings[key] = initialBoard(board);
        else if (!operate(board, state, action)) return false;
        history.push(before);
        if (history.length > 300) history.shift();
      }
      if (solved(board, this.progress.rubbings[key])) {
        if (this.room.optional)
          this.progress.flags["memory_" + this.room.act] = true;
        this.mark(entity);
        this.panel = null;
        this.publish("restored", { title: board.title });
        this.sound("gate");
      }
      this.publish("save");
      return true;
    }
    step(input = {}) {
      this.events = [];
      this.command = input;
      if (this.progress.completed || this.panel) return;
      if (input.resetPressed) {
        this.resetRoom();
        return;
      }
      if (input.puffPressed && this.abilities.puffer) this.puffed = !this.puffed;
      const frozen = this.hitstop > 0;
      super.step({
        ...input,
        inflate: this.puffed,
        tentacle: Boolean(input.tentacle && !this.puffed)
      });
      if (!frozen && !this.hitstop && this.puffed && !this.player.inflated)
        this.puffed = false;
    }
  };

  // campaign/organ-terrain.js
  var tissue = [
    ["#38223a", "#563146", "#8b4e61", "#c9888a"],
    ["#37252e", "#52313a", "#89524e", "#c99073"],
    ["#172e36", "#27494b", "#46716a", "#89a897"],
    ["#3d202e", "#633044", "#984558", "#d18b91"],
    ["#322a3d", "#514153", "#806471", "#c8a498"],
    ["#211d35", "#392c45", "#604057", "#9e7184"]
  ];
  var bone = ["#37343e", "#534c51", "#827368", "#cfb99a"];
  var noise = (x, y) => Math.abs(Math.sin(x * 31.16 + y * 17.85) * 43917) % 1;
  var fill = (c, color, x, y, w, h) => {
    c.fillStyle = color;
    c.fillRect(x, y, w, h);
  };
  function organTile(c, terrain, x, y, act, images2) {
    const char = terrain[y][x], px = x * 16, py = y * 16;
    if (char === ".") return;
    const hard = char === "H" || char === "-", skin = hard ? bone : tissue[act - 1];
    const [dark, mid, light, edge] = skin;
    const solid = (x2, y2) => "HSB".includes(terrain[y2]?.[x2] ?? "!");
    if (char === "-") {
      fill(c, "#473947", px, py + 1, 16, 4);
      fill(c, "#c8bba0", px, py, 16, 2);
      fill(c, "#847666", px + 2, py + 2, 9, 2);
      fill(c, "#6e535b", px + 9, py + 4, 6, 2);
      if (terrain[y][x - 1] !== "-") fill(c, "#e5d3aa", px, py, 3, 3);
      return;
    }
    fill(c, dark, px, py, 16, 16);
    const texture = images2[act === 6 ? "tissue-marrow" : hard ? "tissue-ivory" : act === 3 ? "tissue-fascia" : "tissue-muscle"];
    c.globalAlpha = hard ? 0.55 : 0.62;
    c.drawImage(texture, px % 128, py % 128, 16, 16, px, py, 16, 16);
    c.globalAlpha = 1;
    const n = noise(x, y);
    for (let i = 0; i < 1; i++) {
      const h = (i * 4 + Math.round(2 * Math.sin((px + i * 9) * 0.045 + y))) % 16;
      fill(
        c,
        mid,
        px + Math.floor(noise(x + i, y) * 7),
        py + h,
        4 + Math.floor(n * 5),
        1
      );
    }
    if (n > 0.72) {
      fill(c, mid, px + 7, py + 6, 3, 2);
      fill(c, light, px + 8, py + 6, 1, 1);
    }
    if (!solid(x, y - 1)) {
      for (let j = 0; j < 16; j += 2) {
        const fold = hard ? 2 + Math.round(2 * Math.abs(Math.sin((px + j) * 0.17))) : 3 + Math.round(2.5 * Math.sin((px + j) * 0.094));
        fill(c, mid, px + j, py, 2, fold + 4);
        fill(c, light, px + j, py, 2, fold);
        fill(c, edge, px + j, py, 2, 1);
        if (hard && (px + j) % 10 === 0) fill(c, dark, px + j, py + 2, 1, 4);
      }
    }
    if (!solid(x - 1, y)) {
      fill(c, light, px, py, 2, 16);
      fill(c, mid, px + 2, py + 3, 2, 11);
    }
    if (!solid(x + 1, y)) {
      fill(c, mid, px + 13, py, 3, 16);
      fill(c, light, px + 15, py + 2, 1, 12);
    }
    if (!solid(x, y + 1)) {
      fill(c, mid, px, py + 13, 16, 3);
      fill(c, light, px + 3, py + 15, 9, 1);
    }
    if (char === "B") {
      c.strokeStyle = "#f1ca93";
      c.lineWidth = 1;
      c.beginPath();
      c.moveTo(px + 6, py);
      c.lineTo(px + 9, py + 5);
      c.lineTo(px + 5, py + 8);
      c.lineTo(px + 9, py + 13);
      c.lineTo(px + 7, py + 16);
      c.stroke();
    }
  }

  // campaign/campaign-scene.js
  var backgrounds = ["mouth", "stomach", "lung", "heart", "brain", "return"];
  var tints = [
    "#94dfed",
    "#efb86e",
    "#87e2cd",
    "#ff98a5",
    "#edc5fd",
    "#a8a9ff"
  ];
  var art = [
    "brain-core",
    "mural",
    "tissue-muscle",
    "tissue-ivory",
    "tissue-fascia",
    "tissue-marrow",
    "exit-cloth"
  ];
  async function loadArt() {
    if (typeof Image === "undefined") return {};
    await loadPixels();
    const entries = await Promise.all(
      [...backgrounds, ...art].map(async (id) => {
        const img = new Image();
        img.src = "assets/requiem/" + id + (backgrounds.includes(id) ? ".webp" : ".png");
        await img.decode();
        return [id, img];
      })
    );
    return Object.fromEntries(entries);
  }
  var rect = (c, color, x, y, w, h) => {
    c.fillStyle = color;
    c.fillRect(x, y, w, h);
  };
  function path(c, color, points, fill2 = false, width = 1) {
    c.beginPath();
    points.forEach(([x, y], i) => i ? c.lineTo(x, y) : c.moveTo(x, y));
    if (fill2) {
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
    g.addColorStop(1, "transparent");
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
  var Scene = class {
    constructor(canvas, images2 = {}) {
      this.canvas = canvas;
      this.images = images2;
      this.ctx = canvas?.getContext("2d");
    }
    camera(game) {
      const c = this.canvas, r = game.room, p = game.player;
      const width = Math.max(1, c.clientWidth), height = Math.max(1, c.clientHeight);
      const aspect = width / height;
      const viewW = Math.min(
        r.cols * 16,
        Math.max(320, Math.min(640, aspect * 314))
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
            Math.min(r.cols * 16 - viewW, (p.x + 0.5) * 16 - viewW * 0.44)
          )
        ),
        y: Math.round(
          Math.max(
            r.rows * 16 - viewH < 0 ? (r.rows * 16 - viewH) / 2 : 0,
            Math.min(r.rows * 16 - viewH, p.y * 16 - viewH * 0.59)
          )
        )
      };
    }
    draw(game, aim, held, roomAge) {
      if (!this.ctx) return;
      const c = this.ctx, p = game.player, r = game.room, t2 = game.time, a = r.act - 1, ink = tints[a];
      const cam = this.camera(game);
      this.cam = cam;
      c.imageSmoothingEnabled = false;
      if (this.whitebox || !pixelsReady() || !this.images[backgrounds[a]]) {
        this.drawWhitebox(game, cam);
        return;
      }
      const bg = this.images[backgrounds[a]];
      const scale = Math.max(cam.w / bg.width, cam.h / bg.height) * 1.055;
      c.drawImage(
        bg,
        -(bg.width * scale - cam.w) * (0.3 + cam.x / (r.cols * 16)),
        -(bg.height * scale - cam.h) * 0.5,
        bg.width * scale,
        bg.height * scale
      );
      rect(
        c,
        [
          "#071b3547",
          "#20111149",
          "#071f294d",
          "#210c174a",
          "#28182c38",
          "#180d3655"
        ][a],
        0,
        0,
        cam.w,
        cam.h
      );
      const haze = c.createLinearGradient(0, 0, 0, cam.h);
      haze.addColorStop(0, "#08122333");
      haze.addColorStop(0.55, "transparent");
      haze.addColorStop(1, "#060d24b8");
      rect(c, haze, 0, 0, cam.w, cam.h);
      c.save();
      c.translate(
        -cam.x + (game.shake > 0 ? Math.round(Math.sin(t2 * 111) * game.shake * 7) : 0),
        -cam.y
      );
      for (let i = 0; i < 36; i++) {
        const x = (i * 71 + t2 * (a === 5 ? -9 : 1.8) + r.cols * 32) % (r.cols * 16);
        const y = (i * 43 + 3 * Math.sin(t2 + i)) % 270;
        c.globalAlpha = 0.22 + 0.18 * Math.sin(i + t2 * 1.8);
        rect(c, ink, x, y, 1 + (i % 7 === 0), 1);
      }
      c.globalAlpha = 1;
      if (r.id === "daybreak")
        sprite(c, this.images["exit-cloth"], 7, 194 + Math.sin(t2 * 2), 24, 29);
      if (r.id === "cistern")
        sprite(c, this.images["exit-cloth"], 526, 120 + Math.sin(t2 * 2), 20, 23);
      if (["votive", "umbra", "somnus", "outlight"].includes(r.origin || r.id)) {
        c.globalAlpha = 0.7;
        sprite(c, this.images.mural, 115, 112, 104, 69);
        c.globalAlpha = 1;
      }
      if (["skylight", "umbra", "histology", "somnus", "unwrite"].includes(r.id)) {
        const x = r.id === "skylight" ? 370 : 125, y = r.id === "skylight" ? 44 : 97;
        c.globalAlpha = 0.8;
        eye(c, x, y, 64, 40, (p.x + p.w / 2) * 16, (p.y + p.h / 2) * 16);
        c.globalAlpha = 1;
        if (r.id === "skylight")
          sprite(c, this.images["brain-core"], x + 36, 7, 31, 35);
      }
      const at = materialAt(
        (x, y) => game.terrain[y]?.[x],
        game.entities.filter((e) => e.type === "slick")
      );
      const tile = (brush, x, y) => wall(brush, x, y, at) || organTile(brush, game.terrain, x, y, r.act, this.images);
      const Layer = r.cols * r.rows <= 16e3 && globalThis.OffscreenCanvas;
      if (Layer && (!this.layer || this.layerRoom !== r || game.terrain.some((row, i) => row !== this.layerRows[i]))) {
        this.layer = new Layer(r.cols * 16, r.rows * 16);
        this.layerRoom = r;
        this.layerRows = [...game.terrain];
        const brush = this.layer.getContext("2d");
        brush.imageSmoothingEnabled = false;
        for (let y = 0; y < r.rows; y++)
          for (let x = 0; x < r.cols; x++) tile(brush, x, y);
      }
      if (this.layer && this.layerRoom === r) c.drawImage(this.layer, 0, 0);
      const ix = Math.max(0, Math.floor(cam.x / 16)), iy = Math.max(0, Math.floor(cam.y / 16));
      if (!this.layer || this.layerRoom !== r)
        for (let y = iy; y < Math.min(r.rows, Math.ceil((cam.y + cam.h) / 16)); y++)
          for (let x = ix; x < Math.min(r.cols, Math.ceil((cam.x + cam.w) / 16)); x++) {
            if (game.terrain[y][x] === ".") continue;
            tile(c, x, y);
          }
      if (r.act === 5) {
        const line = (game.mirrors[0]?.y ?? 14) * 16 + 8;
        rect(
          c,
          "#18112388",
          0,
          line,
          r.cols * 16,
          Math.max(0, r.rows * 16 - line)
        );
        for (let j = 0; j < 6; j++) {
          const py2 = line + 21 + j % 3 * 12;
          c.globalAlpha = 0.55;
          spirit(
            c,
            ["shrimp", "puffer", "octopus"][j % 3],
            "skeleton_idle",
            t2,
            j * 113 + 26,
            py2,
            24,
            24
          );
        }
        c.globalAlpha = 1;
        prop(
          c,
          "altar_blood",
          Math.floor(t2 * 3) % 2,
          170,
          line + 3,
          32,
          32
        );
        rect(c, "#dea7ca77", 0, line, r.cols * 16, 1);
        for (let n = 0; n < 24; n++)
          rect(
            c,
            "#d3b8de6b",
            (n * 53 + t2 * 4) % 600,
            line + n % 3,
            4 + n % 5,
            1
          );
      }
      for (const e of game.entities)
        if (!e.removed) this.object(game, e, roomAge);
      if (["umbra", "lantern"].includes(r.id)) {
        const lit = game.entities.filter(
          (e) => e.type === "candle" && e.props.lit
        ).length;
        const lamp = c.createRadialGradient(
          (p.x + 0.5) * 16,
          (p.y + 0.5) * 16,
          12,
          (p.x + 0.5) * 16,
          (p.y + 0.5) * 16,
          lit ? 170 : 74
        );
        lamp.addColorStop(0, "transparent");
        lamp.addColorStop(1, lit ? "#080a1c65" : "#080a1cd9");
        rect(c, lamp, cam.x, cam.y, cam.w, cam.h);
      }
      if (game.head) whale(c, game.head, t2);
      const px = (p.x + p.w / 2) * 16, py = (p.y + p.h / 2) * 16;
      if (game.immune < 0.05 || game.immune > 0.68 || !(Math.floor(t2 * 16) % 2)) {
        player(c, p, t2, {
          hat: held && game.abilities.octopus,
          eating: this.eating,
          hurt: this.hurt,
          poke: this.poke
        });
      }
      if (p.cling || game.held) {
        const toward = p.cling?.direction ?? p.facing;
        const tx = game.held ? (game.held.x + game.held.w / 2) * 16 : px + (p.cling.axis === "x" ? toward * 9 : 0);
        const ty = game.held ? (game.held.y + game.held.h / 2) * 16 : py + (p.cling.axis === "y" ? -9 : 0);
        for (let dot = 1; dot <= 3; dot++) {
          const f = dot / 3;
          rect(
            c,
            "#d6b9ff",
            px + (tx - px) * f - 1,
            py + (ty - py) * f - 1,
            2,
            2
          );
        }
      }
      for (const effect of game.effects) {
        const f = effect.age / effect.duration, x = effect.x * 16, y = effect.y * 16;
        c.save();
        c.globalAlpha = Math.max(0, 1 - f);
        if (pixelEffect(c, effect)) {
          c.restore();
          continue;
        }
        if (effect.kind === "heave") {
          c.translate(x, y - 45 * f);
          c.rotate(f * 2);
          if (effect.item === "heavy_anchor")
            prop(c, "rust_anchor", 1, -10, -8, 30, 30);
          else {
            rect(c, "#82664c", -20, -4, 40, 8);
            rect(c, "#d1bb86", -18, -3, 36, 2);
          }
        } else if (effect.kind === "echo") {
          spirit(
            c,
            effect.ability,
            "hold_boss",
            effect.age,
            x + Math.sin(f * Math.PI) * 20 + f * 36,
            y - f * 12,
            26,
            22
          );
        } else {
          c.strokeStyle = effect.color;
          c.lineWidth = 1.5;
          c.beginPath();
          c.ellipse(
            x,
            y,
            Math.max(1, f * 15),
            Math.max(1, f * (effect.kind === "ripple" ? 3 : 12)),
            0,
            0,
            Math.PI * 2
          );
          c.stroke();
        }
        c.restore();
      }
      if (aim && game.abilities.shrimp) {
        const dx = Math.cos(aim.angle), dy = Math.sin(aim.angle);
        for (const k of [13, 18, 23])
          rect(c, "#acf9edbb", px + dx * k, py + dy * k, 1.5, 1.5);
      }
      c.restore();
    }
    drawWhitebox(game, cam) {
      const c = this.ctx, p = game.player;
      rect(c, "#111a27", 0, 0, cam.w, cam.h);
      c.save();
      c.translate(-cam.x, -cam.y);
      const tiles = { H: "#83dfea", S: "#a664ad", B: "#f68b75", "-": "#ffd57b" };
      game.terrain.forEach((row, y) => {
        for (let x = 0; x < row.length; x++)
          if (tiles[row[x]])
            rect(c, tiles[row[x]], x * 16, y * 16, 16, row[x] === "-" ? 4 : 16);
      });
      const colors = {
        acid: "#489978",
        water: "#396b95",
        exit: "#9993dd",
        spike: "#fa9b89",
        checkpoint: "#e6c46b",
        orange: "#ffab55",
        wind: "#375b70",
        mirror_line: "#beabdc"
      };
      const box2 = (e, color) => rect(c, color, e.x * 16, e.y * 16, e.w * 16, e.h * 16);
      for (const e of game.entities) {
        if (e.removed || e.taken || ["spawn", "whale_head"].includes(e.type))
          continue;
        if (e.type === "teeth")
          teethGeometry(e, game.time).forEach((j) => box2(j, "#ddd6cf"));
        else if (e.type === "gate")
          box2({ ...e, h: e.h * (1 - e.open) }, "#b7b4ab");
        else if (e.type === "acid") box2(game.acidShape(e), colors.acid);
        else if (e.type !== "exit" || !e.props.secret || Math.abs(p.x - e.x) < 3.5)
          box2(e, colors[e.type] ?? "#9d879d");
      }
      if (game.head) box2(game.head, "#c4a8f4");
      box2(p, p.inflated ? "#ffd797" : "#82efb6");
      for (const e of game.effects)
        if (e.kind === "trace")
          path(c, "#ddffff", [
            [e.origin.x * 16, e.origin.y * 16],
            [e.x * 16, e.y * 16]
          ]);
      c.restore();
    }
    object(game, e, age) {
      const c = this.ctx, t2 = game.time, p = game.player;
      const x = e.x * 16, y = e.y * 16, w = e.w * 16, h = e.h * 16;
      const img = (id, left = x, top = y, width = w, height = h) => sprite(c, this.images[id], left, top, width, height);
      if (drawProp(c, e, t2, x, y, w, h)) {
        if (e.type === "candle" && e.props.lit)
          glow(c, x + w / 2, y + 2, 22, "#ffba553e");
        return;
      }
      const near = Math.abs(p.x - e.x) < 3.5;
      switch (e.type) {
        case "spawn":
        case "whale_head":
        case "mirror_line":
          return;
        case "exit": {
          const secret = e.props.secret, ready = game.eligible(e);
          if (secret && !near) return;
          const color = ready ? "#a6f6db" : "#e7ab89", base = y + h, mid = x + w / 2;
          glow(c, mid, base - 14, 18, ready ? "#a4f2ed44" : "#ed9c791c");
          rect(c, "#151c30", mid - 7, base - 27, 14, 27);
          path(
            c,
            color,
            [
              [mid - 7, base],
              [mid - 7, base - 21],
              [mid, base - 28],
              [mid + 7, base - 21],
              [mid + 7, base]
            ],
            false,
            1.5
          );
          const dir = e.x < 1 ? -1 : 1;
          path(
            c,
            color,
            secret ? [
              [mid - 4, base - 13],
              [mid, base - 17],
              [mid + 4, base - 13]
            ] : [
              [mid - dir * 2, base - 17],
              [mid + dir * 2, base - 13],
              [mid - dir * 2, base - 9]
            ],
            false,
            2
          );
          break;
        }
        case "acid":
          fluid(
            c,
            x,
            game.acidShape(e).y * 16,
            w,
            game.acidShape(e).h * 16,
            t2,
            true
          );
          break;
        case "water":
          fluid(c, x, y, w, h, t2, false);
          break;
        case "wind": {
          if (e.props.active === false) break;
          const [dx, dy] = {
            up: [0, -1],
            down: [0, 1],
            left: [-1, 0],
            right: [1, 0]
          }[e.props.dir] || [1, 0];
          c.save();
          c.beginPath();
          c.rect(x, y, w, h);
          c.clip();
          for (let i = 0; i < Math.ceil(w * h / 280); i++) {
            const px = x + ((i * 19 + dx * t2 * 28) % w + w) % w, py = y + ((i * 37 + dy * t2 * 28) % h + h) % h;
            path(
              c,
              "#b9f9ea83",
              [
                [px - dx * 5, py - dy * 5],
                [px, py]
              ],
              false,
              1
            );
          }
          c.restore();
          break;
        }
        case "teeth":
          teethGeometry(e, t2).forEach(
            (j, i) => prop(
              c,
              "teeth_gate",
              i,
              j.x * 16,
              j.y * 16,
              j.w * 16,
              j.h * 16
            )
          );
          break;
        case "spirit":
        case "checkpoint": {
          const ability = e.props.ability, spent = game.abilities[ability];
          glow(c, x + w / 2, y + h * 0.5, 32, spent ? "#c4d6d329" : "#ffdf8d87");
          prop(
            c,
            e.props.state === "corrupt" ? "altar_blood" : "altar_white",
            Math.floor(t2 * 3) % 2,
            x,
            y + h - 32,
            w,
            32
          );
          if (ability)
            spirit(
              c,
              ability,
              spent ? "skeleton_idle" : "idle",
              t2,
              x + w - 2,
              y + h - 24,
              24,
              24
            );
          break;
        }
        case "brain":
          img("brain-core");
          glow(c, x + w / 2, y + h / 2, 35, "#f3b0ac46");
          break;
        case "gate": {
          const height = h * (1 - e.open);
          if (height < 1) break;
          rect(c, "#342f3c", x, y, w, height);
          for (let j = 0; j < height; j += 9) {
            rect(c, "#887361", x + 1, y + j, w - 2, 4);
            rect(c, "#ba9f79", x + 2, y + j, w - 4, 1);
            rect(c, "#50414a", x + 5, y + j + 4, 3, Math.min(4, height - j));
          }
          rect(c, "#e8cf93", x, y + height - 2, w, 2);
          break;
        }
        case "valve":
          if (!e.opened) {
            rect(c, "#ba6689", x, y, w, h);
            rect(c, "#e895a9", x + 3, y, w / 4, h);
          }
          break;
        case "vent":
          rect(c, "#234457", x, y + h - 10, w, 10);
          for (let i = 2; i < w; i += 5)
            rect(c, e.latched ? "#fbd27b" : "#75c6bd", x + i, y + h - 9, 2, 7);
          break;
        case "lever":
          rect(c, "#3a283a", x + 1, y + h - 6, w - 2, 6);
          path(
            c,
            "#ead7a1",
            [
              [x + 7, y + h - 5],
              [x + (e.opened ? 14 : 1), y + h - 18]
            ],
            false,
            3
          );
          break;
        case "moving_platform":
        case "crumble_platform":
          img("float_platform", x, y, w, 8);
          rect(
            c,
            e.crumble ? "#fc917a" : e.type === "crumble_platform" ? "#dec99f" : "#dd849b",
            x,
            y,
            w,
            2
          );
          break;
        case "acid_rain": {
          const phase = (t2 / e.props.period + (e.props.phase || 0)) % 1;
          if (phase < (e.props.duty ?? 0.42))
            for (let i = 0; i < 14; i++)
              rect(
                c,
                "#c5dc889b",
                x + i * 7 % w,
                y + (i * 17 + t2 * 110) % h,
                1,
                5
              );
          rect(c, "#cfdf78", x, y - 2, w, 3);
          break;
        }
        case "slick":
          for (let i = 0; i < h; i += 8)
            path(
              c,
              "#a6e1d5aa",
              [
                [x, y + i + 4],
                [x + w, y + i]
              ],
              false,
              1.5
            );
          break;
        case "fake_wall":
          c.globalAlpha = e.discovered ? 0.22 : 0.85;
          rect(c, "#695161", x, y, w, h);
          path(
            c,
            "#b99586",
            [
              [x + w / 2, y],
              [x + w * 0.4, y + h * 0.4],
              [x + w * 0.6, y + h * 0.7],
              [x + w * 0.4, y + h]
            ],
            false,
            1
          );
          c.globalAlpha = 1;
          break;
        case "mirror_platform":
        case "mirror_wall": {
          const axis = (game.mirrors[0]?.y ?? 14) * 16 + 8, ref = 2 * axis - y - (e.type === "mirror_wall" ? h : 0);
          if (e.type === "mirror_wall") {
            c.globalAlpha = 0.78;
            img("tissue-ivory", x, ref, w, h);
            c.globalAlpha = 1;
            rect(c, "#dbcce5", x, ref, 1, h);
            rect(c, "#dbcce5", x, ref, w, 2);
          } else rect(c, "#b2c8eb", x, ref, w, 4);
          for (let i = 0; i < w; i += 8)
            rect(c, "#d8cbef66", x + i, ref + 4, 4, 4);
          if (game.room.id === "lookingglass" && age < 3.1) {
            const pos = x + Math.max(0, Math.min(1, age / 3)) * w;
            glow(c, pos, y - 3, 6, "#fff1be");
            rect(c, "#d2e7e1", pos - 5, y, 10, 1);
          }
          break;
        }
        case "lore":
          rect(c, "#a7886c", x + 4, y + h - 14, 12, 14);
          for (let i = 0; i < 3; i++)
            rect(c, "#695951", x + 7, y + h - 11 + i * 3, 6 - i, 1);
          break;
        case "mural": {
          const ready = game.has(e.props.flag);
          const color = ready ? "#89e7d0" : "#e2ba79";
          rect(c, "#171c29", x + 2, y + h - 31, w - 4, 31);
          rect(c, color, x + 2, y + h - 32, w - 4, 2);
          img("mural", x + 5, y + h - 27, w - 10, 19);
          glow(c, x + w / 2, y + h - 12, 20, ready ? "#6ed9c735" : "#edca7b64");
          break;
        }
        case "spirit_echo":
          if (!e.taken) {
            c.globalAlpha = 0.8;
            spirit(
              c,
              e.props.ability,
              "cheer",
              t2,
              x - 4,
              Math.min(y + h - 30, game.player.y * 16 - 12) + Math.sin(t2 * 3) * 2,
              28,
              22
            );
            c.globalAlpha = 1;
          }
          break;
        case "tongue":
          path(
            c,
            "#c3778d",
            [
              [x, y + h],
              [x + 4, y + h - 4],
              [x + w * 0.7, y + h - 3 + Math.sin(t2 * 2) * 2],
              [x + w, y + h]
            ],
            true
          );
          break;
        case "final_tooth":
          img("teeth_down");
          img("exit-cloth", x - 2, y - 12, 26, 26);
          glow(c, x + w / 2, y + h / 2, 40, "#fff2c475");
          break;
        case "pressure_plate": {
          const lift = e.pressed ? 2 : 5;
          rect(c, "#342631", x, y + h - 4, w, 4);
          rect(
            c,
            e.active ? "#9ee9c6" : "#d0a874",
            x + 2,
            y + h - lift,
            w - 4,
            2
          );
          rect(
            c,
            e.active ? "#e6ffe3" : "#887455",
            x + w * 0.45,
            y + h - lift - 2,
            4,
            2
          );
          break;
        }
        default:
          if (!e.taken) img(e.type);
      }
    }
  };

  // campaign/instrument-ui.js
  var names = { organ: "经络风琴", hold: "压舱沙盘", carving: "航海拓片" };
  var help = {
    organ: "转动管节，把每一支细管接回发光的源头。所有管口都要闭合。",
    hold: "方向键或 WASD 推动骨箱，把每只箱子留在铜环上。一次只能推一只。",
    carving: "数字是这一行或列连续亮格的长度，按顺序排列，两段之间至少空一格。左键涂亮，右键标空。"
  };
  var pipes = [
    "",
    "╵",
    "╶",
    "└",
    "╷",
    "│",
    "┌",
    "├",
    "╴",
    "┘",
    "─",
    "┴",
    "┐",
    "┤",
    "┬",
    "┼"
  ];
  function mountInstrument(host, game, act, close) {
    const { board } = game.panel, [w, h] = dimensions(board), kind = board.kind;
    host.innerHTML = '<div class="rq-instrument"><div class="rq-paper-head"><div><small></small><h2></h2></div><button data-close>收起 ×</button></div><p></p><div class="rq-board-wrap"><div class="rq-board"></div></div><div class="rq-board-actions"><span></span><button data-undo>撤回一步 Z</button><button data-restart>复原盘面</button></div></div>';
    host.querySelector("h2").textContent = tr(board.title);
    host.querySelector("small").textContent = tr(names[kind]);
    host.querySelector("p").textContent = tr(help[kind]);
    const grid = host.querySelector(".rq-board"), counter = host.querySelector(".rq-board-actions span");
    grid.classList.add("rq-" + kind);
    grid.style.setProperty("--columns", w);
    grid.style.setProperty("--rows", h);
    const cell = (tag, cls, content) => {
      const el = document.createElement(tag);
      el.className = cls;
      el.textContent = content;
      grid.append(el);
      return el;
    };
    if (kind === "carving") {
      cell("span", "rq-blank", "");
      for (const run of board.cols)
        cell("span", "rq-clue col", (run.length ? run : [0]).join("\n"));
    }
    const cells = [];
    for (let y = 0; y < h; y++) {
      if (kind === "carving")
        cell(
          "span",
          "rq-clue row",
          (board.rows[y].length ? board.rows[y] : [0]).join(" ")
        );
      for (let x = 0; x < w; x++) {
        const i = y * w + x, el = cell("button", "rq-cell", "");
        el.dataset.cell = i;
        el.setAttribute(
          "aria-label",
          tr(`第 ${y + 1} 行第 ${x + 1} 列`, `Row ${y + 1}, column ${x + 1}`)
        );
        cells.push(el);
      }
    }
    let brush = null;
    function paint() {
      const state = game.progress.rubbings[game.room.id];
      const stream = kind === "organ" ? flow(board, state.cells) : null;
      cells.forEach((el, i) => {
        let cls = "rq-cell", symbol = "";
        if (kind === "organ") {
          if (!state.cells[i]) cls += " void";
          if (stream.filled.has(i)) cls += " live";
          if (i === board.root) cls += " source";
          symbol = pipes[state.cells[i]];
        } else if (kind === "hold") {
          if (board.layout[Math.floor(i / w)][i % w] === "#") cls += " bulkhead";
          else if (board.targets.includes(i)) {
            cls += " target";
            symbol = "◎";
          }
          if (state.boxes.includes(i)) {
            cls += " box";
            symbol = "▣";
          }
          if (state.player === i) {
            cls += " sailor";
            symbol = "●";
          }
        } else {
          if (state.cells[i] === 1) cls += " ink";
          if (state.cells[i] === -1) symbol = "×";
          if (i % w % 5 === 4) cls += " rule-x";
          if (Math.floor(i / w) % 5 === 4) cls += " rule-y";
        }
        el.className = cls;
        el.textContent = symbol;
      });
      counter.textContent = kind === "organ" ? `${tr("通气", "Flow")} ${stream.filled.size} / ${board.pipes.filter(Boolean).length}` : kind === "hold" ? `${tr("归位", "Docked")} ${board.targets.filter((i) => state.boxes.includes(i)).length} / ${board.targets.length}` : tr("拓印会在图案吻合时显现");
    }
    function change(a) {
      act(a);
      if (game.panel) paint();
    }
    host.querySelector("[data-close]").onclick = close;
    host.querySelector("[data-undo]").onclick = () => change({ undo: true });
    host.querySelector("[data-restart]").onclick = () => change({ restart: true });
    grid.oncontextmenu = (e) => e.preventDefault();
    function use(i, secondary = false) {
      if (kind === "carving") {
        const mark = secondary ? -1 : 1;
        brush = game.progress.rubbings[game.room.id].cells[i] === mark ? 0 : mark;
        change({ cell: i, mark: brush });
      } else if (kind === "organ") change({ cell: i });
      else {
        const at = game.progress.rubbings[game.room.id].player;
        const dir = [-w, 1, w, -1].indexOf(i - at);
        if (dir >= 0) change({ direction: dir });
      }
    }
    grid.onpointerdown = (e) => {
      const el = e.target.closest("[data-cell]");
      if (!el) return;
      e.preventDefault();
      el.focus();
      use(+el.dataset.cell, e.button === 2);
    };
    grid.onpointerover = (e) => {
      const el = e.target.closest("[data-cell]");
      if (kind === "carving" && e.buttons && brush !== null && el && game.panel)
        change({ cell: +el.dataset.cell, mark: brush });
    };
    grid.onclick = (e) => {
      if (e.detail === 0 && e.target.dataset.cell !== void 0)
        use(+e.target.dataset.cell);
    };
    paint();
    return (event) => {
      if (event.code === "KeyZ") {
        change({ undo: true });
        return true;
      }
      const dir = ["ArrowUp", "ArrowRight", "ArrowDown", "ArrowLeft"].indexOf(
        event.code
      );
      const wasd = ["KeyW", "KeyD", "KeyS", "KeyA"].indexOf(event.code);
      if (kind === "hold" && (dir >= 0 || wasd >= 0)) {
        change({ direction: Math.max(dir, wasd) });
        return true;
      }
      return false;
    };
  }

  // campaign/campaign-ui.js
  var storageKey = "whaleforge-requiem-v1";
  var numerals = ["I", "II", "III", "IV", "V", "VI"];
  var skillTip = {
    shrimp: () => t("stomach.aim", { fire: tr("鼠标左键", "the left mouse button") }),
    puffer: () => t("lung.toggle", { inflate: "E" }),
    octopus: () => t("heart.climb", { cling: "Shift", vertical: "W/S" })
  };
  var timeLabel = (s) => [Math.floor(s / 60), Math.floor(s % 60)].map((n) => String(n).padStart(2, "0")).join(":");
  var pCenter = (p) => p.x + p.w / 2;
  var box = (el, html) => {
    el.innerHTML = html;
    return el;
  };
  var markup = `<canvas class="rq-stage" aria-label="鲸魂曲游戏画面" tabindex="0"></canvas>
<header class="rq-hud"><div class="rq-location"><small></small><strong></strong></div><div class="rq-vitals"><canvas class="rq-health" width="48" height="16" role="img"></canvas><button data-action="map" title="海图 M"><canvas width="82" height="28"></canvas></button><button data-action="pause" aria-label="暂停">Ⅱ</button></div></header>
<div class="rq-whisper" role="status"></div><footer class="rq-tools"><div class="rq-inventory"><canvas class="rq-skills" width="64" height="16" role="img"></canvas><span class="rq-oranges"></span></div><span class="rq-prompt"></span><div class="rq-buttons"><button data-action="language"></button><button data-action="sound"></button><button data-action="view"></button><button data-action="reset"></button></div></footer>
<section class="rq-overlay"></section>`;
  var Adventure = class {
    constructor(sound, images2) {
      this.sound = sound;
      this.baseImages = images2;
    }
    async start(project, roomId) {
      if (typeof document === "undefined") return;
      if (!this.art) this.art = await loadArt();
      this.project = project;
      this.preview = Boolean(roomId);
      this.root = document.createElement("dialog");
      this.root.className = "requiem";
      this.root.setAttribute("aria-label", "鲸魂曲");
      box(this.root, markup);
      document.body.append(this.root);
      this.root.showModal();
      this.open = true;
      const $ = (s) => this.root.querySelector(s);
      this.stage = $(".rq-stage");
      this.overlay = $(".rq-overlay");
      this.toast = $(".rq-whisper");
      this.scene = new Scene(this.stage, { ...this.baseImages, ...this.art });
      this.scene.whitebox = this.whitebox;
      this.keys = /* @__PURE__ */ new Set();
      this.presses = /* @__PURE__ */ new Set();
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
        } catch {
        }
      }
      this.makeGame(roomId);
      this.focusPaused = false;
      this.abort = new AbortController();
      const signal = this.abort.signal;
      this.root.addEventListener(
        "cancel",
        (e) => {
          e.preventDefault();
          this.escape();
        },
        { signal }
      );
      this.root.addEventListener(
        "click",
        (e) => {
          const a = e.target.closest("[data-action]");
          if (a) this.action(a.dataset.action);
        },
        { signal }
      );
      for (const type of ["keydown", "keyup"])
        window.addEventListener(type, (e) => this.keyboard(e), {
          capture: true,
          signal
        });
      window.addEventListener(
        "blur",
        () => {
          this.focusPaused = true;
          this.sound.setAct(0);
          if (this.mode === "game") this.show("pause");
        },
        { signal }
      );
      window.addEventListener(
        "focus",
        () => {
          this.focusPaused = false;
          if (this.mode === "instrument" && !document.hidden)
            this.sound.setAct(this.game.room.act);
          this.last = performance.now();
        },
        { signal }
      );
      window.addEventListener("pagehide", () => this.save(), { signal });
      document.addEventListener(
        "visibilitychange",
        () => {
          this.last = performance.now();
          if (document.hidden) {
            this.sound.setAct(0);
            this.save();
            if (this.mode === "game") this.show("pause");
          } else if (this.mode === "instrument" && !this.focusPaused)
            this.sound.setAct(this.game.room.act);
        },
        { signal }
      );
      this.stage.addEventListener("pointermove", (e) => this.pointer(e), {
        signal
      });
      this.stage.addEventListener(
        "pointerdown",
        (e) => {
          if (e.button !== 0 || this.mode !== "game") return;
          this.sound.unlock();
          this.pointer(e);
          this.presses.add("Fire");
          e.preventDefault();
        },
        { signal }
      );
      this.stage.addEventListener("contextmenu", (e) => e.preventDefault(), {
        signal
      });
      if (this.preview) this.play();
      else this.show("title");
      this.last = performance.now();
      this.carry = 0;
      this.labels();
      this.task = requestAnimationFrame((t2) => this.frame(t2));
    }
    makeGame(id, fresh = false) {
      const abilities = this.preview ? { shrimp: true, puffer: true, octopus: true } : void 0;
      this.game = new CampaignEngine(this.project, {
        save: fresh ? null : this.record,
        roomId: id,
        abilities,
        sound: (n) => this.sound.play(n)
      });
      if (this.preview)
        for (const a of [3, 4, 5]) this.game.progress.flags["memory_" + a] = true;
      if (this.preview && this.game.room.act === 6) {
        Object.assign(this.game.progress.flags, {
          awakened: true,
          chase: true,
          echo_shrimp: true,
          echo_puffer: true,
          echo_octopus: true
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
      this.aim = null;
      this.carry = 0;
    }
    play() {
      this.mode = "game";
      this.sound.setAct(this.game.room.act);
      this.overlay.hidden = true;
      this.root.dataset.screen = "game";
      this.clear();
      this.stage.focus({ preventScroll: true });
      this.last = performance.now();
      this.renderHUD();
      if (this.game.progress.completed) this.show("ending");
    }
    save() {
      if (this.preview || !this.started && this.mode === "title") return;
      this.game.progress.elapsed = this.elapsed;
      try {
        localStorage.setItem(
          this.exploring ? storageKey + "-exploration" : storageKey,
          JSON.stringify(this.game.snapshot())
        );
        this.savedAt = performance.now();
      } catch {
        this.saveError = true;
        this.say(t("ui.save_failed"));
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
      if (this.mode === "title") this.leave();
      else if (this.mode === "game") this.show("pause");
      else if (this.mode === "instrument") {
        this.game.panelAction({ close: true });
        this.save();
        this.play();
      } else if (this.mode === "ending") this.show("title");
      else if (this.mode === "confirm") this.show("title");
      else this.play();
    }
    keyboard(e) {
      if (e.ctrlKey || e.metaKey || e.altKey) return;
      e.stopImmediatePropagation();
      if (e.type === "keyup") {
        this.keys.delete(e.code);
        return;
      }
      if (e.code === "Escape") {
        e.preventDefault();
        if (!e.repeat) this.escape();
        return;
      }
      if (this.mode === "instrument" && this.boardKey?.(e)) {
        e.preventDefault();
        return;
      }
      if (this.mode === "map" && e.code === "KeyM") {
        e.preventDefault();
        this.play();
        return;
      }
      if (this.mode !== "game") return;
      this.sound.unlock();
      if (e.code === "KeyM" || e.code === "Tab") {
        e.preventDefault();
        if (!e.repeat) this.show("map");
        return;
      }
      if (e.code === "KeyH") {
        e.preventDefault();
        if (!e.repeat) this.show("controls");
        return;
      }
      e.preventDefault();
      this.keys.add(e.code);
      if (!e.repeat) this.presses.add(e.code);
    }
    pointer(e) {
      if (!this.scene.cam) return;
      const bounds = this.stage.getBoundingClientRect(), cam = this.scene.cam, p = this.game.player;
      const x = (e.clientX - bounds.left) / bounds.width * cam.w + cam.x - (p.x + p.w / 2) * 16;
      const y = (e.clientY - bounds.top) / bounds.height * cam.h + cam.y - (p.y + p.h / 2) * 16;
      this.aim = {
        angle: Math.round(Math.atan2(y, x) / (Math.PI / 4)) * Math.PI / 4,
        direction: aim8(x, y)
      };
    }
    action(id) {
      this.sound.unlock();
      if (id === "language") {
        toggleLocale();
        this.toast.textContent = "";
        this.labels();
        if (this.mode === "game") this.renderHUD();
        else this.show(this.mode);
        if (this.mode === "game") this.stage.focus({ preventScroll: true });
        return;
      }
      if (id === "view") {
        this.whitebox = !this.whitebox;
        this.scene.whitebox = this.whitebox;
        this.onView?.(this.whitebox);
        this.labels();
        if (this.mode !== "game") this.show(this.mode);
        return;
      }
      if (id === "start") {
        this.started = true;
        this.play();
        if (!this.record) this.say("A / D 行走　·　空格跳跃　·　M 海图", 6);
      }
      if (id === "revisit") {
        let record = this.beforeDream;
        try {
          const latest = JSON.parse(
            localStorage.getItem(storageKey + "-exploration")
          );
          record = latest && !latest.progress.completed ? latest : JSON.parse(localStorage.getItem(storageKey + "-before-dream")) ?? record;
        } catch {
        }
        if (record) {
          this.record = record;
          this.exploring = true;
          this.started = true;
          this.makeGame();
          this.play();
          this.say("回到破梦之前。海图记着那些还没有走过的房间。");
        }
      }
      if (id === "new") this.show("confirm");
      if (id === "fresh") {
        this.record = null;
        this.beforeDream = null;
        this.exploring = false;
        try {
          localStorage.removeItem(storageKey + "-exploration");
          localStorage.removeItem(storageKey + "-before-dream");
        } catch {
        }
        this.makeGame(null, true);
        this.started = true;
        this.play();
        this.save();
      }
      if (id === "editor") this.leave();
      if (["pause", "map", "controls", "title"].includes(id)) this.show(id);
      if (id === "resume") this.play();
      if (id === "reset") {
        this.game.step({ resetPressed: true });
        this.entered = this.game.time;
        this.save();
        this.play();
        this.say("机关已复位，体力保留。");
      }
      if (id === "sound") {
        this.sound.toggle();
        this.labels();
        if (this.mode !== "game") this.show(this.mode);
      }
    }
    labels() {
      this.root.lang = locale === "en" ? "en" : "zh-CN";
      this.root.setAttribute("aria-label", t("ui.title"));
      this.stage.setAttribute("aria-label", t("ui.title"));
      const button = (id) => this.root.querySelector('.rq-buttons [data-action="' + id + '"]');
      button("language").textContent = locale === "en" ? "中" : "EN";
      button("language").setAttribute("aria-label", t("ui.language"));
      button("sound").textContent = this.sound.enabled ? "🔊" : "🔇";
      button("sound").setAttribute("aria-label", tr("声音", "Sound"));
      button("sound").setAttribute("aria-pressed", String(this.sound.enabled));
      button("view").textContent = this.whitebox ? tr("美术", "Art") : tr("白盒", "Boxes");
      button("reset").textContent = "R · " + t("ui.reset_room");
      this.root.querySelector('[data-action="pause"]').setAttribute("aria-label", t("ui.pause"));
      this.root.querySelector('[data-action="map"]').title = tr(
        "海图 M",
        "Atlas M"
      );
    }
    show(mode) {
      this.clear();
      this.mode = mode;
      this.sound.setAct(mode === "instrument" ? this.game.room.act : 0);
      this.root.dataset.screen = mode;
      this.overlay.hidden = false;
      const g = this.game, progress = g.progress;
      const button = (id, label, primary = false) => `<button data-action="${id}" class="${primary ? "rq-primary" : ""}">${label}</button>`;
      const close = button("resume", t("ui.resume"));
      const language = button(
        "language",
        locale === "en" ? "简体中文" : "English"
      );
      if (mode === "title") {
        const hasSave = Boolean(this.record || this.started);
        this.overlay.innerHTML = `<div class="rq-cover"><div class="rq-cover-copy"><h1><img class="rq-logo" src="assets/requiem/pixel/whale_requiem_title_logo.png" alt="${t("ui.title")}"></h1><div class="rq-title-rule"></div><div class="rq-title-actions">${button("start", progress.completed ? "再看终章" : hasSave ? t("ui.continue") : t("ui.start"), true)}${hasSave ? button("new", "重新开始") : ""}${button("editor", tr("返回官网", "Return to field guide"))}${language}</div></div></div>`;
      } else if (mode === "confirm") {
        this.overlay.innerHTML = `<div class="rq-card"><h2>从一线天光重新出发？</h2><p>新旅程将覆盖当前浏览器里的冒险进度。</p><div>${button("title", "保留进度")}${button("fresh", "开始新旅程", true)}</div></div>`;
      } else if (mode === "ending") {
        let revisit = Boolean(this.beforeDream);
        try {
          revisit ||= Boolean(localStorage.getItem(storageKey + "-before-dream"));
        } catch {
        }
        const memories = Object.keys(progress.flags).filter(
          (s) => s.startsWith("rubbing_")
        ).length;
        this.overlay.innerHTML = `<div class="rq-ending"><img class="rq-farewell-hippo" src="assets/requiem/hippo-idle.png" alt=""><div class="rq-ending-copy"><small>W H A L E &nbsp; R E Q U I E M</small><h1>潮声回来了</h1><p>小河马踏上白布尽头的沙滩。海风从空空的领巾下穿过。<br>在它身后，三副小小的骨头，替鲸守住了最后一个梦。</p><div class="rq-end-stats"><b>${timeLabel(this.elapsed)}<small>旅程时长</small></b><b>${progress.visited.length} / ${this.project.rooms.length}<small>走过的房间</small></b><b>${memories} / ${this.project.rooms.filter((r) => r.instrument).length}<small>复原的遗迹</small></b><b>${progress.stats.falls} · ${progress.stats.hits}<small>失足 · 受伤</small></b></div><p class="rq-act-times">${tr("六幕用时", "Act times")}　${progress.timing.acts.map((seconds, i) => numerals[i] + " " + timeLabel(seconds)).join("　")}<br>${tr("其中遗迹用时", "Time with relics")}　${timeLabel(progress.timing.instruments)}</p>${revisit && !this.preview ? button("revisit", "回到破梦前，继续探索", true) : ""}${button("editor", tr("返回官网", "Return to field guide"))}${button("title", "回到标题")}</div></div>`;
      } else if (mode === "instrument") {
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
          () => this.escape()
        );
      } else if (mode === "map") {
        this.overlay.innerHTML = `<div class="rq-card rq-atlas"><small>WHALE ATLAS</small><h2>鲸腹海图</h2><p>实心是已踏足的房间。菱形密室的另一端，会通往熟悉的地方。</p><div class="rq-map-grid"></div><footer>${close}</footer></div>`;
        const grid = this.overlay.querySelector(".rq-map-grid");
        const info = document.createElement("p");
        info.className = "rq-map-detail";
        const details = (room) => {
          const paths = room.entities.filter(
            (e) => e.type === "exit" && progress.visited.includes(e.props.toRoom)
          ).map((e) => e.props.label);
          info.textContent = tr(room.name) + "　·　" + (paths.length ? tr("相通的房间　", "Paths to ") + paths.map((s) => tr(s)).join(" / ") : tr("通往海图尚未标记之处", "Leads into uncharted territory")) + (room.instrument ? g.has("rubbing_" + room.id) ? tr("　·　遗迹已复原", " · Restored") : tr("　·　遗迹待复原", " · Unrestored") : "");
        };
        details(g.room);
        grid.after(info);
        for (let a = 1; a <= 6; a++) {
          const line = document.createElement("div");
          line.className = "rq-map-row";
          const label = document.createElement("strong");
          label.textContent = numerals[a - 1] + " " + tr(this.project.campaign.acts[a - 1]);
          line.append(label);
          for (const r of this.project.rooms.filter((r2) => r2.act === a)) {
            const seen = progress.visited.includes(r.id);
            const node = document.createElement(seen ? "button" : "span");
            node.className = (seen ? "visited " : "") + (r.id === g.room.id ? "current " : "") + (r.optional ? "secret" : "");
            node.textContent = seen ? tr(r.name).split(" · ").pop() : r.optional ? "◇" : "·";
            if (seen) node.onclick = () => details(r);
            if (seen && r.optional)
              node.title = r.entities.filter((e) => e.type === "exit").map((e) => tr(e.props.label)).join(" ↔ ");
            line.append(node);
          }
          grid.append(line);
        }
      } else if (mode === "controls") {
        this.overlay.innerHTML = `<div class="rq-card"><small>FIELD NOTES</small><h2>动作与机关</h2><dl class="rq-controls"><dt>A / D · 空格</dt><dd>行走、跳跃。松开空格可以提早落下。</dd><dt>鼠标左键</dt><dd>虾钳朝指针最近的八方向开火。硬面反冲五格，打空气三格，每次滞空留一枪。</dd><dt>E</dt><dd>切换河豚。借风、免酸，在水底鼓起跃出水面。</dd><dt>长按 Shift</dt><dd>吸附粗糙墙顶、拉箱、拉杆。W/S 沿墙爬，A/D 在顶上移动。重物需要同时开钳。</dd><dt>F / ↑</dt><dd>读壁画或进入近旁的密道。</dd><dt>R · M · Esc</dt><dd>复位本房、查看海图、暂停。受伤回到亲自站过的安全点，祭坛回满三心。</dd></dl>${close}</div>`;
      } else {
        this.save();
        this.overlay.innerHTML = `<div class="rq-card"><small>WHALE REQUIEM</small><h2>潮声暂歇</h2><p class="rq-room-name"></p><div class="rq-menu">${close}${button("controls", "动作与机关 H")}${button("map", "鲸腹海图 M")}${button("sound", this.sound.enabled ? "关闭声音" : "开启声音")}${language}${button("editor", tr("返回官网", "Return to field guide"))}</div></div>`;
        this.overlay.querySelector(".rq-room-name").textContent = tr(g.room.name) + "　·　" + timeLabel(this.elapsed) + tr("　·　已发现 ", " · Discovered ") + progress.knowledge.length + tr(" / 17 条生物习性", " / 17 traits") + (this.preview ? tr("　·　独立试玩", " · Room preview") : "");
      }
      translateTree(this.overlay);
      this.overlay.querySelector("button")?.focus({ preventScroll: true });
    }
    handleEvents() {
      for (const e of this.game.events) {
        if (e.type === "room") {
          if (e.roomId === "somnus" && !this.game.progress.flags.chase && !this.preview) {
            this.game.progress.elapsed = this.elapsed;
            this.beforeDream = this.game.snapshot();
            try {
              localStorage.setItem(
                storageKey + "-before-dream",
                JSON.stringify(this.beforeDream)
              );
            } catch {
            }
          }
          this.sound.setAct(this.game.room.act);
          this.entered = this.game.time;
          this.toast.textContent = "";
          this.aim = null;
        }
        if (e.type === "save") this.dirty = true;
        if (e.type === "reset") this.say("本房机关已复位。");
        if (e.type === "ability") {
          this.riteEnd = this.game.time + 1.15;
          this.say(t("ability." + e.ability) + " · " + skillTip[e.ability](), 7);
        }
        if (e.type === "checkpoint") this.say(t("altar.full"));
        if (e.type === "lore") this.say(e.text, 6);
        if (e.type === "heal") {
          this.scene.eating = this.game.time + 2 / 3;
          this.say("橘子 · 恢复一心");
        }
        if (e.type === "awakened") this.say("那只眼睛睁开了。回到鲸口！", 6);
        if (e.type === "echo") {
          this.game.effect(
            "echo",
            this.game.player.x,
            this.game.player.y,
            "#d6ece5",
            1.4,
            { ability: e.ability }
          );
          this.say(t("ability." + e.ability) + " · " + t("return.powers"));
        }
        if (e.type === "fall") this.say("回到落脚点。");
        if (e.type === "damage") {
          this.scene.hurt = this.game.time + 1 / 6;
          if (e.cause === "spike" && e.amount === 0.5)
            this.scene.poke = this.scene.hurt;
          this.say(tr("受伤", "Hit") + " · −" + e.amount + " ♥");
        }
        if (e.type === "revive") this.say(t("altar.respawn"));
        if (e.type === "mural") this.show("instrument");
        if (e.type === "restored")
          this.say(
            tr(e.title) + tr(" · 已复原，出口亮起。", " · Restored. The exit is open.")
          );
        if (e.type === "daylight") this.say("白布飘起来了。向左，走出鲸口。");
        if (e.type === "ending") {
          this.save();
          this.show("ending");
        }
      }
    }
    renderHUD() {
      const g = this.game, r = g.room, root = this.root, hp = g.progress.hearts;
      root.style.setProperty("--rq-accent", tints[r.act - 1]);
      root.querySelector(".rq-location small").textContent = "ACT " + numerals[r.act - 1] + "　/　" + tr(this.project.campaign.acts[r.act - 1]);
      root.querySelector(".rq-location strong").textContent = tr(r.name);
      const health = root.querySelector(".rq-health");
      const inflated = g.player.inflated;
      const healthKey = [hp, inflated, locale, this.whitebox].join("/");
      if (health.dataset.hp !== healthKey) {
        health.dataset.hp = healthKey;
        health.setAttribute(
          "aria-label",
          t("hud.health_value", { current: hp, max: 3 })
        );
        const c = health.getContext("2d");
        c.imageSmoothingEnabled = false;
        c.clearRect(0, 0, 48, 16);
        for (let i = 0; i < 3; i++) {
          const state = hp <= i ? "empty" : (inflated ? "shield_" : "") + (hp - i >= 1 ? "full" : "half");
          if (!this.whitebox && icon(c, "health", state, i * 16, 0)) continue;
          c.fillStyle = "#4a5361";
          c.fillRect(i * 16 + 1, 3, 14, 10);
          c.fillStyle = inflated ? "#f2c77d" : "#e67c89";
          c.fillRect(i * 16 + 1, 3, 14 * Math.min(1, Math.max(0, hp - i)), 10);
        }
      }
      const mini = root.querySelector('[data-action="map"] canvas'), ctx = mini.getContext("2d");
      const sx = 80 / r.cols, sy = 26 / r.rows;
      ctx.clearRect(0, 0, 82, 28);
      ctx.fillStyle = "#637974";
      g.terrain.forEach((row, y) => {
        for (let x = 0; x < row.length; x++)
          if (row[x] !== ".")
            ctx.fillRect(
              1 + x * sx,
              1 + y * sy,
              Math.max(1, sx),
              Math.max(1, sy)
            );
      });
      for (const door of g.exits) {
        if (door.props.secret && !g.progress.visited.includes(door.props.toRoom))
          continue;
        ctx.fillStyle = g.eligible(door) ? "#a6eddd" : "#d0987d";
        ctx.fillRect(1 + door.x * sx, 1 + (door.y + door.h - 2) * sy, 2, 3);
      }
      ctx.fillStyle = "#ffdf82";
      ctx.fillRect(g.player.x * sx, 1 + g.player.y * sy, 3, 3);
      const abilities = g.abilities;
      const inventory = root.querySelector(".rq-skills"), ic = inventory.getContext("2d");
      const names2 = ["shrimp", "puffer", "octopus"];
      const active = [g.player.shotCooldown > 0, inflated, g.player.hatOn];
      const states = names2.map(
        (name, i) => !abilities[name] ? "locked" : active[i] ? "active" : "ready"
      );
      const key = [...states, locale, this.whitebox].join("/");
      if (inventory.dataset.state !== key) {
        inventory.dataset.state = key;
        ic.imageSmoothingEnabled = false;
        ic.clearRect(0, 0, 64, 16);
        names2.forEach((name, i) => {
          if (!this.whitebox && icon(ic, name, states[i], 16 * i, 0)) return;
          ic.fillStyle = abilities[name] ? "#acf0df" : "#58616d";
          ic.fillRect(16 * i + 3, 4, 10, 8);
        });
        if (this.whitebox) {
          ic.fillStyle = "#edaa63";
          ic.fillRect(52, 4, 8, 8);
        } else icon(ic, "orange", "idle", 48, 0);
        const label = names2.filter((n) => abilities[n]).map((n) => t("ability." + n)).join(" · ");
        inventory.setAttribute(
          "aria-label",
          label || tr("尚未获得能力", "No abilities yet")
        );
      }
      const count = root.querySelector(".rq-oranges");
      count.textContent = "×" + g.progress.oranges;
      count.setAttribute(
        "aria-label",
        tr("橘子", "Oranges") + " " + g.progress.oranges
      );
      const near = g.entities.find(
        (e) => (e.type === "mural" || e.props?.manual) && g.eligible(e) && Math.abs(e.x + e.w / 2 - g.player.x - 0.5) < e.w / 2 + 1.2 && Math.abs(e.y + e.h / 2 - g.player.y - 0.5) < e.h / 2 + 1
      );
      const prompt = root.querySelector(".rq-prompt");
      const missing = r.memoryHint && !g.has("memory_" + r.act);
      const sealed = g.exits.find(
        (e) => !e.props.secret && !g.eligible(e) && Math.abs(pCenter(g.player) - e.x) < 4
      );
      prompt.textContent = missing && (g.time - this.entered < 10 || sealed || r.id === "somnus") ? tr(r.memoryHint) : sealed && r.instrument ? tr("按 F 修复遗迹", "Press F to restore") + " · " + tr(r.instrument.title) : near ? near.type === "mural" ? g.has(near.props.flag) ? tr("遗迹已复原") : r.instrument ? "F · " + tr(r.instrument.title) : "" : "F · " + tr(near.props.label) : g.time - this.entered < 7 && r.id !== "lookingglass" ? tr(r.hint) : "";
      if (this.messageUntil < g.time) this.toast.textContent = "";
    }
    frame(now) {
      if (!this.open) return;
      const realDt = Math.max(0, (now - this.last) / 1e3), dt = Math.min(0.1, realDt);
      this.last = now;
      if (!document.hidden && !this.focusPaused && ["game", "instrument"].includes(this.mode)) {
        this.elapsed += realDt;
        this.game.progress.timing.acts[this.game.room.act - 1] += realDt;
        if (this.mode === "instrument")
          this.game.progress.timing.instruments += realDt;
        if (this.mode === "game") {
          this.carry += dt;
          const key = (...codes) => codes.some((k) => this.keys.has(k)), press = (...codes) => codes.some((k) => this.presses.has(k));
          while (this.carry >= STEP && this.mode === "game") {
            this.carry -= STEP;
            this.game.step({
              x: Number(key("KeyD", "ArrowRight")) - Number(key("KeyA", "ArrowLeft")),
              y: Number(key("KeyS", "ArrowDown")) - Number(key("KeyW", "ArrowUp")),
              jump: key("Space"),
              jumpPressed: press("Space"),
              firePressed: press("Fire"),
              aim: this.aim?.direction,
              tentacle: key("ShiftLeft", "ShiftRight"),
              puffPressed: press("KeyE"),
              resetPressed: press("KeyR"),
              interactPressed: press("KeyF", "ArrowUp")
            });
            this.presses.clear();
            this.handleEvents();
          }
          const rite = Math.max(0, (this.riteEnd ?? 0) - this.game.time);
          this.stage.style.filter = rite ? "saturate(" + Math.max(0, 1 - rite) + ") brightness(" + (1 + rite * 0.45) + ")" : "";
          this.scene.draw(
            this.game,
            this.aim,
            key("ShiftLeft", "ShiftRight"),
            this.game.time - this.entered
          );
          this.renderHUD();
        }
        if (now - (this.savedAt ?? 0) > (this.dirty ? 750 : 15e3)) {
          this.save();
          this.savedAt = now;
          this.dirty = false;
        }
      }
      this.task = requestAnimationFrame((t2) => this.frame(t2));
    }
  };

  // campaign/audio-pack.js
  var acts = [
    "01_mouth_daylight",
    "02_stomach_acid_drip",
    "03_lung_wind_chime",
    "04_heart_pulse_chamber",
    "05_brain_mirror_dream",
    "06_requiem_whale_chase"
  ];
  var cues = {
    stepBone: "hippo_step_bone",
    stepFlesh: "hippo_step_flesh",
    jump: "hippo_jump",
    land: "hippo_land",
    push: "hippo_push_box",
    hurt: "hippo_hurt",
    death: "hippo_death",
    orange: "hippo_eat_orange",
    air: "shrimp_shoot_air",
    hard: "shrimp_shoot_hard",
    soft: "shrimp_shoot_soft_muffled",
    waterShot: "shrimp_shoot_water",
    crack: "shrimp_break_rock",
    ignite: "shrimp_ignite_candle",
    puff: "puffer_inflate",
    deflate: "puffer_deflate",
    wind: "puffer_wind_float",
    poke: "puffer_spike_poke",
    breach: "puffer_water_breach",
    hat: "octo_hat_pop",
    suction: "octo_suction_attach",
    climb: "octo_suction_climb",
    slip: "octo_slip_mucus",
    unplug: "octo_pull_plug",
    yank: "octo_k17_heavy_yank",
    snap: "teeth_snap",
    plate: "plate_press",
    tick: "plate_timer_tick",
    gate: "gate_open",
    dissolve: "salt_dissolve",
    altar: "altar_save_chime",
    roar: "whale_ghost_roar"
  };
  var AudioPack = class {
    constructor() {
      this.enabled = true;
      try {
        this.enabled = globalThis.window?.localStorage?.getItem("whaleforge-sound") !== "off";
      } catch {
      }
      this.buffers = /* @__PURE__ */ new Map();
      this.generation = 0;
      this.act = 0;
    }
    unlock() {
      if (!this.enabled || globalThis.navigator?.userActivation?.hasBeenActive === false)
        return;
      const Audio = globalThis.window?.AudioContext ?? globalThis.window?.webkitAudioContext;
      if (!Audio) return;
      try {
        if (!this.context) {
          this.context = new Audio();
          this.master = this.context.createGain();
          this.master.gain.value = 0.75;
          this.master.connect(this.context.destination);
        }
        if (this.context.state === "suspended")
          this.context.resume().then(() => this.syncMusic()).catch(() => {
          });
        else this.syncMusic();
        if (!this.warming) {
          this.warming = true;
          for (const name of Object.values(cues)) this.buffer(name);
        }
      } catch {
      }
    }
    toggle() {
      this.enabled = !this.enabled;
      try {
        globalThis.window?.localStorage?.setItem(
          "whaleforge-sound",
          this.enabled ? "on" : "off"
        );
      } catch {
      }
      if (this.master) this.master.gain.value = this.enabled ? 0.75 : 0;
      this.stopMusic();
      if (this.enabled) this.unlock();
    }
    buffer(name) {
      if (!this.buffers.has(name)) {
        const pending = window.readOpus(name).then((bytes) => this.context.decodeAudioData(bytes)).catch(() => {
          this.buffers.delete(name);
          return null;
        });
        this.buffers.set(name, pending);
      }
      return this.buffers.get(name);
    }
    voice(buffer, loop, volume) {
      const source = this.context.createBufferSource(), gain = this.context.createGain();
      gain.gain.value = volume;
      source.buffer = buffer;
      source.loop = loop;
      source.connect(gain).connect(this.master);
      source.onended = () => {
        source.disconnect();
        gain.disconnect();
      };
      source.start();
      return source;
    }
    async play(cue) {
      const name = cues[cue === "exit" ? "gate" : cue];
      if (!name || !this.enabled || this.context?.state !== "running") return;
      const generation = this.generation;
      const buffer = await this.buffer(name);
      if (buffer && this.enabled && this.context.state === "running" && generation === this.generation)
        this.voice(
          buffer,
          false,
          ["stepBone", "stepFlesh", "climb", "wind"].includes(cue) ? 0.36 : 0.8
        );
    }
    stopMusic() {
      this.generation++;
      this.music?.stop();
      this.music = null;
      this.playingAct = 0;
      this.pending = false;
    }
    setAct(act) {
      if (this.act === act) return;
      if (!act) this.stopMusic();
      else {
        this.generation++;
        this.pending = false;
      }
      this.act = act;
      this.syncMusic();
    }
    async syncMusic() {
      const name = acts[this.act - 1];
      if (!name || this.playingAct === this.act || this.pending || !this.enabled || this.context?.state !== "running")
        return;
      this.pending = true;
      const generation = this.generation;
      const buffer = await this.buffer(name);
      if (generation !== this.generation) return;
      this.pending = false;
      if (buffer && this.context.state === "running") {
        const previous = this.music;
        this.music = this.voice(buffer, true, 0.5);
        this.playingAct = this.act;
        previous?.stop();
      }
    }
  };

  // campaign/entry.js
  async function launch() {
    await loadCopy();
    const language = new URLSearchParams(location.search).get("lang");
    if (["en", "zh_CN"].includes(language) && locale !== language) toggleLocale();
    const entries = await Promise.all(Object.entries(window.campaignData.sprites).map(async ([key, path2]) => {
      const image = new Image();
      image.src = "assets/" + path2;
      await image.decode();
      return [key, image];
    }));
    const adventure = new Adventure(new AudioPack(), Object.fromEntries(entries));
    adventure.onLeave = () => location.assign("index.html?lang=" + locale + "#press");
    await adventure.start(withWorldLayout(window.campaignData.project));
    document.documentElement.dataset.ready = "true";
  }
  launch().catch((error) => {
    document.getElementById("loading").textContent = "Could not load the demo. " + error.message;
  });
})();
