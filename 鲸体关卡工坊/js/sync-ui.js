import { missingLanguagePack } from './requiem-i18n.js';
import { mergeRoomBundles } from './rooms.js';
import { GitHubSyncClient, mainProjectPath, loadSyncConfig, saveSyncConfig } from './sync.js';
import {
  checkRemoteAppUpdate,
  downloadAndApplyAppUpdate,
  probeLocalUpdater,
} from './updater.js';

const $ = (id) => document.getElementById(id);
const targetKey = ({ owner, repo, branch, basePath }) =>
  JSON.stringify([
    owner.toLowerCase(),
    repo.toLowerCase(),
    branch,
    basePath.replace(/^\/+|\/+$/g, ''),
  ]);
const actions = [
  'syncPull',
  'syncPushRoom',
  'syncRefreshRooms',
  'syncMerge',
  'syncPublish',
  'syncPushAssets',
  'syncPullAssets',
];

export class SyncPanel {
  drawer = $('syncDrawer');
  form = $('syncConfig');
  publishDialog = $('syncPublishDialog');
  config = loadSyncConfig();
  lastMainSha = new Map();
  rooms = [];
  roomRows = [];
  roomsLoaded = false;
  connected = false;
  busy = false;
  attemptedConnection = false;
  localUpdater = { supported: false, isGitRepo: false, versionInfo: { version: '1.1.0', commitSha: '' } };
  availableUpdate = null;

  constructor(app) {
    this.app = app;
    this.loadMainSha();
    for (const [key, value] of Object.entries(this.config))
      this.form.elements.namedItem(key).value = value;
    this.bind();
    this.updateConnection();
    this.updateRooms();
    this.initAppUpdater();
  }

  get scope() {
    return targetKey(this.config);
  }

  get mainScope() {
    return this.app.project?.campaign ? this.scope + ':' + mainProjectPath(this.app.project) : this.scope;
  }

  loadMainSha() {
    if (this.lastMainSha.has(this.mainScope)) return;
    let sha;
    try {
      sha = localStorage.getItem('whaleforge-main-sha:' + this.mainScope) ?? undefined;
    } catch {
      // Continue with a session-only publication baseline.
    }
    this.lastMainSha.set(this.mainScope, sha);
  }

  rememberMainSha(sha) {
    this.lastMainSha.set(this.mainScope, sha);
    try {
      localStorage.setItem('whaleforge-main-sha:' + this.mainScope, sha);
    } catch {
      // The in-memory version still protects publications during this session.
    }
  }

