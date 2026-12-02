// Run with node test_showcase.mjs. --static only needs Node's standard library.
import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { readFile, readdir, mkdtemp, rm } from 'node:fs/promises';
import { homedir } from 'node:os';
import { join, dirname, resolve, extname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { runInNewContext, Script } from 'node:vm';

const sourceRoot = dirname(fileURLToPath(import.meta.url));
const root = process.env.SHOWCASE_ROOT ? resolve(process.env.SHOWCASE_ROOT) : sourceRoot;
const read = (path) => readFile(join(root, path));
const string = async (path) => (await read(path)).toString();
async function walk(dir) {
  const paths = [];
  for (const entry of await readdir(join(root, dir), { withFileTypes: true })) {
    const path = dir + '/' + entry.name;
    paths.push(...(entry.isDirectory() ? await walk(path) : [path]));
  }
  return paths;
}
const files = await walk('assets');
const images = files.filter((f) => /\.(png|webp|gif|jpg)$/.test(f));
const oggs = files.filter((f) => f.endsWith('.ogg'));
const music = oggs.filter((f) => /\/0[1-7]_/.test(f)).sort();
const available = new Set(files);
assert.equal(music.length, 7);
assert.equal(oggs.length, 39);
for (const f of images) {
  const bytes = await read(f);
  const signatures = {
    '.png': bytes.subarray(1, 4).toString() === 'PNG',
    '.webp': bytes.subarray(8, 12).toString() === 'WEBP',
    '.gif': bytes.subarray(0, 4).toString() === 'GIF8',
    '.jpg': bytes.readUInt16BE(0) === 0xffd8,
  };
  assert.ok(signatures[extname(f)], f);
}
const clips = files.filter((p) => p.startsWith('assets/gifs/')).sort();
const shotFiles = files.filter((p) => p.startsWith('assets/screenshots/with_hud/')).sort()
  .map((p) => p.split('/').at(-1));
assert.equal(clips.length, 6);
assert.equal(shotFiles.length, 10);
for (const file of shotFiles) {
  for (const variant of ['with_hud', 'clean_no_hud']) {
    const png = await read('assets/screenshots/' + variant + '/' + file);
    assert.equal(png.readUInt32BE(16), 1920);
    assert.equal(png.readUInt32BE(20), 1080);
  }
}
const trailer = await read('assets/media/trailer_60s_web.mp4');
assert.ok(trailer.length <= 6_000_000);
const atoms = [];
for (let pos = 0; pos < trailer.length;) {
  const length = trailer.readUInt32BE(pos);
  assert.ok(length >= 8 && pos + length <= trailer.length);
  atoms.push(trailer.toString('ascii', pos + 4, pos + 8));
  pos += length;
}
assert.ok(atoms.includes('moov') && atoms.indexOf('moov') < atoms.indexOf('mdat'));
assert.ok((await read('assets/audio/07_morning_shore_epilogue.ogg')).length < 600_000);
const storeContext = { window: {} };
runInNewContext(await string('assets/store-copy.js'), storeContext);
const catalog = JSON.parse(JSON.stringify(storeContext.window.storeCopy));
assert.deepEqual(Object.keys(catalog).sort(), ['de','en','es','fr','ja','ko','pt_BR','zh_CN']);
const originalCatalog = join(sourceRoot, '../多语种出海本地化包/steam_store/steam_store_8lang.json');
if (existsSync(originalCatalog)) assert.deepEqual(catalog, JSON.parse(await readFile(originalCatalog)));
for (const f of oggs) {
  const bytes = await read(f),
    name = f.split('/').at(-1).slice(0, -4);
  assert.equal(bytes.toString('ascii', 0, 4), 'OggS');
  assert.ok(bytes.includes(Buffer.from('OpusHead')));
  let decoded;
  runInNewContext(await string('assets/local-audio/' + name + '.js'), {
    window: {
      receiveOpus(id, b64) {
        assert.equal(id, name);
        decoded = Buffer.from(b64, 'base64');
      },
    },
  });
  assert.deepEqual(decoded, bytes, name);
}
const dataContext = { window: {} };
runInNewContext(await string('assets/game/campaign-data.js'), dataContext);
const game = dataContext.window.campaignData;
assert.equal(game.project.rooms.length, 51);
assert.equal(new Set(game.project.rooms.map((r) => r.act)).size, 6);
for (const sheet of Object.values(game.pixels.sheets))
  assert.ok(available.has('assets/requiem/pixel/' + sheet.image), sheet.image);
for (const path of Object.values(game.sprites))
  assert.ok(available.has('assets/' + path), path);
const siteHTML = await string('index.html');
for (const f of ['index.html', 'play.html', 'assets/press/ost-booklet.html', 'styles.css', 'play.css']) {
  const text = await string(f);
  const refs = f.endsWith('.html')
    ? [...text.matchAll(/(?:src|href)="([^"]+)"/g)].map((m) => m[1])
    : [...text.matchAll(/url\(['"]?([^)'"]+)['"]?\)/g)].map((m) => m[1]);
  for (const ref of refs) {
    if (ref.startsWith('#'))
      assert.ok(siteHTML.includes('id="' + ref.slice(1) + '"'), ref);
    else
      assert.ok(existsSync(join(root, dirname(f), ref.split(/[?#]/)[0])), f + ' → ' + ref);
  }
}
for (const f of ['app.js', ...files.filter((f) => f.endsWith('.js'))])
  new Script(await string(f), { filename: f });
for (let i = 1; i <= 6; i++) {
  for (const depth of ['far', 'mid', 'near'])
    assert.ok(available.has('assets/scenes/' + i + '-' + depth + '.png'));
  for (const suffix of ['', '-thumb'])
    assert.ok(available.has('assets/murals/' + i + suffix + '.webp'));
}
console.log(
  'PASS static · ' +
    images.length +
    ' images, ' +
    oggs.length +
    ' Opus originals and byte-identical file adapters, 51 rooms, references and scripts',
);
if (process.argv.includes('--static')) process.exit(0);

const local = join(
  homedir(),
  '.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright/index.mjs',
);
let playwright;
for (const spec of [process.env.PLAYWRIGHT_MODULE, 'playwright', local].filter(
  Boolean,
)) {
  try {
    playwright = await import(spec);
    break;
  } catch (error) {
    if (process.env.PLAYWRIGHT_MODULE === spec) throw error;
  }
}
assert.ok(
  playwright,
  'Set PLAYWRIGHT_MODULE to the Playwright entry, or use --static.',
);
const temp = await mkdtemp(join(sourceRoot, '.showcase-test-'));
const previousTmp = process.env.TMPDIR;
process.env.TMPDIR = temp;
const prefix = 'https://showcase.test/festival/subfolder/';
const types = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css',
  '.png': 'image/png',
  '.webp': 'image/webp',
  '.ogg': 'audio/ogg',
  '.mp4': 'video/mp4',
  '.gif': 'image/gif',
  '.jpg': 'image/jpeg',
  '.pdf': 'application/pdf',
};
let browser;
try {
  browser = await playwright.chromium.launch({
    executablePath: process.env.CHROMIUM_EXECUTABLE || undefined,
    args:
      process.env.CODEX_SANDBOX === 'seatbelt' ||
      process.env.CHROMIUM_SINGLE_PROCESS
        ? ['--single-process', '--in-process-gpu', '--disable-gpu']
        : [],
  });
  // Keep one context. Some single-process Chromium builds cannot reopen a closed context.
  const ctx = await browser.newContext({
    viewport: { width: 1440, height: 900 },
  });
  await ctx.grantPermissions(['clipboard-read', 'clipboard-write'], {
    origin: 'https://showcase.test',
  });
  const page = await ctx.newPage();
  page.setDefaultTimeout(8000);
  const errors = [];
  page.on('pageerror', (err) => errors.push(String(err)));
  page.on('console', (msg) => {
    if (msg.type() === 'error') errors.push(msg.text());
  });
  page.on('requestfailed', (r) =>
    errors.push(r.failure()?.errorText + ' ' + r.url()),
  );
  page.on('response', (r) => {
    if (r.status() >= 400) errors.push(r.status() + ' ' + r.url());
  });
  const resources = new Set();
  page.on('request', (r) => resources.add(r.url()));
  await page.route(/^https?:/, async (route) => {
    if (!route.request().url().startsWith(prefix)) {
      errors.push('Outside standalone deployment: ' + route.request().url());
      return route.abort();
    }
    const rel = decodeURIComponent(
      route.request().url().slice(prefix.length).split('?')[0],
    );
    assert.ok(resolve(root, rel).startsWith(root + '/'));
    try {
      await route.fulfill({
        body: await read(rel),
        contentType: types[extname(rel)],
      });
    } catch {
      await route.fulfill({ status: 404, body: 'File missing' });
    }
  });
  // Observe real browser playback and draw calls without replacing media or rendering.
  await page.addInitScript(() => {
    window.samples = [];
    window.frames = {};
    window.positions = {};
    const start = AudioBufferSourceNode.prototype.start;
    AudioBufferSourceNode.prototype.start = function (...args) {
      window.samples.push({ source: this, duration: this.buffer?.duration });
      return start.apply(this, args);
    };
    const draw = CanvasRenderingContext2D.prototype.drawImage;
    CanvasRenderingContext2D.prototype.drawImage = function (img, ...args) {
      if (['actor', 'mirrorCanvas'].includes(this.canvas.id) && img.src) {
        const key = this.canvas.id + '/' + img.src.split('/').at(-1);
        (window.frames[key] ??= new Set()).add(args.slice(0, 2).join(','));
        window.positions[key] = args.slice(-2);
      }
      return draw.call(this, img, ...args);
    };
  });
  async function layout() {
    const bounds = await page.evaluate(() => ({
      viewport: innerWidth,
      doc: document.documentElement.scrollWidth,
      body: document.body.scrollWidth,
      sections: [...document.querySelectorAll('main>section')].map(
        (e) => e.getBoundingClientRect().right,
      ),
    }));
    assert.ok(
      bounds.doc <= bounds.viewport && bounds.body <= bounds.viewport,
      JSON.stringify(bounds),
    );
    assert.ok(bounds.sections.every((r) => r <= bounds.viewport + 1));
  }
  const button = (host, i) => page.locator('#' + host + ' button').nth(i);
  async function clickEffect(selector) {
    const count = await page.evaluate(() => samples.length);
    await selector.click();
    await page.waitForFunction((n) => samples.length > n, count);
  }
  for (const mode of ['file', 'subpath']) {
    const base = mode === 'file' ? pathToFileURL(root + '/').href : prefix;
    const viewportSizes = [
      [1440, 900],
      [390, 844],
    ];
    for (const [width, height] of viewportSizes) {
      await page.setViewportSize({ width, height });
      resources.clear();
      await page.goto(base + 'index.html');
      assert.equal(await page.locator('html').getAttribute('lang'), 'en');
      assert.equal(await page.locator('.comparison').isVisible(), false);
      assert.equal(await page.evaluate(() => samples.length), 0);
      assert.ok(
        ![...resources].some(
          (p) => p.endsWith('.mp4') || p.endsWith('.ogg') || p.includes('/local-audio/'),
        ),
        'Video/audio before user gesture',
      );
      assert.equal(await page.locator('#language option').count(), 8);
      for (const [id, entry] of Object.entries(catalog)) {
        await page.selectOption('#language', id);
        assert.equal(await page.locator('html').getAttribute('lang'), id.replace('_', '-'));
        assert.equal(await page.title(), entry.title);
        assert.equal(await page.locator('h1').innerText(), entry.title);
        assert.equal(await page.locator('#heroHook').innerText(), entry.trailer_hooks[0]);
        assert.equal(await page.locator('#heroLead').innerText(), entry.itch_tagline);
        assert.equal(await page.locator('#pressIntro').innerText(), entry.short_description);
        assert.deepEqual(await page.locator('#features li').allTextContents(), entry.key_features);
        for (const [i, expected] of [entry.trailer_hooks[0], entry.short_description,
          entry.key_features.join('\n'), entry.title].entries()) {
          await button('copyTabs', i).click();
          assert.equal(await page.locator('#copyText').textContent(), expected);
          await page.waitForFunction(() => document.querySelector('#copyStatus').textContent !== '');
          if (mode === 'subpath') assert.equal(await page.evaluate(() => navigator.clipboard.readText()), expected);
        }
        await layout();
      }
      await page.locator('#zh').click();
      assert.equal(await page.inputValue('#language'), 'zh_CN');
      assert.equal(await page.locator('#field h2').innerText(), '借来的形态');
      await page.selectOption('#language', 'en');
      const video = page.locator('#trailer');
      assert.deepEqual(await video.evaluate((v) => [v.readyState, v.paused]), [0, true]);
      assert.equal([...resources].filter((url) => url.endsWith('.mp4')).length, 0);
      assert.ok(await video.evaluate((v) => v.controls && v.playsInline && v.preload === 'none'));
      await video.evaluate(async (v) => { await v.play(); });
      await page.waitForFunction(() => document.querySelector('#trailer').currentTime > 0.05);
      assert.deepEqual(await video.evaluate((v) => {
        v.pause();
        return [v.videoWidth, v.videoHeight, Math.round(v.duration)];
      }), [1280, 720, 60]);
      const cards = page.locator('#gifs .clip-card');
      assert.equal(await cards.count(), 6);
      for (const [i, path] of clips.entries()) {
        const card = cards.nth(i);
        if (i >= 4) {
          assert.equal(await card.locator('img').count(), 0);
          await card.locator('summary').click();
        }
        const img = card.locator('img');
        await img.scrollIntoViewIfNeeded();
        assert.deepEqual(await img.evaluate(async (el) => {
          await el.decode(); return [el.naturalWidth, el.naturalHeight, el.getAttribute('src')];
        }), [640, 360, path]);
        if (i >= 4) await card.locator('summary').click();
      }
      assert.equal(await page.locator('#shots button').count(), 10);
      for (const variant of ['with_hud', 'clean_no_hud']) {
        await page.locator('#screens .hud-input').setChecked(variant === 'with_hud');
        await page.waitForFunction(() => document.querySelectorAll('#shots button.covered').length === 2);
        await button('shots', 0).click();
        for (const [i, file] of shotFiles.entries()) {
          if (i >= 8) {
            assert.equal(await page.locator('#fullShot').isVisible(), false);
            await page.locator('#unlockShot').click();
          }
          const img = page.locator('#fullShot');
          assert.deepEqual(await img.evaluate(async (el) => {
            await el.decode(); return [el.naturalWidth, el.naturalHeight, el.getAttribute('src')];
          }), [1920, 1080, 'assets/screenshots/' + variant + '/' + file]);
          await page.keyboard.press('ArrowRight');
        }
        await page.locator('#shotLight .hud-input').click();
        assert.equal(await page.locator('#screens .hud-input').isChecked(), variant !== 'with_hud');
        await layout();
        await page.keyboard.press('Escape');
        await page.locator('#shotLight').waitFor({ state: 'hidden' });
      }
      await button('shots', 9).click();
      assert.equal(await page.locator('#fullShot').isVisible(), true);
      await page.locator('#closeShot').click();
      for (let i = 0; i < 6; i++) {
        await button('acts', i).click();
        await page.waitForFunction(
          (n) =>
            [...document.querySelectorAll('#world img')].every(
              (el) =>
                el.getAttribute('src').includes('/' + n + '-') &&
                el.complete &&
                el.naturalWidth === 320,
            ),
          i + 1,
        );
        assert.equal(
          await button('acts', i).getAttribute('aria-pressed'),
          'true',
        );
      }
      await page.locator('.hero').hover({ position: { x: 40, y: 50 } });
      assert.equal(
        await page
          .locator('#world img')
          .evaluateAll(
            (nodes) => new Set(nodes.map((e) => e.style.transform)).size,
          ),
        3,
      );
      const names = [
        'hippo_base_sheet',
        'hippo_puffer_sheet',
        'shrimp_claw_vfx_sheet',
        'octopus_hat_cling_sheet',
      ];
      for (let i = 0; i < 4; i++) {
        await button('forms', i).click();
        await page.locator('#actor').scrollIntoViewIfNeeded();
        await page.waitForFunction(
          (name) => window.frames['actor/' + name + '.png']?.size >= 2,
          names[i],
        );
        await clickEffect(page.locator('#formSound'));
        await clickEffect(button('materials', i));
        assert.equal(
          await page.locator('#recoil').getAttribute('class'),
          i % 2 === 0 ? 'yes' : 'no',
        );
        assert.equal(
          await page.locator('#grip').getAttribute('class'),
          i < 2 ? 'yes' : 'no',
        );
      }
      await page.locator('#reveal').click();
      const range = page.locator('#curtain');
      await range.scrollIntoViewIfNeeded();
      await page.waitForFunction(
        () =>
          Object.keys(frames).filter(
            (k) => k.startsWith('mirrorCanvas/') && k.includes('spirit'),
          ).length === 3 &&
          Object.hasOwn(positions, 'mirrorCanvas/abyss_eye_pupil.png') &&
          Object.hasOwn(
            positions,
            'mirrorCanvas/whale_ghost_body_segments.png',
          ),
      );
      const box = await range.boundingBox();
      await page.mouse.move(box.x + box.width * 0.5, box.y + box.height * 0.5);
      await page.mouse.down();
      await page.mouse.move(
        box.x + box.width * 0.17,
        box.y + box.height * 0.45,
        { steps: 7 },
      );
      await page.mouse.up();
      assert.ok(+(await range.inputValue()) < 30);
      const eye = await page.evaluate(
        () => positions['mirrorCanvas/abyss_eye_pupil.png'][0],
      );
      await page.mouse.move(
        box.x + box.width * 0.91,
        box.y + box.height * 0.55,
      );
      await page.waitForFunction(
        (old) => positions['mirrorCanvas/abyss_eye_pupil.png'][0] !== old,
        eye,
      );
      if (width === 390) {
        const touch = await ctx.newCDPSession(page);
        await touch.send('Emulation.setTouchEmulationEnabled', {
          enabled: true,
        });
        const finger = (fraction) => [
          { x: box.x + box.width * fraction, y: box.y + box.height * 0.52 },
        ];
        await touch.send('Input.dispatchTouchEvent', {
          type: 'touchStart',
          touchPoints: finger(0.2),
        });
        for (const step of [0.35, 0.5, 0.7, 0.85])
          await touch.send('Input.dispatchTouchEvent', {
            type: 'touchMove',
            touchPoints: finger(step),
          });
        await touch.send('Input.dispatchTouchEvent', {
          type: 'touchEnd',
          touchPoints: [],
        });
        await touch.send('Emulation.setTouchEmulationEnabled', {
          enabled: false,
        });
        await touch.detach();
        assert.ok(Number(await range.inputValue()) > 70, 'Touch curtain');
      }
      const before = await range.inputValue();
      await range.focus();
      await page.keyboard.press('ArrowRight');
      assert.equal(+(await range.inputValue()), +before + 1);
      await layout();
      await page.locator('#shield').click();
      assert.equal(await range.isVisible(), false);
      await button('murals', 0).click();
      for (let i = 0; i < 6; i++) {
        await page.waitForFunction((n) => {
          const img = document.querySelector('#fullMural');
          return (
            img.complete &&
            img.naturalWidth === 1280 &&
            img.src.endsWith('/' + n + '.webp')
          );
        }, i + 1);
        await layout();
        await page.keyboard.press('ArrowRight');
      }
      await page.keyboard.press('Escape');
      assert.equal(await page.locator('#lightbox').isVisible(), false);
    }
    await page.setViewportSize({ width: 1440, height: 900 });
    for (let i = 0; i < 7; i++) {
      await clickEffect(button('tracks', i));
      assert.equal(await page.evaluate(() => samples.at(-1).source.loop), true);
      assert.ok(
        Math.abs(
          (await page.evaluate(() => samples.at(-1).duration)) -
            [30, 30, 28.8, 30, 32, 36, 94.737][i],
        ) < 0.03,
      );
    }
    await page.locator('#loop').click();
    assert.equal(await page.evaluate(() => samples.at(-1).source.loop), false);
    await page.locator('#playTrack').click();
    assert.match(await page.locator('#playTrack').innerText(), /Play track/);
    for (let i = 0; i < 6; i++) await clickEffect(button('sfx', i));
    // Decode every shipped image and audio, including download-only artwork and demo-only SFX.
    const decoded = await page.evaluate(
      async ({ images, oggs }) => {
        await Promise.all(
          images.map(async (path) => {
            const i = new Image();
            i.src = path;
            await i.decode();
            if (!i.naturalWidth) throw Error(path);
          }),
        );
        const c = new OfflineAudioContext(1, 1, 48000);
        for (const path of oggs) {
          const id = path.split('/').at(-1).slice(0, -4);
          const b = await c.decodeAudioData(await readOpus(id));
          if (!b.length) throw Error(id);
        }
        return [images.length, oggs.length];
      },
      { images, oggs },
    );
    const downloads = await page
      .locator('#downloads a')
      .evaluateAll((nodes) =>
        nodes.map((a) => [a.download, a.getAttribute('href')]),
      );
    assert.equal(downloads.length, 5);
    for (const [name, path] of downloads) {
      assert.equal(path, 'assets/press/' + name);
      assert.ok(available.has(path));
    }
    {
      for (let i = 0; i < 6; i++) {
        await button('copyTabs', i).click();
        await page.waitForFunction(
          () => document.querySelector('#copyStatus').textContent === 'Copied',
        );
        const value = await page.locator('#copyText').innerText();
        if (mode === 'subpath')
          assert.equal(
            await page.evaluate(() => navigator.clipboard.readText()),
            value,
          );
        if (i >= 4) assert.equal(value.split(/\s+/).length, i === 4 ? 30 : 100);
      }
      for (const [i, [name, path]] of downloads.entries()) {
        const wait = page.waitForEvent('download');
        await page.locator('#downloads a').nth(i).click();
        const result = await wait;
        assert.equal(result.suggestedFilename(), name);
        assert.deepEqual(await readFile(await result.path()), await read(path));
      }
    }
    await page.locator('a[href="assets/press/ost-booklet.html"]').click();
    assert.equal(await page.locator('.booklet h3').count(), 7);
    await layout();
    await page.locator('.booklet a').first().click();
    assert.equal(new URL(page.url()).hash, '#sound');
    await page.locator('.demo').first().click();
    await page.waitForSelector('[data-ready=true]');
    assert.equal(
      await page.evaluate(() => campaignData.project.rooms.length),
      51,
    );
    await page.locator('.rq-cover [data-action=start]').click();
    await page.waitForSelector('.requiem[data-screen=game]');
    assert.match(await page.locator('.rq-location').innerText(), /Mouth/);
    await page.keyboard.press('Escape');
    await page.locator('.rq-overlay [data-action=editor]').click();
    await page.waitForSelector('#press');
    console.log(
      'PASS ' +
        mode +
        ' · 1440×900 and 390×844, 8 locales + copied store text, 60s trailer playback, 6 GIFs, 20 HD screenshots, 7 tracks, 6 scenes, sprites/materials, drag + keyboard curtain, gallery, jukebox, ' +
        decoded.join('/') +
        ' media decoded, 51-room demo launched',
    );
    resources.clear();
  }
  await page.goto(prefix + 'index.html?workshop=repo');
  assert.equal(
    await page.locator('.demo').first().getAttribute('href'),
    '../鲸体关卡工坊/index.html',
  );
  assert.deepEqual(errors, []);
  console.log(
    'PASS no page or console errors, failed requests, 404s or horizontal overflow',
  );
} finally {
  await browser?.close();
  if (previousTmp === undefined) delete process.env.TMPDIR;
  else process.env.TMPDIR = previousTmp;
  await rm(temp, { recursive: true, force: true });
}
