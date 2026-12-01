import { buildRoomBundle, validateRoomBundle } from './rooms.js';
import { validateStructure, withWorldLayout } from './schema.js';

export const DEFAULT_SYNC_CONFIG = Object.freeze({
  owner: 'ECxiaozong',
  repo: 'whale-interior-exploration',
  branch: 'main',
  basePath: '鲸体关卡工坊',
  author: '',
  token: '',
});

const CONFIG_KEY = 'whaleforge-sync-config';
const PNG_PREFIX = 'data:image/png;base64,';
export const mainProjectPath = project => project?.campaign?.id === 'whale-requiem-full'
  ? 'samples/whale-requiem-full.whaleforge.json' : 'samples/whale-starter.whaleforge.json';
const MANIFEST_PATH = 'assets/manifest.json';
const apiErrors = {
  401: '同步密钥无效或已过期，请重新填写团队密钥',
  403: '密钥权限不足（需要本仓库 Contents 读写权限）或触发频率限制',
  404: '未找到仓库或文件，请核对仓库名称与分支',
  409: '云端文件已被队友更新，请先点「拉取最新」后再提交',
};
apiErrors[422] = apiErrors[409];
apiErrors[429] = apiErrors[403];

const networkError = '无法连接 GitHub（请检查网络或代理），可使用下方「导出本地文件」兜底';
const cleanBase64 = (value) => value.replace(/\s+/g, '');

let sessionConfig;

function normalizeConfig(config) {
  return Object.fromEntries(
    Object.entries(DEFAULT_SYNC_CONFIG).map(([key, fallback]) => [
      key,
      typeof config?.[key] === 'string' ? config[key].trim() : fallback,
    ]),
  );
}

export function loadSyncConfig() {
  if (sessionConfig) return { ...sessionConfig };
  try {
    return normalizeConfig(JSON.parse(localStorage.getItem(CONFIG_KEY)));
  } catch {
    return { ...DEFAULT_SYNC_CONFIG };
  }
}

export function saveSyncConfig(config) {
  sessionConfig = normalizeConfig(config);
  try {
    localStorage.setItem(CONFIG_KEY, JSON.stringify(sessionConfig));
  } catch {
    // Storage can be disabled in WebViews.
  }
  return { ...sessionConfig };
}

export function encodeBase64Utf8(text) {
  const bytes = new TextEncoder().encode(text);
  const chunks = [];
  for (let start = 0; start < bytes.length; start += 0x6000) {
    chunks.push(btoa(String.fromCharCode(...bytes.subarray(start, start + 0x6000))));
  }
  return chunks.join('');
}

export function decodeBase64Utf8(b64) {
  const encoded = cleanBase64(b64);
  const decoder = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true });
  const chunks = [];
  for (let start = 0; start < encoded.length; start += 0x8000) {
    const binary = atob(encoded.slice(start, start + 0x8000));
    const bytes = Uint8Array.from(binary, (char) => char.charCodeAt(0));
    chunks.push(decoder.decode(bytes, { stream: true }));
  }
  chunks.push(decoder.decode());
  return chunks.join('');
}

export function encodeGitHubPath(path) {
  return path.split('/').map(encodeURIComponent).join('/');
}

function repositorySegment(segment) {
  if (!segment || segment === '.' || segment === '..' || /[\\/]/.test(segment)) {
    throw Error('请核对仓库名称与工程目录');
  }
  return encodeURIComponent(segment);
}

function isConflict(error) {
  return error.status === 409 || error.status === 422;
}

export class GitHubSyncClient {
  constructor(config, fetchImpl = globalThis.fetch.bind(globalThis)) {
    this.config = normalizeConfig(config);
    this.fetch = fetchImpl;
    const { owner, repo } = this.config;
    this.repoUrl = `https://api.github.com/repos/${repositorySegment(owner)}/${repositorySegment(repo)}`;
  }

