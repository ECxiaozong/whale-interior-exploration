import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import {
  checkRemoteAppUpdate,
  downloadAndApplyAppUpdate,
  isUpdatableAppPath,
} from '../js/updater.js';

const SERVER_SCRIPT = fileURLToPath(new URL('./local_server.py', import.meta.url));

// Sandboxed CI can deny listen(2). Feed complete HTTP/1.0 requests to
// the same handler over stdio in that case, including its real filesystem I/O.
function stdioRequest(rootDir, path, options = {}) {
  const body = Buffer.from(options.body ?? '');
  const request = Buffer.from([
    (options.method ?? 'GET') + ' ' + path + ' HTTP/1.0',
    'Host: localhost', 'Content-Type: application/json', 'Content-Length: ' + body.length,
    '', '',
  ].join('\r\n'));
  const script = `
import sys
from pathlib import Path
sys.path.insert(0, str(Path(sys.argv[1]).parent))
from local_server import WhaleForgeHandler
class Handler(WhaleForgeHandler):
    def setup(self):
        self.rfile = sys.stdin.buffer
        self.wfile = sys.stdout.buffer
    def finish(self):
        self.wfile.flush()
Handler(None, ('127.0.0.1', 0), None, directory=sys.argv[2])
`;
  const child = spawnSync('python3', ['-B', '-c', script, SERVER_SCRIPT, rootDir], {
    input: Buffer.concat([request,body]), maxBuffer: 4 * 1024 * 1024,
  });
  assert.equal(child.status, 0, child.stderr.toString());
  const end = child.stdout.indexOf('\r\n\r\n');
  const header = child.stdout.subarray(0,end).toString();
  const status = Number(header.split(' ')[1]);
  return new Response(child.stdout.subarray(end+4), {status});
}

async function startTempServer(rootDir, port, t) {
  const proc = spawn('python3', [SERVER_SCRIPT, rootDir, String(port)], { stdio: ['ignore','ignore','pipe'] });
  t.after(()=>proc.kill());
  let error='';
  proc.stderr.on('data', chunk=>{ error+=chunk; });
  const base = `http://127.0.0.1:${port}`;
  for (let i = 0; i < 40; i++) {
    if (proc.exitCode !== null) {
      if (/PermissionError:.*(?:Operation not permitted|Permission denied)/.test(error)) {
        t.diagnostic('TCP listen denied; checking real HTTP handler over stdio');
        return (path, options) => stdioRequest(rootDir, path, options);
      }
      throw Error(error || 'local server exited');
    }
    try {
      const res = await fetch(`${base}/__whaleforge_health`);
      if (res.ok) return (path, options) => fetch(base + path, options);
    } catch {}
    await new Promise((r) => setTimeout(r, 80));
  }
  throw new Error('local_server.py 启动超时');
}
test('前端热更新路径白名单精确拦截非程序文件与路径穿越', () => {
  assert.equal(isUpdatableAppPath('index.html'), true);
  assert.equal(isUpdatableAppPath('styles.css'), true);
  assert.equal(isUpdatableAppPath('manifest.json'), true);
  assert.equal(isUpdatableAppPath('js/play.js'), true);
  assert.equal(isUpdatableAppPath('js/physics.json'), true);
  for (const path of ['js/audio-pack.js', 'js/gamepad.js', 'js/workshop-copy.json',
    'assets/requiem/i18n_8lang.json', 'assets/requiem/audio/07_morning_shore_epilogue.ogg'])
    assert.ok(isUpdatableAppPath(path), path);
  for (const folder of ['pixel', 'audio']) {
    const prefix = 'assets/requiem/' + folder + '/';
    for (const name of readdirSync(new URL('../' + prefix, import.meta.url)))
      assert.ok(isUpdatableAppPath(prefix + name), prefix + name);
  }
  for (const bad of [
    'assets/requiem/audio/escape.js',
    'assets/requiem/audio/../file.ogg',
    'assets/sprites/user.png',
  ])
    assert.equal(isUpdatableAppPath(bad), false);
  assert.equal(isUpdatableAppPath('../evil.js'), false);
  assert.equal(isUpdatableAppPath('tools/local_server.py'), false);
  assert.equal(isUpdatableAppPath('samples/whale-starter.whaleforge.json'), false);
  assert.equal(isUpdatableAppPath('/etc/passwd'), false);
  assert.equal(isUpdatableAppPath('js\\play.js'), false);
});

