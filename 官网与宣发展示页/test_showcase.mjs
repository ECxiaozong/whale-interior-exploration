// Run with node test_showcase.mjs. --static only needs Node's standard library.
import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { readFile, readdir, mkdtemp, rm } from 'node:fs/promises';
import { homedir } from 'node:os';
import { join, dirname, resolve, extname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { runInNewContext, Script } from 'node:vm';

const root = dirname(fileURLToPath(import.meta.url));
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
const images = files.filter((f) => /\.(png|webp)$/.test(f));
const oggs = files.filter((f) => f.endsWith('.ogg'));
const music = oggs.filter((f) => /\/0[1-6]_/.test(f)).sort();
const available = new Set(files);
assert.equal(music.length, 6);
assert.equal(oggs.length, 38);
for (const f of images) {
  const bytes = await read(f);
  assert.ok(
    f.endsWith('.png')
      ? bytes.subarray(1, 4).toString() === 'PNG'
      : bytes.subarray(8, 12).toString() === 'WEBP',
    f,
  );
}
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
for (const f of ['index.html', 'play.html', 'styles.css', 'play.css']) {
  const text = await string(f);
  const refs = f.endsWith('.html')
    ? [...text.matchAll(/(?:src|href)="([^"]+)"/g)].map((m) => m[1])
    : [...text.matchAll(/url\(['"]?([^)'"]+)['"]?\)/g)].map((m) => m[1]);
  for (const ref of refs) {
    if (ref.startsWith('#'))
      assert.ok(siteHTML.includes('id="' + ref.slice(1) + '"'), ref);
    else
      assert.ok(existsSync(join(root, ref.split(/[?#]/)[0])), f + ' → ' + ref);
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
const temp = await mkdtemp(join(root, '.showcase-test-'));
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
    await page.goto(base + 'index.html');
    assert.equal(await page.locator('html').getAttribute('lang'), 'en');
    assert.equal(await page.locator('.comparison').isVisible(), false);
    assert.equal(await page.evaluate(() => samples.length), 0);
    assert.ok(
      ![...resources].some(
        (p) => p.endsWith('.ogg') || p.includes('/local-audio/'),
      ),
      'Audio before user gesture',
    );
    const viewportSizes = [
      [1440, 900],
      [390, 844],
    ];
    for (const [width, height] of viewportSizes) {
      await page.setViewportSize({ width, height });
      for (const [id, lang] of [
        ['zh', 'zh-CN'],
        ['en', 'en'],
      ]) {
        await page.locator('#' + id).click();
        assert.equal(await page.locator('html').getAttribute('lang'), lang);
        assert.equal(
          await page.locator('#field h2').innerText(),
          id === 'en' ? 'Borrowed forms' : '借来的形态',
        );
        await layout();
      }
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
    for (let i = 0; i < 6; i++) {
      await clickEffect(button('tracks', i));
      assert.equal(await page.evaluate(() => samples.at(-1).source.loop), true);
      assert.ok(
        Math.abs(
          (await page.evaluate(() => samples.at(-1).duration)) -
            [30, 30, 28.8, 30, 32, 36][i],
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
      for (let i = 0; i < 3; i++) {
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
        if (i) assert.equal(value.split(/\s+/).length, i === 1 ? 30 : 100);
      }
      for (const [i, [name, path]] of downloads.entries()) {
        const wait = page.waitForEvent('download');
        await page.locator('#downloads a').nth(i).click();
        const result = await wait;
        assert.equal(result.suggestedFilename(), name);
        assert.deepEqual(await readFile(await result.path()), await read(path));
      }
    }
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
        ' · 1440×900 and 390×844, EN/中文, 6 scenes, sprites/materials, drag + keyboard curtain, gallery, jukebox, ' +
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
