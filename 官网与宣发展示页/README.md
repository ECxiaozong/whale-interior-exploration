# Whale Requiem · Field Guide & Press Kit

**For reviewers** — Extract `whale-requiem-showcase.zip` and open `index.html` in a current desktop browser. The site starts in English. Select **Play the 51-room demo** for the keyboard-and-mouse campaign. Music starts when you choose a track. Act V’s mirror stays covered until you reveal it. In **Press kit**, copy the English hook or either synopsis and select a store image to download its original PNG.

## 本地打开

双击 `index.html` 即可浏览、听原声、切换语言、下载图片和进入试玩。直接分发此目录时，请一并保留 `play.html`、两份 CSS、`app.js` 和整个 `assets/`。也可以直接发送交付目录中的 ZIP，解压后从根目录进入。

如需通过 HTTP 预览，在本目录运行以下命令，再打开 [本地预览](http://127.0.0.1:8000/)。

```sh
python3 -m http.server 8000 --bind 127.0.0.1
```

## 部署

- **GitHub Pages**　解压 ZIP，把内容放到发布分支根目录或 `docs/`。在仓库的 **Settings → Pages** 选择 **Deploy from a branch**，选定分支和对应目录并保存。入口页与 `assets/` 位于同一级，所有站内资源均使用相对路径。[GitHub Pages 发布目录说明](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site)
- **itch.io**　新建或编辑项目，类型选 **HTML**，上传现成的 `whale-requiem-showcase.zip`，将该文件设为可在浏览器中播放。选择全屏启动，或在嵌入模式开启滚动条，让评委可以浏览完整长页。保存后打开草稿预览。[itch.io HTML5 上传与嵌入说明](https://itch.io/docs/creators/html5)
- **重新打包**　在本目录执行下方命令。生成的 ZIP 根层含英文入口页和完整试玩，路径全部为 ASCII。无需安装前端依赖。

```sh
python3 -m zipfile -c whale-requiem-showcase.zip index.html styles.css app.js play.html play.css assets
```

## 两个试玩版本

**网页战役**使用仓库 `鲸体关卡工坊` 的 51 房关卡数据、战役逻辑和绘制代码。本站的便携入口 `play.html` 直接启动战役，暂停菜单可返回官网。在原仓库的 GitHub Pages 子目录下，试玩按钮直达 `../鲸体关卡工坊/index.html`。用本地 HTTP 服务发布整个仓库时，可打开 `官网与宣发展示页/index.html?workshop=repo` 指向这个同级入口。独立上传和离线分发使用默认入口即可。

**Godot 原型**有六个可玩房间，每幕一房。取得完整工程目录后，在 Godot 4.4.1 的项目管理器中导入 `Godot4_鲸魂曲原型工程/project.godot`，等待资源导入完成，按 F5。标题画面可选幕。官网 ZIP 仅包含网页战役，Godot 工程随原仓库提供。

## 素材与交互

| 展区 | 随站素材和操作 |
| --- | --- |
| 六幕主视觉 | 原版透明双语 Logo、标题画与 18 张远中近景 PNG。选择幕卡进入器官场景，移动指针观察三层景深。 |
| 四形态与材质 | 真像素精灵表按原始帧格裁切，Canvas 最近邻放大。虾钳随指针按 45° 分档瞄准，无指针时轮展八向。材质使用原图集的孤块，第 1、3 种可反冲，第 1、2 种可吸附。 |
| 第五幕脑镜 | 显式揭幕后，拖动或聚焦滑杆并按方向键。三灵、三骸来自对应图集的不同动作行，鲸魂由头部和四种身体关节组成。 |
| 壁画 | 六张 1280 × 720 WebP 大图配独立小图。点击缩略图查看，左右方向键翻页，Esc 关闭。 |
| 原声 | 六首循环配乐加精选音效按钮。Web Audio 在手势后解码 Opus，循环整段 PCM，频谱来自实际播放信号。原战役用到的 32 个 SFX 同包提供。 |
| Press kit | 英文宣传语、30／100 词简介、事实表、五张商店与社交头图。预览使用小图，下载保留原始尺寸 PNG。剪贴板受限时可手动复制选中的文字。 |

文案依据 `技术验证_Godot与数值标定/03_海外提交英文与中英双语UI文案包.json` 与 `04_Itch_Steam_英文宣传页与开发者简报.md`。两段定长简介取自 `出海宣发与Playtest套件/01_English_PressKit_IGF_IndieCade_Steam.md`。美术来自本仓库的原版主角、场景、NPC、UI、壁画和商店宣传资产包。

HTTP(S) 按需读取 `assets/requiem/audio/` 的原 Ogg。浏览器限制 `file://` 读取相邻二进制文件，因此 `assets/local-audio/` 按曲提供同一段 Opus 字节的脚本封装。离线下载商店原图也使用按需脚本，把原始 PNG 转为浏览器可以保存的 Blob。官网首屏不请求音轨，进入试玩时才加载战役脚本和 51 房数据。

## 验测

```sh
node test_showcase.mjs
node test_showcase.mjs --static
```

完整验测使用 Playwright 和 Chromium，访问真实 `file://` 入口，并以 Playwright 请求拦截将本地文件映射到带两级子目录的 HTTPS 地址。测试不监听端口。脚本优先使用 `PLAYWRIGHT_MODULE`，其次查找本地 Playwright 和本机 Codex 依赖。可用 `CHROMIUM_EXECUTABLE` 指定 Chromium 路径，通过 `CHROMIUM_SINGLE_PROCESS=1` 使用单进程。

完整测试检查两种尺寸下的页面宽度、两种语言、六幕每一层、四形态多帧绘制、材质反馈、拖帘和键盘控制、灯箱翻页、音频播放与循环、原图下载、英文文案复制及 51 房战役启动。浏览器会逐一解码站内全部图片与音轨，并记录 JS 异常、错误响应与失败请求。`--static` 单独验证本地引用、文件头、离线音频字节一致性、脚本语法、精灵清单与房间数。
