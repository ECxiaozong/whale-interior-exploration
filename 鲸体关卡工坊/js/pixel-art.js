const directory = 'assets/requiem/pixel/';
let sheets = {};
let images = {};
let loading;

export async function loadPixels() {
  if (typeof Image === 'undefined') return;
  loading ??= (async () => {
    const response = await fetch(directory + 'pixel_manifest.json');
    if (response.status === 404) return; // An older portable installation can still open the editor.
    if (!response.ok) throw Error('Pixel manifest: ' + response.status);
    const manifest = await response.json();
    const entries = await Promise.all(
      Object.entries(manifest.sheets).map(
        ([key, sheet]) =>
          new Promise((resolve, reject) => {
            const image = new Image();
            image.onload = () => resolve([key, image]);
            image.onerror = () => reject(Error('Pixel sheet: ' + sheet.image));
            image.src = directory + sheet.image;
          }),
      ),
    );
    sheets = manifest.sheets;
    images = Object.fromEntries(entries);
  })().catch((error) => {
    loading = undefined;
    throw error;
  });
  return loading;
}

function region(c, key, rect, x, y, w, h) {
  if (!images[key] || !rect || !w || !h) return false;
  c.drawImage(
    images[key],
    ...rect,
    Math.round(x),
    Math.round(y),
    Math.round(w),
    Math.round(h),
  );
  return true;
}

function frame(key, clip, seconds) {
  const a = sheets[key]?.animations?.[clip];
  if (!a) return;
  const index = Math.floor(Math.max(0, seconds) * a.fps);
  return a.frames[
    a.loop ? index % a.frames.length : Math.min(index, a.frames.length - 1)
  ];
}
export function animation(c, key, clip, seconds, x, y, w, h) {
  return region(c, key, frame(key, clip, seconds)?.rect, x, y, w, h);
}

const neighbors = [
  [0, -1],
  [1, -1],
  [1, 0],
  [1, 1],
  [0, 1],
  [-1, 1],
  [-1, 0],
  [-1, -1],
];
export function materialAt(tileAt, slicks) {
  return (x, y) => {
    const tile = tileAt(x, y);
    if (tile !== 'H' && tile !== 'S') return null;
    const slick = slicks.some(
      (e) => x < e.x + e.w && x + 1 > e.x && y < e.y + e.h && y + 1 > e.y,
    );
    if (tile === 'H') return slick ? 'slick_hard' : 'hard_bone';
    return slick ? 'mucus_soft' : 'soft_flesh';
  };
}
// A two-tone stamp keeps the same silhouette against both dark and light wall art.
const stamps = new Map();
export function wallPattern(c, x, y, material) {
  if (!material) return;
  if (!stamps.has(material)) {
    const stamp = document.createElement('canvas');
    stamp.width = stamp.height = 16;
    const brush = stamp.getContext('2d');
    brush.beginPath();
    if (material === 'soft_flesh') {
      for (const [cx, cy] of [[4, 4], [12, 12]]) {
        brush.moveTo(cx + 2, cy);
        brush.arc(cx, cy, 2, 0, 2 * Math.PI);
      }
    } else if (material === 'hard_bone') {
      brush.moveTo(8, 2);
      brush.lineTo(14, 8);
      brush.lineTo(8, 14);
      brush.lineTo(2, 8);
      brush.closePath();
    } else if (material === 'slick_hard') {
      for (const offset of [-8, 0, 8]) {
        brush.moveTo(offset, 16);
        brush.lineTo(offset + 16, 0);
      }
    } else {
      brush.moveTo(0, 8);
      brush.lineTo(4, 4);
      brush.lineTo(8, 12);
      brush.lineTo(12, 4);
      brush.lineTo(16, 8);
    }
    brush.strokeStyle = '#111';
    brush.lineWidth = 4;
    brush.stroke();
    brush.strokeStyle = brush.fillStyle = '#fff';
    brush.lineWidth = 1.5;
    if (material === 'soft_flesh') brush.fill();
    else brush.stroke();
    stamps.set(material, stamp);
  }
  c.drawImage(stamps.get(material), x * 16, y * 16);
}
export function wall(c, x, y, at) {
  const key = 'wall_2x2_autotile_sheet',
    sheet = sheets[key];
  if (!sheet) return false;
  const material = at(x, y);
  if (!material) return false;
  let mask = 0;
  for (let i = 0; i < 8; i++) {
    const [dx, dy] = neighbors[i];
    if (at(x + dx, y + dy) === material) mask |= 1 << i;
  }
  for (let i = 1; i < 8; i += 2) {
    if (!(mask & (1 << (i - 1))) || !(mask & (1 << ((i + 1) % 8))))
      mask &= ~(1 << i);
  }
  const [mx, my] = sheet.materials[material],
    [cx, cy] = sheet.mask_cells[mask];
  return region(
    c,
    key,
    [(mx + cx) * 16, (my + cy) * 16, 16, 16],
    x * 16,
    y * 16,
    16,
    16,
  );
}