  async request(path = '', { body, allowMissing = false, accept } = {}) {
    const headers = {
      Accept: accept ?? 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
      Authorization: 'Bearer ' + this.config.token,
    };
    if (body) headers['Content-Type'] = 'application/json';
    let response;
    try {
      response = await this.fetch(this.repoUrl + path, {
        headers,
        cache: 'no-store',
        method: body ? 'PUT' : 'GET',
        body: body && JSON.stringify(body),
      });
    } catch (error) {
      throw Error(networkError, { cause: error });
    }
    if (response.status === 404 && allowMissing) return null;
    if (!response.ok) {
      const { status } = response;
      const error = Error(apiErrors[status] || `GitHub 请求失败（${status}），请稍后重试`);
      error.status = status;
      if (status === 403) {
        const details = await response.json().catch(() => null);
        error.largeFile =
          /blob is too large|blobs up to|too_large/i.test(details?.message ?? '') ||
          (Array.isArray(details?.errors) &&
            details.errors.some((item) => item?.code === 'too_large'));
      }
      throw error;
    }
    try {
      return await response.json();
    } catch (error) {
      if (error instanceof TypeError) throw Error(networkError, { cause: error });
      throw Error('GitHub 返回了无法读取的响应');
    }
  }

  path(relativePath) {
    const base = this.config.basePath.replace(/^\/+|\/+$/g, '');
    return base ? `${base}/${relativePath}` : relativePath;
  }

  contentsPath(path) {
    if (path.split('/').some((segment) => !segment || segment === '.' || segment === '..')) {
      throw Error('工程目录或文件路径无效');
    }
    return '/contents/' + encodeGitHubPath(path);
  }

  contentsRef(path) {
    return this.contentsPath(path) + '?ref=' + encodeURIComponent(this.config.branch);
  }

  async testConnection() {
    const repo = await this.request();
    return {
      ok: true,
      fullName: repo.full_name,
      private: repo.private,
      defaultBranch: repo.default_branch,
    };
  }

  async getFile(relPath) {
    const endpoint = this.contentsRef(relPath);
    let file;
    try {
      file = await this.request(endpoint, { allowMissing: true });
    } catch (error) {
      if (!error.largeFile) throw error;
      // Large files require the object media type to retrieve their SHA.
      file = await this.request(endpoint, {
        allowMissing: true,
        accept: 'application/vnd.github.object+json',
      });
    }
    if (!file) return null;
    if (!file.sha) throw Error(`无法读取文件 ${relPath}`);
    let content = file.content;
    if (!content && file.size !== 0) {
      const blob = await this.request('/git/blobs/' + repositorySegment(file.sha));
      content = blob.content;
    }
    if (typeof content !== 'string') throw Error(`无法读取文件 ${relPath}`);
    return { sha: file.sha, base64: cleanBase64(content), path: file.path ?? relPath };
  }

  async getJson(relPath) {
    const file = await this.getFile(relPath);
    if (!file) return null;
    try {
      return {
        sha: file.sha,
        data: JSON.parse(decodeBase64Utf8(file.base64).replace(/^\uFEFF/, '')),
      };
    } catch {
      throw Error(`${relPath} 的 JSON 无法读取`);
    }
  }

  async putFile(relPath, base64Content, message, sha = null) {
    const body = { message, content: cleanBase64(base64Content), branch: this.config.branch };
    if (sha !== null) body.sha = sha;
    const response = await this.request(this.contentsPath(relPath), { body });
    return response.content.sha;
  }

  putJson(relPath, obj, message, sha = null) {
    return this.putFile(relPath, encodeBase64Utf8(JSON.stringify(obj, null, 2)), message, sha);
  }

  async pullMainProject(currentProject) {
    const remote = await this.getJson(this.path(mainProjectPath(currentProject)));
    if (!remote) throw Error(apiErrors[404]);
    const errors = validateStructure(remote.data);
    if (errors.length) throw Error(`云端主工程：${errors.join('；')}`);
    return { project: withWorldLayout(remote.data), sha: remote.sha };
  }

  async listRemoteRooms() {
    const directory = this.path('rooms');
    const entries = await this.request(this.contentsRef(directory), { allowMissing: true });
    if (!entries) return [];
    if (!Array.isArray(entries)) throw Error('云端房间目录格式无效');
    const rooms = [];
    for (const { type, name: fileName } of entries) {
      if (type !== 'file' || !fileName.endsWith('.room.json')) continue;
      const path = `${directory}/${fileName}`;
      const remote = await this.getJson(path);
      if (!remote) continue;
      const { sha, data: bundle } = remote;
      const room = validateRoomBundle(bundle, fileName);
      rooms.push({ fileName, path, sha, bundle, room });
    }
    return rooms;
  }

  commitMessage(action, note) {
    return `[${this.config.author || '队友'}] ${action}${note ? '：' + note : ''}`;
  }

