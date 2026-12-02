// Run with Playwright installed, or point PLAYWRIGHT_MODULE to its ESM entry.
// Requests are fulfilled from the workshop on disk, including the real ES modules and media.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
const { chromium } = await import(
  process.env.PLAYWRIGHT_MODULE || 'playwright'
);
const root = new URL('../', import.meta.url);
const pack = JSON.parse(await readFile(new URL('assets/requiem/i18n_8lang.json', root)));
const types = {
  js: 'application/javascript',
  css: 'text/css',
  json: 'application/json',
  html: 'text/html',
  png: 'image/png',
  webp: 'image/webp',
  ogg: 'audio/ogg',
};

test('Chromium · 启动、切换、八语、51 房绘制、39 音频解码、四墙纹样与双主题侧栏', async (t) => {
  const browser = await chromium.launch({
    executablePath: process.env.CHROMIUM_EXECUTABLE,
    args: process.env.CHROMIUM_SINGLE_PROCESS
      ? ['--single-process', '--in-process-gpu', '--disable-gpu']
      : [],
  });
  t.after(() => browser.close());
  const page = await browser.newPage({ viewport: { width: 960, height: 640 } });
  const errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.route('http://workshop.test/**', async (route) => {
    const path =
      decodeURIComponent(new URL(route.request().url()).pathname.slice(1)) ||
      'index.html';
    if (path === '__whaleforge_health')
      return route.fulfill({ json: { selfUpdate: false, isGitRepo: true } });
    await route.fulfill({
      body: await readFile(new URL(path, root)),
      contentType: types[path.split('.').pop()],
    });
  });
  await page.goto('http://workshop.test');
  assert.equal(
    await page.locator('.rq-cover [data-action="start"]').innerText(),
    'Start',
  );
  assert.ok(
    await page
      .locator('.rq-logo')
      .evaluate((el) => el.complete && el.naturalWidth > 0),
  );
  assert.equal(
    await page.evaluate(() => Boolean(window.whaleForge.sfx.context)),
    false,
  );
  await page.locator('.rq-cover [data-action="language"]').click();
  assert.equal(
    await page.locator('.rq-cover [data-action="start"]').innerText(),
    '开始',
  );
  await page.locator('.rq-cover [data-action="start"]').click();
  await page.waitForFunction(() => window.whaleForge.sfx.music?.loop);
  const controls = page.locator('.rq-buttons');
  await controls.locator('[data-action="view"]').click();
  assert.equal(
    await page.evaluate(() => window.whaleForge.adventure.scene.whitebox),
    true,
  );
  await controls.locator('[data-action="view"]').click();
  await controls.locator('[data-action="sound"]').click();
  assert.ok(
    await page.evaluate(
      () =>
        !window.whaleForge.sfx.music &&
        window.whaleForge.sfx.master.gain.value === 0,
    ),
  );
  await controls.locator('[data-action="sound"]').click();
  for (const lang of pack.locales) {
    await controls.locator('[data-locale]').selectOption(lang);
    assert.equal(await page.locator('.rq-location strong').innerText(), pack.strings['web.room.daybreak.name'][lang]);
    assert.equal(await page.locator('.rq-prompt').innerText(), pack.strings['web.room.daybreak.hint'][lang]);
    await page.keyboard.press('KeyM');
    assert.equal(await page.locator('.rq-atlas h2').innerText(), pack.strings['web.phrase.whale_atlas'][lang]);
    await page.keyboard.press('KeyM');
  }
  await controls.locator('[data-locale]').selectOption('zh_CN');
  await page.keyboard.press('Space');
  const duration = await page.evaluate(async () => {
    const a = window.whaleForge.adventure,
      audio = a.sound,
      g = a.game;
    const { acts, cues } = await import('./js/audio-pack.js');
    const durations = await Promise.all(
      [...acts, ...Object.values(cues)].map(
        async (n) => (await audio.buffer(n))?.duration,
      ),
    );
    // Use each real room's geometry, effects, camera, sprite sheets and clipped draw calls.
    for (const r of a.project.rooms) {
      g.go(r.id);
      if (r.act === 6) {
        g.progress.flags.chase = true;
        g.startHead();
      }
      a.handleEvents();
      a.scene.draw(g, null, false, 0);
      if (a.scene.ctx.imageSmoothingEnabled)
        throw Error('Nearest filtering lost');
    }
    g.progress.hearts = 2.5;
    g.player.inflated = true;
    a.renderHUD();
    return durations;
  });
  assert.equal(duration.length, 39);
  assert.ok(duration.every((v) => v > 0));
  await page.waitForFunction(
    () =>
      window.whaleForge.sfx.playingAct ===
      window.whaleForge.adventure.game.room.act,
  );
  assert.equal(
    await page.locator('.rq-health').getAttribute('aria-label'),
    '生命：2.5／3',
  );
  await controls.locator('[data-action="language"]').click();
  assert.equal(
    await page.locator('.rq-health').getAttribute('aria-label'),
    'Hearts: 2.5 / 3',
  );
  // Compare actual wall pixels in the four-material room with the game clock held fixed.
  await page.evaluate(() => {
    const a = window.whaleForge.adventure;
    a.game.go('histology');
    a.handleEvents();
    a.game.player.x = 19;
  });
  const wallPixels = () => page.evaluate(() => {
    const { game, scene } = window.whaleForge.adventure;
    scene.draw(game, null, false, 0);
    return [10, 16, 23, 29].map((col) => Array.from(scene.ctx.getImageData(
      col * 16 - scene.cam.x, 14 * 16 - scene.cam.y, 16, 16,
    ).data));
  });
  for (const whitebox of [false, true]) {
    if (whitebox) await controls.locator('[data-action="view"]').click();
    const plain = await wallPixels();
    await controls.locator('[data-action="patterns"]').click();
    const stamped = await wallPixels();
    stamped.forEach((tile, i) => assert.notDeepEqual(tile, plain[i]));
    // The white foreground itself must give each material a distinct shape.
    const masks = stamped.map((tile) => tile.filter((r, i) => i % 4 === 0)
      .map((r) => Number(r > 215)).join(''));
    assert.equal(new Set(masks).size, 4);
    await page.keyboard.press('KeyC');
    assert.equal(await controls.locator('[data-action="patterns"]').getAttribute('aria-pressed'), 'false');
  }

  // Simulate a standard controller through the browser API and step the normal game loop.
  const input = await page.evaluate(() => {
    const a = window.whaleForge.adventure, g = a.game;
    const pad = { axes: [1, 0, -1, -1], buttons: [], index: 0 };
    Object.defineProperty(navigator, 'getGamepads', { configurable: true, value: () => [pad] });
    pad.buttons[7] = pad.buttons[0] = { pressed: true };
    cancelAnimationFrame(a.task);
    a.carry = 0;
    a.frame(a.last + 17);
    const first = { ...g.command };
    cancelAnimationFrame(a.task);
    a.frame(a.last + 18);
    delete navigator.getGamepads;
    return [first, g.command];
  });
  assert.ok(input[0].jumpPressed && input[0].firePressed);
  assert.equal(input[0].aim, 'upLeft');
  assert.equal(input[0].x, 1);
  assert.ok(!input[1].jumpPressed && !input[1].firePressed);

  await controls.locator('[data-locale]').selectOption('fr');
  await page.evaluate(() => {
    const a = window.whaleForge.adventure, g = a.game;
    g.go('votive');
    const mural = g.entities.find((e) => e.type === 'mural');
    Object.assign(g.player, { x: mural.x, y: mural.y });
    g.step({ interactPressed: true });
    a.handleEvents();
  });
  assert.equal(await page.locator('.rq-instrument h2').innerText(), pack.strings['web.relic.votive.title'].fr);
  assert.equal(await page.locator('.rq-cell').first().getAttribute('aria-label'),
    pack.strings['web.relic.cell'].fr.replace('{row}', '1').replace('{col}', '1'));
  await page.locator('[data-close]').click();
  await page.evaluate(() => {
    const a = window.whaleForge.adventure, g = a.game;
    g.events = [];
    g.go('outlight');
    Object.assign(g.progress.flags, { awakened: true, echo_octopus: true, echo_puffer: true, echo_shrimp: true });
    g.player.x = 5.5;
    g.player.y = 15;
    a.handleEvents();
    g.events = [];
    g.fire('left');
    a.handleEvents();
    if (!g.entities.find((e) => e.type === 'final_tooth').removed || g.progress.completed)
      throw Error('Expected an open tooth before reaching the shore');
  });
  await page.waitForFunction(() => window.whaleForge.sfx.playingAct === 6);
  await page.evaluate(() => {
    const a = window.whaleForge.adventure;
    for (let i = 0; i < 240 && !a.game.progress.completed; i++) {
      a.game.step({ x: -1 });
      a.handleEvents();
    }
    if (!a.game.progress.completed) throw Error('Failed to walk through the open tooth');
  });
  await page.waitForFunction(() => window.whaleForge.sfx.playingAct === 7);
  assert.equal(await page.locator('.rq-ending h1').innerText(), pack.strings['web.ending.title'].fr);
  assert.deepEqual(await page.locator('.rq-end-stats small').allTextContents(),
    ['time', 'rooms', 'relics', 'falls'].map((key) => pack.strings['web.ending.' + key].fr));
  await page.locator('.rq-ending [data-action="editor"]').click();
  assert.equal(await page.evaluate(() => window.whaleForge.sfx.act), 0);
  await page.setViewportSize({ width: 360, height: 320 });
  await page.goto('http://workshop.test/?mode=edit&embed=1');
  await page.waitForFunction(() => document.documentElement.dataset.ready);
  assert.equal(await page.locator('html').getAttribute('lang'), 'fr');
  await page.evaluate(() => {
    document.body.classList.add('atlas-widget');
    window.whaleForge.atlasV2.applyPresentation('workspace');
  });
  for (const lang of pack.locales) {
    await page.locator('.canvas-toolbar [data-locale]').selectOption(lang);
    assert.equal(await page.locator('#roomTitle').innerText(), pack.strings['web.room.daybreak.name'][lang]);
    for (const theme of ['light', 'dark']) {
      const layout = await page.evaluate((theme) => {
        document.body.classList.add('atlas-widget');
        const app = window.whaleForge;
        app.atlasV2.applyPresentation('workspace');
        app.atlasV2.applyHostTheme(theme);
        const bounds = (selector) =>
          document.querySelector(selector).getBoundingClientRect().toJSON();
        return Object.fromEntries(
          [
            '.topbar',
            '.mode',
            '#editMode',
            '#playMode',
            '.room-controls',
            '.top-actions',
          ].map((key) => [key, bounds(key)]),
        );
      }, theme);
      assert.equal(layout['#editMode'].top, layout['#playMode'].top);
      assert.ok(layout['.room-controls'].right <= layout['.mode'].left);
      assert.ok(layout['.mode'].right <= layout['.top-actions'].left);
      assert.ok(
        layout['.top-actions'].right <= 360 && layout['.topbar'].height <= 50,
      );
    }
  }
  const editorWalls = (whitebox) => page.evaluate((whitebox) => {
    const app = window.whaleForge, room = app.project.rooms.find((r) => r.id === 'histology');
    app.whitebox = whitebox;
    const canvas = document.createElement('canvas');
    canvas.width = room.cols * 16;
    canvas.height = room.rows * 16;
    const ctx = canvas.getContext('2d');
    app.renderer.roomArt(ctx, room, 0, null, (x, y) => room.terrain[y]?.[x]);
    return [10, 16, 23, 29].map((x) => Array.from(ctx.getImageData(x * 16, 14 * 16, 16, 16).data));
  }, whitebox);
  const originalArt = await editorWalls(false), originalBoxes = await editorWalls(true);
  await page.locator('#patterns').click();
  assert.equal(await page.locator('#patterns').getAttribute('aria-pressed'), 'true');
  for (const [whitebox, original] of [[false, originalArt], [true, originalBoxes]]) {
    const changed = await editorWalls(whitebox);
    changed.forEach((tile, i) => assert.notDeepEqual(tile, original[i]));
  }
  await page.keyboard.press('KeyC');
  assert.equal(await page.locator('#patterns').getAttribute('aria-pressed'), 'false');
  // Verify MacBook trackpad two-finger pan, pinch-zoom (wheel+ctrlKey & WebKit gesture), and overview zoom-out.
  const nav = await page.evaluate(() => {
    const app = window.whaleForge;
    const c = app.canvas;
    const b = c.getBoundingClientRect();
    const cx = b.left + b.width / 2;
    const cy = b.top + b.height / 2;
    app.fit();
    const start = { ...app.view };
    c.dispatchEvent(new WheelEvent('wheel', { deltaX: 48, deltaY: -32, clientX: cx, clientY: cy, bubbles: true, cancelable: true }));
    const afterPan = { ...app.view };
    c.dispatchEvent(new WheelEvent('wheel', { deltaY: -30, ctrlKey: true, clientX: cx, clientY: cy, bubbles: true, cancelable: true }));
    const afterCtrlZoom = { ...app.view };
    const gStart = new Event('gesturestart', { bubbles: true, cancelable: true });
    Object.assign(gStart, { scale: 1, clientX: cx, clientY: cy });
    c.dispatchEvent(gStart);
    // Synthetic ctrl+wheel during an active WebKit gesture must not double-zoom.
    c.dispatchEvent(new WheelEvent('wheel', { deltaY: -30, ctrlKey: true, clientX: cx, clientY: cy, bubbles: true, cancelable: true }));
    const duringGestureWheel = { ...app.view };
    const gChange = new Event('gesturechange', { bubbles: true, cancelable: true });
    Object.assign(gChange, { scale: 1.5, clientX: cx, clientY: cy });
    c.dispatchEvent(gChange);
    const afterGesture = { ...app.view };
    c.dispatchEvent(new Event('gestureend', { bubbles: true, cancelable: true }));
    return { start, afterPan, afterCtrlZoom, duringGestureWheel, afterGesture };
  });
  assert.ok(Math.abs(nav.afterPan.x - (nav.start.x - 48)) < 1e-6);
  assert.ok(Math.abs(nav.afterPan.y - (nav.start.y + 32)) < 1e-6);
  assert.equal(nav.afterPan.zoom, nav.start.zoom);
  assert.ok(nav.afterCtrlZoom.zoom > nav.afterPan.zoom * 1.2);
  assert.equal(nav.duringGestureWheel.zoom, nav.afterCtrlZoom.zoom);
  assert.ok(Math.abs(nav.afterGesture.zoom - Math.min(6, nav.afterCtrlZoom.zoom * 1.5)) < 1e-5);
  // A first update performed by the previous client skips the new asset path.
  // The local launcher must still boot and offer the same revision for repair.
  await page.route('**/assets/requiem/i18n_8lang.json', (r) => r.fulfill({ status: 404 }));
  await page.route('**/__whaleforge_health', (r) => r.fulfill({ json: {
    selfUpdate: true, isGitRepo: false, versionInfo: { commitSha: 'already-installed' },
  } }));
  await page.route('https://api.github.com/**/commits?*', (r) => r.fulfill({ json: [
    { sha: 'already-installed', commit: { message: 'Workshop release' } },
  ] }));
  await page.goto('http://workshop.test/?mode=edit');
  await page.waitForFunction(() => window.whaleForge?.ui?.syncPanel?.localUpdater.supported);
  assert.equal(await page.locator('.canvas-toolbar option').count(), 2);
  await page.evaluate(async () => {
    const panel = window.whaleForge.ui.syncPanel;
    panel.config.token = 'local-test-fixture';
    await panel.checkAppUpdate();
  });
  assert.equal(await page.locator('#appUpdateBadge').innerText(), '补齐语言包');
  assert.deepEqual(errors, []);
});