export function fluid(c, x, y, w, h, seconds, acid) {
  const key = 'fluid_water_acid_sheet';
  if (!images[key]) return false;
  const { row, fps } = sheets[key][acid ? 'acid' : 'water'];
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

export function prop(c, name, index, x, y, w, h) {
  const frames = sheets.props_sheet?.sprites[name]?.frames;
  return region(c, 'props_sheet', frames?.[index]?.rect, x, y, w, h);
}

export function icon(c, group, state, x, y) {
  return region(
    c,
    'hud_icons_sheet',
    sheets.hud_icons_sheet?.groups[group]?.frames[state]?.rect,
    x,
    y,
    16,
    16,
  );
}

export function eye(c, x, y, w, h, targetX, targetY) {
  if (!images.abyss_eye_socket) return false;
  const dx = targetX - x - w / 2,
    dy = targetY - y - h / 2,
    d = Math.max(32, Math.hypot(dx, dy));
  region(c, 'abyss_eye_socket', [0, 0, 64, 40], x, y, w, h);
  region(
    c,
    'abyss_eye_pupil',
    [0, 0, 16, 16],
    x + w * (0.375 + dx / d / 8),
    y + h * (0.3 + dy / d / 20),
    w / 4,
    h * 0.4,
  );
  return true;
}

export function spirit(c, ability, clip, t, x, y, w, h) {
  return animation(c, ability + '_spirit_sheet', clip, t, x, y, w, h);
}

export function whale(c, head, time) {
  const age = time - (head.born ?? 0);
  const bite = time - (head.biteAt ?? -1);
  const clip =
    age < 0.8
      ? 'roar_telegraph'
      : head.stun > 0
        ? 'stunned_held'
        : bite < 1 / 3
          ? 'chomp_lunge'
          : 'chase_glide';
  const f = frame(
    'whale_ghost_head_sheet',
    clip,
    clip === 'chomp_lunge' ? bite : age,
  );
  if (!f) return;
  // Keep the existing physical head aligned to the luminous jaw on every frame.
  const [hx, hy, hw, hh] = f.hurtbox_rect;
  c.save();
  const scale = (head.w * 16) / hw;
  c.translate(
    (head.x + (head.facing > 0 ? head.w : 0)) * 16,
    (head.y + head.h / 2) * 16,
  );
  c.scale((head.facing > 0 ? -1 : 1) * scale, scale);
  c.translate(-hx, -hy - hh / 2);
  let x = 96,
    y = 32;
  for (const [i, clip] of [
    'shoulder',
    'ribcage',
    'peduncle',
    'flukes',
  ].entries()) {
    const body = frame('whale_ghost_body_segments', clip, time + i / 6);
    c.save();
    c.translate(x, y);
    const angle = Math.sin(time * 3 - i * 0.9) * 0.085;
    c.rotate(angle);
    const [ix, iy] = body.socket_in_px;
    region(c, 'whale_ghost_body_segments', body.rect, -ix, -iy, 64, 64);
    c.restore();
    if (!body.socket_out_px) break;
    const [ox, oy] = body.socket_out_px;
    x += (ox - ix) * Math.cos(angle) - (oy - iy) * Math.sin(angle);
    y += (ox - ix) * Math.sin(angle) + (oy - iy) * Math.cos(angle);
  }
  region(c, 'whale_ghost_head_sheet', f.rect, 0, 0, 96, 64);
  c.restore();
}

export function player(
  c,
  p,
  time,
  { hat = false, eating = 0, hurt = 0, poke = 0 } = {},
) {
  if (!images.hippo_base_sheet) return false;
  const ceiling = p.cling?.axis === 'y',
    moving = Math.abs(p.vx) > 0.4;
  let key = 'hippo_base_sheet',
    clip = moving ? 'walk' : 'idle',
    age = time;
  if (poke > time || p.inflated) {
    key = 'hippo_puffer_sheet';
    age = time - (p.inflatedAt ?? -1);
    clip = age < 1 / 3 ? 'inflate' : 'float_glide';
    if (poke > time) {
      clip = 'spike_poke';
      age = time + 1 / 6 - poke;
    }
  } else if (hurt > time) {
    clip = 'hurt';
    age = time + 1 / 6 - hurt;
  } else if (eating > time) {
    clip = 'eat_orange';
    age = time + 2 / 3 - eating;
  } else if (!ceiling && (p.cling || p.pullBox || hat)) {
    key = 'octopus_hat_cling_sheet';
    clip = p.cling ? 'wall_cling_climb' : p.pullBox ? 'pull_box' : 'hat_pop';
    if (clip === 'hat_pop') {
      age = time - (p.hatAt ?? 0);
      if (age >= 3 / 8) {
        const idle = sheets[key].subclips.hat_idle;
        age =
          idle.indices[Math.floor(age * idle.fps) % idle.indices.length] /
          sheets[key].animations[clip].fps;
      }
    }
  } else if (ceiling) clip = 'walk';
  else if (p.pushing) clip = 'push';
  else if (!p.grounded || time < (p.landedAt ?? -1) + 0.1) {
    clip = 'jump_fall_land';
    age = (p.grounded ? 3 : p.vy < -3 ? 0 : p.vy > 3 ? 2 : 1) / 10;
  }
  const f = frame(key, clip, age);
  c.save();
  c.translate(
    Math.round((p.x + p.w / 2) * 16),
    Math.round((p.y + (ceiling ? 0 : p.h)) * 16),
  );
  c.scale(p.facing < 0 ? -1 : 1, ceiling ? -1 : 1);
  const [ax, ay] = f.anchor_px;
  region(c, key, f.rect, -ax / 2, -ay / 2, f.rect[2] / 2, f.rect[3] / 2);
  if (ceiling) {
    const hat = sheets.octopus_hat_cling_sheet.hat_overlay;
    region(c, 'octopus_hat_cling_sheet', hat.rect, -2.5, -15.5, 4, 3);
  }
  c.restore();
  return true;
}

export function pixelEffect(c, e) {
  const x = e.x * 16,
    y = e.y * 16;
  if (e.kind === 'trace' && images.shrimp_claw_vfx_sheet) {
    const ox = e.origin.x * 16,
      oy = e.origin.y * 16;
    c.save();
    c.translate(ox, oy);
    c.rotate(
      (Math.round(Math.atan2(y - oy, x - ox) / (Math.PI / 4)) * Math.PI) / 4,
    );
    animation(
      c,
      'shrimp_claw_vfx_sheet',
      'claw_flash',
      e.age / e.duration / 4,
      -12,
      -12,
      24,
      24,
    );
    c.restore();
    return true;
  }
  if (e.kind === 'ring' && e.shot && !e.soft) {
    const clip =
      sheets.shrimp_claw_vfx_sheet?.subclips[
        e.hard ? 'ring_solid' : 'ring_air'
      ];
    if (clip) {
      const index =
        clip.indices[Math.min(1, Math.floor((2 * e.age) / e.duration))];
      const ring =
        sheets.shrimp_claw_vfx_sheet.animations[clip.source].frames[index];
      return region(
        c,
        'shrimp_claw_vfx_sheet',
        ring.rect,
        x - 12,
        y - 12,
        24,
        24,
      );
    }
  }
  const combat = {
    flash: 'shrimp_hard_hitstop',
    chips: 'rock_shatter',
    hurt: 'hippo_hurt_flash',
    soft: 'shrimp_soft_muffle',
  };
  const magic = {
    ripple: 'mirror_ripple',
    stream: 'wind_streak',
    breach: 'water_breach_spray',
    acidSplash: 'acid_splash_bubble',
    heal: 'orange_heal_sparkle',
    save: 'altar_white_cleanse',
    corrupt: 'altar_purple_corrupt',
    yank: 'k17_anchor_spark',
  };
  const kind = e.soft ? 'soft' : e.kind;
  return animation(
    c,
    combat[kind] ? 'vfx_combat_impact_sheet' : 'vfx_world_magic_sheet',
    combat[kind] || magic[kind],
    e.age,
    x - 12,
    y - 12,
    24,
    24,
  );
}

export function drawProp(c, e, t, x, y, w, h) {
  const props = e.props ?? {};
  switch (e.type) {
    case 'candle':
      return prop(
        c,
        'candle',
        props.lit ? 1 + (Math.floor(t * 8) % 3) : 0,
        x,
        y,
        w,
        h,
      );
    case 'orange':
      return e.taken || prop(c, 'orange', Math.floor(t * 4) % 2, x, y, w, h);
    case 'trapdoor':
      return prop(c, 'heavy_hatch', Number(Boolean(e.shake)), x, y, w, h);
    case 'heavy_anchor':
      return prop(c, 'rust_anchor', Number(Boolean(e.shake)), x, y, w, h);
    case 'bone_box':
      return prop(c, 'bone_crate', 0, x, y, w, h);
    case 'salt_block':
      return prop(c, 'salt', e.dissolve ? 1 : 0, x, y, w, h);
    case 'spike': {
      const dir = props.dir ?? 'up',
        sideways = dir === 'left' || dir === 'right';
      const count = Math.max(1, Math.round((sideways ? h : w) / 16));
      const sw = sideways ? w : w / count,
        sh = sideways ? h / count : h;
      if (!images.props_sheet) return false;
      for (let i = 0; i < count; i++)
        prop(
          c,
          'fishbone',
          ['up', 'down', 'left', 'right'].indexOf(dir),
          x + (sideways ? 0 : i * sw),
          y + (sideways ? i * sh : 0),
          sw,
          sh,
        );
      return true;
    }
    default:
      return false;
  }
}

export const pixelsReady = () => Boolean(images.hippo_base_sheet);