test('local_server.py 绿色版热更新端到端：白名单校验 + 原子写入 + Git开发库防误覆盖', async (t) => {
  const dir = mkdtempSync(join(tmpdir(), 'wf-green-'));
  mkdirSync(join(dir, 'js'));
  writeFileSync(join(dir, 'index.html'), '<h1>old</h1>');
  writeFileSync(join(dir, 'version.json'), JSON.stringify({ version: '1.1.0', commitSha: 'aaaa111' }));
  const port = 4310 + Math.floor(Math.random() * 400);
  const local = await startTempServer(dir, port, t);
  t.after(() => {
    rmSync(dir, { recursive: true, force: true });
  });

  // 1. 绿色版健康检查：selfUpdate=true, isGitRepo=false
  const health = await (await local('/__whaleforge_health')).json();
  assert.equal(health.ok, true);
  assert.equal(health.selfUpdate, true);
  assert.equal(health.isGitRepo, false);
  assert.equal(health.versionInfo.commitSha, 'aaaa111');

  // 2. 拦截越界与非白名单写入
  for (const badPath of [
    '../outside.js',
    'tools/local_server.py',
    'samples/user.json',
    'assets/requiem/audio/test.js',
    'assets/requiem/pixel/test.json',
  ]) {
    const res = await local('/__whaleforge_apply_update', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        files: [{ path: badPath, base64: Buffer.from('bad').toString('base64') }],
        commitSha: 'bbbb222',
      }),
    });
    assert.equal(res.status, 403, `应拦截 ${badPath}`);
  }

  // 3. 串联前端 checkRemoteAppUpdate + downloadAndApplyAppUpdate 完整热更新
  const config = {
    owner: 'ECxiaozong',
    repo: 'whale-interior-exploration',
    branch: 'main',
    basePath: '鲸体关卡工坊',
    token: 'ghp_test_token',
  };
  const newHtml = '<h1>v2-hot-updated</h1>';
  const newJs = readFileSync(new URL('../js/gamepad.js', import.meta.url), 'utf8');
  const mockFetch = async (url, opts) => {
    const s = String(url);
    if (s.startsWith('/__whaleforge_')) return local(s, opts);
    if (s.includes('/commits?')) {
      return {
        ok: true,
        json: async () => [
          { sha: 'bbbb222333444', commit: { message: 'feat: hot update test\ndetails', committer: { date: '2026-12-02T00:00:00Z' } } },
        ],
      };
    }
    if (s.includes('/git/trees/')) {
      return {
        ok: true,
        json: async () => ({
          tree: [
            { type: 'blob', path: '鲸体关卡工坊/index.html', sha: 'blob_html' },
            { type: 'blob', path: '鲸体关卡工坊/js/gamepad.js', sha: 'blob_js' },
            {
              type: 'blob',
              path: '鲸体关卡工坊/assets/requiem/audio/07_morning_shore_epilogue.ogg',
              sha: 'blob_ogg',
            },
            {
              type: 'blob',
              path: '鲸体关卡工坊/assets/requiem/pixel/pixel_manifest.json',
              sha: 'blob_manifest',
            },
            {
              type: 'blob',
              path: '鲸体关卡工坊/assets/requiem/pixel/hippo_base_sheet.png',
              sha: 'blob_png',
            },
            { type: 'blob', path: '鲸体关卡工坊/assets/requiem/i18n_8lang.json', sha: 'blob_i18n' },
            { type: 'blob', path: '鲸体关卡工坊/tools/local_server.py', sha: 'blob_ignored' },
            { type: 'blob', path: '鲸体关卡工坊/samples/whale.json', sha: 'blob_ignored2' },
          ],
        }),
      };
    }
    if (s.endsWith('/git/blobs/blob_html')) {
      return { ok: true, json: async () => ({ content: Buffer.from(newHtml).toString('base64') }) };
    }
    if (s.endsWith('/git/blobs/blob_js')) {
      return { ok: true, json: async () => ({ content: Buffer.from(newJs).toString('base64') }) };
    }
    const fixture = {
      blob_i18n: 'i18n_8lang.json',
      blob_ogg: 'audio/07_morning_shore_epilogue.ogg',
      blob_png: 'pixel/hippo_base_sheet.png',
      blob_manifest: 'pixel/pixel_manifest.json',
    }[s.split('/').pop()];
    if (fixture)
      return {
        ok: true,
        json: async () => ({
          content: readFileSync(new URL('../assets/requiem/' + fixture, import.meta.url)).toString(
            'base64',
          ),
        }),
      };
    throw new Error(`Unexpected URL: ${s}`);
  };

  const check = await checkRemoteAppUpdate(config, health.versionInfo, mockFetch);
  assert.equal(check.hasUpdate, true);
  assert.equal(check.shortSha, 'bbbb222');

  const applied = await downloadAndApplyAppUpdate(config, check.latestSha, { fetchImpl: mockFetch });
  assert.equal(applied.ok, true);
  assert.equal(applied.updatedCount, 6);
  assert.equal(await (await local('/index.html')).text(), newHtml);
  assert.equal(await (await local('/js/gamepad.js')).text(), newJs);
  assert.equal(JSON.parse(readFileSync(join(dir, 'version.json'), 'utf8')).commitSha, 'bbbb222333444');

  for (const file of [
    'audio/07_morning_shore_epilogue.ogg',
    'i18n_8lang.json',
    'pixel/hippo_base_sheet.png',
    'pixel/pixel_manifest.json',
  ]) {
    const path = 'assets/requiem/' + file;
    assert.deepEqual(
      Buffer.from(await (await local('/' + path)).arrayBuffer()),
      readFileSync(new URL('../' + path, import.meta.url)),
    );
  }

  // 4. 若目录位于 Git 开发库中，禁止热覆盖
  mkdirSync(join(dir, '.git'));
  const gitHealth = await (await local('/__whaleforge_health')).json();
  assert.equal(gitHealth.isGitRepo, true);
  assert.equal(gitHealth.selfUpdate, false);
  const blocked = await local('/__whaleforge_apply_update', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      files: [{ path: 'index.html', base64: Buffer.from('x').toString('base64') }],
      commitSha: 'cccc333',
    }),
  });
  assert.equal(blocked.status, 403);
});
