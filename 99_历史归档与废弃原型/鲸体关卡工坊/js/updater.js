const API_ROOT = 'https://api.github.com';
const UPDATABLE_ROOT_FILES = new Set(['index.html', 'styles.css', 'manifest.json']);
const UPDATABLE_JS_EXTS = ['.js', '.mjs', '.json'];

export function isUpdatableAppPath(relPath) {
  if (typeof relPath !== 'string' || !relPath || relPath.includes('\\') || relPath.startsWith('/')) {
    return false;
  }
  if (relPath.split('/').some((seg) => seg === '' || seg === '.' || seg === '..')) return false;
  if (relPath === 'assets/requiem/i18n_8lang.json' || UPDATABLE_ROOT_FILES.has(relPath)) return true;
  if (
    /^assets\/requiem\/pixel\/(?:[a-z0-9_]+\.png|pixel_manifest\.json)$/.test(relPath) ||
    /^assets\/requiem\/audio\/[a-z0-9_]+\.ogg$/.test(relPath)
  )
    return true;
  if (relPath.startsWith('js/')) {
    return UPDATABLE_JS_EXTS.some((ext) => relPath.toLowerCase().endsWith(ext));
  }
  return false;
}

function ghHeaders(token) {
  return {
    Accept: 'application/vnd.github+json',
    Authorization: `Bearer ${token}`,
    'X-GitHub-Api-Version': '2022-11-28',
  };
}

function normalizeBasePath(basePath) {
  return String(basePath ?? '鲸体关卡工坊').replace(/^\/+|\/+$/g, '');
}

async function ghJson(url, token, fetchImpl) {
  const res = await fetchImpl(url, { headers: ghHeaders(token), cache: 'no-store' });
  if (!res.ok) {
    let msg = `GitHub 请求失败（HTTP ${res.status}）`;
    try {
      const err = await res.json();
      if (err?.message) msg = `${msg}：${err.message}`;
    } catch {
      // ignore json parse failure
    }
    const error = new Error(msg);
    error.status = res.status;
    throw error;
  }
  return res.json();
}

export async function probeLocalUpdater(fetchImpl = fetch) {
  try {
    const res = await fetchImpl('/__whaleforge_health', { cache: 'no-store' });
    if (!res.ok) return { supported: false, isGitRepo: false, versionInfo: { version: '1.1.0', commitSha: '' } };
    const data = await res.json();
    return {
      supported: Boolean(data?.selfUpdate),
      isGitRepo: Boolean(data?.isGitRepo),
      versionInfo: data?.versionInfo ?? { version: '1.1.0', commitSha: '' },
    };
  } catch {
    return { supported: false, isGitRepo: false, versionInfo: { version: '1.1.0', commitSha: '' } };
  }
}

export async function checkRemoteAppUpdate(config, localVersionInfo, fetchImpl = fetch) {
  const { owner, repo, branch, token } = config;
  const basePath = normalizeBasePath(config.basePath);
  const query = new URLSearchParams({ sha: branch || 'main', path: basePath, per_page: '1' });
  const url = `${API_ROOT}/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/commits?${query}`;
  const commits = await ghJson(url, token, fetchImpl);
  if (!Array.isArray(commits) || !commits.length) {
    return { hasUpdate: false, latestSha: '', shortSha: '', localSha: localVersionInfo?.commitSha ?? '', message: '' };
  }
  const latest = commits[0];
  const latestSha = String(latest.sha || '');
  const localSha = String(localVersionInfo?.commitSha || '');
  const firstLine = String(latest.commit?.message || '').split('\n')[0];
  return {
    hasUpdate: Boolean(latestSha && latestSha !== localSha),
    latestSha,
    shortSha: latestSha.slice(0, 7),
    localSha,
    localShortSha: localSha ? localSha.slice(0, 7) : '初版',
    message: firstLine,
    date: latest.commit?.committer?.date || latest.commit?.author?.date || '',
  };
}

export async function downloadAndApplyAppUpdate(
  config,
  latestSha,
  { fetchImpl = fetch, onProgress, version = '1.1.0' } = {},
) {
  const { owner, repo, token } = config;
  const basePath = normalizeBasePath(config.basePath);
  const prefix = basePath ? `${basePath}/` : '';
  const treeUrl = `${API_ROOT}/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/git/trees/${encodeURIComponent(latestSha)}?recursive=1`;
  onProgress?.('正在读取远端文件清单…');
  const treeData = await ghJson(treeUrl, token, fetchImpl);
  const entries = (treeData.tree ?? []).filter((item) => {
    if (item.type !== 'blob' || typeof item.path !== 'string') return false;
    if (prefix && !item.path.startsWith(prefix)) return false;
    const rel = prefix ? item.path.slice(prefix.length) : item.path;
    return isUpdatableAppPath(rel);
  });
  if (!entries.length) throw new Error('远端未找到可更新的工坊程序文件');

  const files = [];
  const batchSize = 6;
  for (let i = 0; i < entries.length; i += batchSize) {
    const batch = entries.slice(i, i + batchSize);
    onProgress?.(`正在下载工坊更新（${Math.min(i + batch.length, entries.length)}/${entries.length}）…`);
    const results = await Promise.all(
      batch.map(async (item) => {
        const rel = prefix ? item.path.slice(prefix.length) : item.path;
        const blobUrl = `${API_ROOT}/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/git/blobs/${encodeURIComponent(item.sha)}`;
        const blob = await ghJson(blobUrl, token, fetchImpl);
        const cleanBase64 = String(blob.content || '').replace(/\s+/g, '');
        return { path: rel, base64: cleanBase64 };
      }),
    );
    files.push(...results);
  }

  onProgress?.('正在写入本地工坊文件…');
  const applyRes = await fetchImpl('/__whaleforge_apply_update', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      files,
      version,
      commitSha: latestSha,
      updatedAt: new Date().toISOString(),
    }),
  });
  const result = await applyRes.json().catch(() => ({}));
  if (!applyRes.ok || !result.ok) {
    throw new Error(result.error || `本地写入失败（HTTP ${applyRes.status}）`);
  }
  return result;
}
