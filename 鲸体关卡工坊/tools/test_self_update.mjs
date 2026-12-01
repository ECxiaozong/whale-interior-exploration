import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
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

async function startTempServer(rootDir, port) {
  const proc = spawn('python3', [SERVER_SCRIPT, rootDir, String(port)], { stdio: 'ignore' });
  const base = `http://127.0.0.1:${port}`;
  for (let i = 0; i < 40; i++) {
    try {
      const res = await fetch(`${base}/__whaleforge_health`);
      if (res.ok) return { proc, base };
    } catch {
      // wait for startup
    }
    await new Promise((r) => setTimeout(r, 80));
  }
  proc.kill();
  throw new Error('local_server.py 启动超时');
}

test('前端热更新路径白名单精确拦截非程序文件与路径穿越', () => {
  assert.equal(isUpdatableAppPath('index.html'), true);
  assert.equal(isUpdatableAppPath('styles.css'), true);
  assert.equal(isUpdatableAppPath('manifest.json'), true);
  assert.equal(isUpdatableAppPath('js/play.js'), true);
  assert.equal(isUpdatableAppPath('js/physics.json'), true);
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
  const { proc, base } = await startTempServer(dir, port);
  t.after(() => {
    proc.kill();
    rmSync(dir, { recursive: true, force: true });
  });

  // 1. 绿色版健康检查：selfUpdate=true, isGitRepo=false
  const health = await (await fetch(`${base}/__whaleforge_health`)).json();
  assert.equal(health.ok, true);
  assert.equal(health.selfUpdate, true);
  assert.equal(health.isGitRepo, false);
  assert.equal(health.versionInfo.commitSha, 'aaaa111');

  // 2. 拦截越界与非白名单写入
  for (const badPath of ['../outside.js', 'tools/local_server.py', 'samples/user.json']) {
    const res = await fetch(`${base}/__whaleforge_apply_update`, {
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
  const newJs = 'export const HOT = 42;\n';
  const mockFetch = async (url, opts) => {
    const s = String(url);
    if (s.startsWith('/__whaleforge_')) return fetch(`${base}${s}`, opts);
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
            { type: 'blob', path: '鲸体关卡工坊/js/hot.js', sha: 'blob_js' },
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
    throw new Error(`Unexpected URL: ${s}`);
  };

  const check = await checkRemoteAppUpdate(config, health.versionInfo, mockFetch);
  assert.equal(check.hasUpdate, true);
  assert.equal(check.shortSha, 'bbbb222');

  const applied = await downloadAndApplyAppUpdate(config, check.latestSha, { fetchImpl: mockFetch });
  assert.equal(applied.ok, true);
  assert.equal(applied.updatedCount, 2);
  assert.equal(await (await fetch(`${base}/index.html`)).text(), newHtml);
  assert.equal(await (await fetch(`${base}/js/hot.js`)).text(), newJs);
  assert.equal(JSON.parse(readFileSync(join(dir, 'version.json'), 'utf8')).commitSha, 'bbbb222333444');

  // 4. 若目录位于 Git 开发库中，禁止热覆盖
  mkdirSync(join(dir, '.git'));
  const gitHealth = await (await fetch(`${base}/__whaleforge_health`)).json();
  assert.equal(gitHealth.isGitRepo, true);
  assert.equal(gitHealth.selfUpdate, false);
  const blocked = await fetch(`${base}/__whaleforge_apply_update`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      files: [{ path: 'index.html', base64: Buffer.from('x').toString('base64') }],
      commitSha: 'cccc333',
    }),
  });
  assert.equal(blocked.status, 403);
});
