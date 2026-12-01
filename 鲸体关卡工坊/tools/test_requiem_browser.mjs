// Run with Playwright installed, or point PLAYWRIGHT_MODULE to its ESM entry.
// Requests are fulfilled from the workshop on disk, including the real ES modules and media.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
const { chromium } = await import(
  process.env.PLAYWRIGHT_MODULE || 'playwright'
);
const root = new URL('../', import.meta.url);
const types = {
  js: 'application/javascript',
  css: 'text/css',
  json: 'application/json',
  html: 'text/html',
  png: 'image/png',
  webp: 'image/webp',
  ogg: 'audio/ogg',
};

test('Chromium · 启动、切换、51 房绘制、真实音频解码、双主题侧栏', async (t) => {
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
  assert.equal(duration.length, 38);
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
  await page.keyboard.press('Escape');
  await page.locator('.rq-overlay [data-action="editor"]').click();
  await page.setViewportSize({ width: 360, height: 320 });
  await page.goto('http://workshop.test/?mode=edit&embed=1');
  await page.waitForFunction(() => document.documentElement.dataset.ready);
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
  assert.deepEqual(errors, []);
});