  bind() {
    this.form.onsubmit = (event) => {
      event.preventDefault();
      if (this.busy) return;
      const previousScope = this.scope;
      this.config = saveSyncConfig(Object.fromEntries(new FormData(this.form)));
      if (this.scope !== previousScope) {
        this.loadMainSha();
        this.setRooms([], false);
      }
      this.maskToken(true);
      return this.verify();
    };
    $('syncEditSettings').onclick = () => {
      this.showSettings(true);
      this.form.elements.namedItem('author').focus();
    };
    $('syncToggleToken').onclick = () => this.maskToken($('syncToken').type === 'text');
    $('syncPull').onclick = () =>
      this.run('正在拉取团队进度…', async (client) => {
        const { project, sha } = await client.pullMainProject(this.app.project);
        if (!this.app.applySyncedProject(project)) return '';
        this.rememberMainSha(sha);
        this.status('主工程已拉取，正在同步队友房间和美术素材…', 'busy');
        const [rooms, art] = await Promise.allSettled([
          client.listRemoteRooms(),
          this.pullArt(client),
        ]);
        const results = ['主工程已拉取，可撤销'];
        if (rooms.status === 'fulfilled') {
          this.setRooms(rooms.value);
          results.push(`${rooms.value.length} 间队友房间`);
        } else {
          results.push(`房间列表刷新失败。 ${rooms.reason.message}`);
        }
        if (art.status === 'fulfilled') {
          results.push(this.artResult(art.value));
        } else {
          results.push(`素材同步失败。 ${art.reason.message}`);
        }
        const failed = rooms.status === 'rejected' || art.status === 'rejected';
        if (failed) {
          const failures = [rooms.reason, art.reason].filter(Boolean);
          const cause = failures.find((error) => error.status === 401) ?? failures[0];
          throw Error(results.join(' · '), { cause });
        }
        return results.join(' · ');
      });
    $('syncPushRoom').onclick = () => {
      const room = structuredClone(this.app.room);
      const note = $('syncRoomNote');
      const submittedNote = note.value;
      return this.run('正在提交房间…', async (client) => {
        await client.pushRoom(room, submittedNote.trim());
        if (note.value === submittedNote) note.value = '';
        return `已提交「${room.name}」`;
      });
    };
    $('syncRefreshRooms').onclick = () =>
      this.run('正在读取队友房间…', async (client) => {
        const rooms = await client.listRemoteRooms();
        this.setRooms(rooms);
        return `已刷新 ${rooms.length} 间队友房间`;
      });
    $('syncMerge').onclick = () => this.mergeRooms();
    $('syncPublish').onclick = () => {
      if (this.busy || !this.connected || this.app.atlasActive) return;
      const { owner, repo, branch } = this.config;
      $('syncPublishTarget').textContent =
        `当前画布将覆盖 ${owner}/${repo}（${branch}）的团队主工程。`;
      this.publishDialog.returnValue = '';
      this.publishDialog.showModal();
    };
    this.publishDialog.onclose = () => {
      if (this.publishDialog.returnValue !== 'publish') return;
      const project = structuredClone(this.app.project);
      return this.run('正在发布主工程…', async (client) => {
        const { sha } = await client.publishMainProject(project, {
          expectedSha: this.lastMainSha.get(this.mainScope),
        });
        this.rememberMainSha(sha);
        return '主工程已发布';
      });
    };
    $('syncPushAssets').onclick = () =>
      this.run('正在上传已替换素材…', async (client) => {
        const { packs } = this.app;
        await packs.slotUpdates;
        const overrides = packs.pendingOverrides(this.scope);
        const { uploaded } = await client.pushCustomAssets({ overrides });
        if (!uploaded.length) return '没有待上传的替换素材';
        await packs.markSynced(
          this.scope,
          Object.fromEntries(uploaded.map((key) => [key, overrides[key]])),
        );
        return `已上传 ${uploaded.length} 张替换素材`;
      });
    $('syncPullAssets').onclick = () =>
      this.run('正在同步美术素材…', async (client) => this.artResult(await this.pullArt(client)));
    $('syncExportRoom').onclick = () => $('exportRoom').click();
    $('syncSaveProject').onclick = () => $('save').click();
    const badge = $('appUpdateBadge');
    if (badge) {
      badge.onclick = () => {
        this.app.ui?.setDrawer?.('assetDrawer', 'assetsBtn', false);
        this.app.ui?.setDrawer?.('syncDrawer', 'syncBtn', true);
        this.opened();
      };
    }
    const checkBtn = $('appCheckUpdate');
    if (checkBtn) checkBtn.onclick = () => this.checkAppUpdate(false);
    const applyBtn = $('appApplyUpdate');
    if (applyBtn) applyBtn.onclick = () => this.applyAppUpdate();
  }

  async initAppUpdater() {
    if (this.app.atlasActive || !$('appVersionLabel')) return;
    this.localUpdater = await probeLocalUpdater();
    this.renderUpdateUI();
    if (this.localUpdater.supported && this.config.token?.trim()) {
      this.checkAppUpdate(true);
    }
  }

  renderUpdateUI() {
    const verLabel = $('appVersionLabel');
    const note = $('appUpdateNote');
    const checkBtn = $('appCheckUpdate');
    const applyBtn = $('appApplyUpdate');
    const badge = $('appUpdateBadge');
    if (!verLabel) return;
    const vInfo = this.localUpdater.versionInfo ?? {};
    const shortLocal = vInfo.commitSha ? vInfo.commitSha.slice(0, 7) : '本地';
    verLabel.textContent = `v${vInfo.version || '1.1.0'} · ${shortLocal}`;
    const hasToken = Boolean(this.config.token?.trim());
    if (checkBtn) checkBtn.disabled = this.busy || !hasToken;
    if (this.localUpdater.isGitRepo) {
      if (note) note.textContent = '当前位于 Git 开发库内（已实时最新，请用 git pull 同步，不执行覆盖）。';
      if (applyBtn) applyBtn.hidden = true;
      if (badge) badge.hidden = true;
      return;
    }
    if (!this.localUpdater.supported) {
      if (note) note.textContent = '当前为静态/嵌入预览模式；使用双击桌面版工坊即可开启 3 秒一键热更新。';
      if (applyBtn) applyBtn.hidden = true;
      if (badge) badge.hidden = true;
      return;
    }
    if (this.availableUpdate?.hasUpdate || this.availableUpdate?.repair) {
      const u = this.availableUpdate;
      if (note) note.textContent = u.repair ? '本机缺少八语词库，应用更新即可补齐。' : `✨ 发现新版 ${u.shortSha}：${u.message || '工坊程序更新'}`;
      if (applyBtn) {
        applyBtn.hidden = false;
        applyBtn.disabled = this.busy;
      }
      if (badge) {
        badge.hidden = false;
        badge.textContent = u.repair ? '补齐语言包' : `✨ 有新版本 (${u.shortSha})`;
      }
    } else {
      if (note) note.textContent = this.availableUpdate ? '✅ 当前已是最新工坊版本。' : '填写团队同步密钥后可一键检查并热更新工坊。';
      if (applyBtn) applyBtn.hidden = true;
      if (badge) badge.hidden = true;
    }
  }