  async pushRoom(room, note = '') {
    const bundle = buildRoomBundle(room);
    const fileName = `${room?.id}.room.json`;
    validateRoomBundle(bundle, fileName);
    repositorySegment(room.id);
    const path = this.path('rooms/' + fileName);
    const current = await this.getFile(path);
    const message = this.commitMessage(`更新房间 ${room.name} (${room.id})`, note);
    return this.putJson(path, bundle, message, current?.sha ?? null);
  }

  async publishMainProject(project, { expectedSha, note = '', force = false } = {}) {
    const errors = validateStructure(project);
    if (errors.length) throw Error(errors.join('；'));
    const path = this.path(mainProjectPath(project));
    const current = await this.getFile(path);
    const sha = current?.sha ?? null;
    const conflict = '云端主工程已有队友新发布，请先点「拉取最新」合并后再发布';
    if (expectedSha !== undefined && !force && sha !== expectedSha) throw Error(conflict);
    try {
      return {
        sha: await this.putJson(path, project, this.commitMessage('发布主工程', note), sha),
      };
    } catch (error) {
      if (isConflict(error)) throw Error(conflict, { cause: error });
      throw error;
    }
  }

  async readAssetManifest() {
    const remote = await this.getJson(this.path(MANIFEST_PATH));
    if (!remote) throw Error(apiErrors[404]);
    const slots = remote.data?.slots;
    if (!slots || typeof slots !== 'object' || Array.isArray(slots)) {
      throw Error('云端素材清单格式无效');
    }
    return remote;
  }

  assetPath(key, slot) {
    if (typeof slot?.path !== 'string' || !/\.png$/i.test(slot.path)) {
      throw Error(`云端素材清单缺少「${key}」的 PNG 路径`);
    }
    const path = this.path('assets/' + slot.path);
    this.contentsPath(path);
    return path;
  }

  async pushCustomAssets(packs, note = '') {
    const overrides = Object.entries(packs.overrides);
    const uploaded = [];
    if (!overrides.length) return { uploaded };

    const manifest = await this.readAssetManifest();
    const assets = overrides.map(([key, url]) => {
      if (!url?.startsWith?.(PNG_PREFIX)) throw Error(`「${key}」不是有效的 PNG`);
      const path = this.assetPath(key, manifest.data.slots[key]);
      return { key, path, base64: cleanBase64(url.slice(PNG_PREFIX.length)) };
    });

    let uploadError;
    for (const { key, path, base64 } of assets) {
      try {
        const current = await this.getFile(path);
        if (current?.base64 !== base64) {
          const label = manifest.data.slots[key].label || key;
          await this.putFile(
            path,
            base64,
            this.commitMessage(`更新素材 ${label}`, note),
            current?.sha ?? null,
          );
        }
        uploaded.push(key);
      } catch (error) {
        uploadError = error;
        break;
      }
    }

    if (uploaded.length) {
      // Re-read the manifest after PNG writes so unrelated team changes are kept.
      for (let attempt = 0; attempt < 2; attempt++) {
        const latest = await this.readAssetManifest();
        const slots = latest.data.slots;
        for (const { key, path } of assets) {
          if (uploaded.includes(key) && this.assetPath(key, slots[key]) !== path) {
            throw Error(`云端素材「${key}」的路径已变更，请重新上传`);
          }
        }
        if (uploaded.every((key) => slots[key].source === 'art')) break;
        for (const key of uploaded) slots[key] = { ...slots[key], source: 'art' };
        try {
          await this.putJson(
            this.path(MANIFEST_PATH),
            latest.data,
            this.commitMessage('更新美术素材清单', note),
            latest.sha,
          );
          break;
        } catch (error) {
          if (attempt >= 1 || !isConflict(error)) throw error;
        }
      }
    }
    if (uploadError) throw uploadError;
    return { uploaded };
  }

  async pullRemoteAssets(packs, { onlyArt = true } = {}) {
    const { data: manifest } = await this.readAssetManifest();
    const entries = await Promise.all(
      Object.entries(manifest.slots)
        .filter(([, slot]) => !onlyArt || slot?.source === 'art')
        .map(async ([key, slot]) => {
          const file = await this.getFile(this.assetPath(key, slot));
          if (!file) throw Error(`云端缺少素材「${slot.label || key}」的 PNG`);
          return [key, PNG_PREFIX + file.base64];
        }),
    );
    const merged = entries.length && (await packs.mergeOverrides(Object.fromEntries(entries)));
    return { updated: Array.isArray(merged) ? merged : entries.map(([key]) => key), manifest };
  }
}