  async checkAppUpdate(silent = false) {
    if (!this.config.token?.trim()) return;
    if (!silent) this.status('正在检查工坊程序更新…', 'busy');
    try {
      const result = await checkRemoteAppUpdate(this.config, this.localUpdater.versionInfo);
      result.repair = Boolean(missingLanguagePack && result.latestSha && !result.hasUpdate);
      this.availableUpdate = result;
      this.renderUpdateUI();
      if (!silent) {
        this.status(
          result.repair ? '可补齐本机缺少的八语词库。' : result.hasUpdate ? `发现工坊新版本（${result.shortSha}），点击「3 秒一键热更新」升级` : '当前工坊已是最新版本',
          'ok',
        );
      }
    } catch (error) {
      if (!silent) this.status(`检查更新失败：${error.message}`, 'error');
    }
  }

  async applyAppUpdate() {
    if (this.busy || !this.localUpdater.supported || !this.availableUpdate?.latestSha) return;
    this.busy = true;
    this.updateControls();
    this.renderUpdateUI();
    try {
      const res = await downloadAndApplyAppUpdate(this.config, this.availableUpdate.latestSha, {
        version: this.localUpdater.versionInfo?.version || '1.1.0',
        onProgress: (msg) => this.status(msg, 'busy'),
      });
      this.status(`✅ 已热更新 ${res.updatedCount} 个文件，正在自动刷新…`, 'ok');
      this.app.toast('✅ 工坊已升级至最新，正在刷新…');
      setTimeout(() => location.reload(), 900);
    } catch (error) {
      this.status(`热更新失败：${error.message}`, 'error');
    } finally {
      this.busy = false;
      this.updateControls();
      this.renderUpdateUI();
    }
  }

  opened() {
    this.update();
    if (this.config.token && !this.attemptedConnection) this.verify();
  }

  maskToken(masked) {
    $('syncToken').type = masked ? 'password' : 'text';
    $('syncToggleToken').textContent = masked ? '显示' : '隐藏';
  }

  showSettings(show) {
    this.form.hidden = !show;
    $('syncConnection').hidden = show;
    if (!show) this.maskToken(true);
  }

  updateConnection() {
    $('syncDot').hidden = !this.config.token;
    $('syncConnectionText').textContent =
      `已连接 · ${this.config.author || '队友'} · ${this.config.repo}`;
    this.showSettings(!this.connected);
    this.updateControls();
  }

  async verify() {
    this.attemptedConnection = true;
    this.connected = false;
    this.updateConnection();
    if (!this.config.token) {
      this.status('请填写团队同步密钥');
      return;
    }
    let focusPull = false;
    await this.run(
      '正在测试连接…',
      async (client) => {
        await client.testConnection();
        focusPull = !this.drawer.hidden && this.form.contains(document.activeElement);
        this.connected = true;
        this.updateConnection();
        return '';
      },
      { connecting: true },
    );
    if (focusPull) $('syncPull').focus({ preventScroll: true });
  }

  async run(progress, work, { connecting = false } = {}) {
    if (this.busy || this.app.atlasActive || (!connecting && !this.connected)) return;
    this.busy = true;
    this.updateControls();
    this.status(progress, 'busy');
    try {
      this.status(await work(new GitHubSyncClient(this.config)));
    } catch (error) {
      if ((error.status ?? error.cause?.status) === 401) {
        this.connected = false;
        this.updateConnection();
      }
      this.status(error.message, 'error');
    } finally {
      this.busy = false;
      this.updateControls();
    }
  }

  status(message, kind = '') {
    const status = $('syncStatus');
    status.textContent = message;
    status.dataset.kind = kind;
  }

  async pullArt(client) {
    let kept = 0;
    const { packs } = this.app;
    const result = await client.pullRemoteAssets({
      mergeOverrides: async (slots) => {
        if (this.app.atlasActive) return [];
        const updated = await packs.mergeOverrides(slots, {
          scope: this.scope,
          preservePending: true,
        });
        kept = Object.keys(slots).length - updated.length;
        return updated;
      },
    });
    return { ...result, kept };
  }

  artResult({ updated, kept }) {
    if (!updated.length && !kept) return '云端暂无正式美术素材';
    const synced = updated.length ? `已同步 ${updated.length} 张美术素材` : '';
    const preserved = kept ? `保留了 ${kept} 张尚未上传的本地替换素材` : '';
    return [synced, preserved].filter(Boolean).join(' · ');
  }

  mergeRooms() {
    if (this.busy || this.app.atlasActive) return;
    const chosen = this.roomRows
      .filter(({ input }) => input.checked)
      .map(({ fileName, bundle }) => ({ name: fileName, data: bundle }));
    if (!chosen.length) return;
    try {
      const project = mergeRoomBundles(this.app.project, chosen);
      if (!this.app.applySyncedProject(project)) return;
      for (const { input } of this.roomRows) input.checked = false;
      this.updateControls();
      this.status(`已合并 ${chosen.length} 间房，可撤销`);
    } catch (error) {
      this.status(error.message, 'error');
    }
  }

  setRooms(rooms, loaded = true) {
    this.rooms = rooms;
    this.roomsLoaded = loaded;
    this.updateRooms();
    this.update();
  }

  updateRooms() {
    const selected = new Map(
      this.roomRows
        .filter(({ input }) => input.checked)
        .map(({ fileName, sha }) => [fileName, sha]),
    );
    const list = $('syncRoomList');
    this.roomRows = this.rooms.map((entry) => {
      const row = document.createElement('li');
      row.className = 'sync-room-option';
      const label = document.createElement('label');
      const input = document.createElement('input');
      input.type = 'checkbox';
      input.checked = selected.get(entry.fileName) === entry.sha;
      input.onchange = () => this.updateControls();
      const name = document.createElement('strong');
      name.textContent = entry.room.name;
      const id = document.createElement('small');
      id.className = 'muted';
      id.textContent = entry.room.id;
      const room = document.createElement('span');
      room.append(name, id);
      const badge = document.createElement('span');
      badge.className = 'sync-room-badge';
      label.append(input, room, badge);
      row.append(label);
      return { ...entry, row, input, badge };
    });
    list.replaceChildren(...this.roomRows.map(({ row }) => row));
    list.hidden = !this.roomRows.length;
    const empty = $('syncRoomListEmpty');
    empty.hidden = !this.roomsLoaded || this.roomRows.length > 0;
    empty.textContent = '队友还没有提交房间';
  }

  updateControls() {
    $('syncSaveConfig').disabled = this.busy;
    for (const id of actions) $(id).disabled = this.busy || !this.connected;
    $('syncPushRoom').disabled ||= !this.app.room;
    $('syncMerge').disabled = this.busy || !this.roomRows.some(({ input }) => input.checked);
    $('syncPushAssets').disabled ||= !Object.keys(this.app.packs.pendingOverrides(this.scope))
      .length;
    for (const { input } of this.roomRows) input.disabled = this.busy;
    this.renderUpdateUI();
  }

  update() {
    if (this.drawer.hidden) return;
    const { room, packs, project } = this.app;
    $('syncRoomName').textContent = room?.name ?? '';
    $('syncRoomId').textContent = room?.id ?? '';
    const localIds = new Set(project.rooms.map(({ id }) => id));
    for (const { room, badge } of this.roomRows) {
      const replace = localIds.has(room.id);
      badge.textContent = replace ? '替换' : '新增';
      badge.dataset.kind = replace ? 'replace' : 'new';
    }
    const pending = Object.keys(packs.pendingOverrides(this.scope));
    $('syncPendingCount').textContent = pending.length
      ? `${pending.length} 张替换素材待上传`
      : '没有待上传的替换素材';
    const list = $('syncPendingList');
    list.replaceChildren(
      ...pending.map((key) => {
        const item = document.createElement('li');
        item.textContent = packs.manifest.slots[key].label || key;
        return item;
      }),
    );
    list.hidden = !pending.length;
    this.updateControls();
  }
}
