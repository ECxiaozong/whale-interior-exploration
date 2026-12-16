# 鲸魂曲 · Whale Requiem

九首配乐共 **13 分 12.7 秒**，另有 52 个单声道短音效。权威母带均为 44.1 kHz、16-bit PCM，用分层乐器采样、合成音色及拟音程序离线制作。游戏直接播放已导入的音频，无需在玩家设备上运行 Python。

## 区域与首领曲目

| 场景 | 曲名 | 速度 | 时长 | 编配与触发 |
|---|---|---|---|---|
| 口腔 | [潮光初照](bgm/01_mouth_daylight.wav) | 72 BPM · 3/4 | 100 秒 | 钢琴与竖琴。第一句旋律在终幕回归。 |
| 胃袋 | [沉船下的花园](bgm/02_stomach_acid_drip.wav) | 64 BPM · 4/4 | 120 秒 | 用木腔敲击和低弦留出空间，第三段抽掉部分鼓点。 |
| 肺腔 | [沿风而上](bgm/03_lung_wind_chime.wav) | 60 BPM · 3/4 | 96 秒 | 长笛领奏，竖琴与倒放钢琴接句。 |
| 心脏 | [双生脉搏](bgm/04_heart_pulse_chamber.wav) | 96 BPM · 4/4 | 80 秒 | 主搏每拍一次，副搏落在拍内 26% 处。房间着色器读取实际播放时钟。 |
| 大脑 | [梦的背面](bgm/05_brain_mirror_dream.wav) | 75 BPM · 4/4 | 102.4 秒 | 倒放钢琴与竖琴左右呼应，转调时共同跟随和弦。 |
| 终幕 | [逆流](bgm/06_requiem_whale_chase.wav) | 144 BPM · 3/4 | 70 秒 | 快速钢琴分解和弦、弦乐与皮鼓重述口腔旋律。 |
| 鲸背 | [晴空浮岛](bgm/07_sky_garden.wav) | 90 BPM · 4/4 | 80 秒 | 进入鲸背时按房间已有的日光主题选曲，与终幕分开。 |
| 鹈鹕 | [摆渡人](bgm/08_pelican.wav) | 112 BPM · 3/4 | 67.5 秒 | 苏醒后响起，喂饱后回到胃袋配乐。 |
| 水母 | [闭眼祷歌](bgm/09_jelly.wav) | 100 BPM · 4/4 | 76.8 秒 | 骨烛仪式完成或已苏醒重试时响起，第三次撞刺后的消散结束时恢复肺腔音乐。 |

## 速度、分轨与留白

九首乐曲的旋律与回答句按小节书写，乐器以绝对采样位置落拍。第二幕水滴落在后半拍，第三幕竖琴按八分音符接句。鹈鹕保留三连音，心脏保留生理副搏。动作反馈立即响应输入，听答期间压低移动声音，虾炮和倒数不随机改变音高。

第四幕用原曲的 80 秒读头作为统一的谱面坐标。108 和 120 BPM 分别按目标速度演奏，再离线换算成 80 秒长的 Ogg。游戏按 108/96 或 120/96 播放，恢复原调。切换时保留读头，示范元音和打击音也预先补偿音高。两条变速用伴奏独立于九首主曲，不能用同一条音轨加速替代。

夜街的脚跟、贝斯和铜管，花房的钢琴、低音提琴、电钢琴和长笛，均保留十六拍同起点分轨。开启新层时只改变音量。《野道》原有海浪、钢琴和风三轨保持不变。

## 采样与署名

[随附的采样署名及许可](CREDITS.txt)与音频一同分发。instruments.npz 保存 79 个经过剪辑、去起音空白、调音和重采样的 22.05 kHz 单声道琴键及弦管乐音，键名由音色和 MIDI 音高组成。采样库仅供离线制作，游戏运行时不加载。另行发布原声带或打包游戏时一并保留署名文件。

## 动作与播放

[清单](audio_manifest.json)逐项记录触发、增益、帧数、哈希与测量结果。首尾采样点、斜率和跨缝能量均参与验证。音乐母带为 −20 LUFS-I，播放器默认再降 6 dB。相邻房间同曲持续播放，换曲用 0.48 秒交叉淡化，独立唱片和静拍在 75 毫秒内收掉伴奏。音乐设置作用在 Score 总线上。

- 硬骨与软肉各两种落脚声，轮换采样并在 ±2.4% 内微调音高。跳落、推箱、反冲和变身按动作分组。角色中心入水后，移动音经过 Submerged 低通，再送入 Motion 的轻混响。
- 开关、踏板、门、镜面、菜单、宝箱、收藏和存档分别选音。机关与危险提示经 Feedback 直接送往 SFX。受伤、放电预警和开门等关键声音在 12 个声部用满时可替换普通声部。
- 鹈鹕使用独立的喙声、吸气、扑击、吞咽和吐出声。水母从显形、蓄电、放电、虚弱到撞刺分别触发。离开房间时停止未完的攻击提示。
- 胃潮的局部环境声仍由 Tiled 目录的六个 PCM 驱动，独立于本清单。

### 第五幕彩蛋《镜中来电》

[短曲](sfx/worldline_chime.mp3)随七管探测仪亮齐播放一次。按提供的《Ringing (GATE OF STEINER)》录音听写（160 BPM），用竖琴、钢琴、电钢琴、拨弦和鼓重奏。游戏只播放开头四小节（6 秒），最后一拍半淡出。短曲根据乐谱重奏，不包含原曲录音。它由彩蛋场景直接播放，独立于上面的 WAV 清单。运行 `python3 worldline_chime.py` 可用本包乐器重新生成 44.1 kHz、320 kbps 的 MP3，需要 NumPy、SciPy 和 FFmpeg。

## Godot 4

主工程从 assets/audio 读取清单。导入保持 44.1 kHz、原声道和未裁剪时长，项目当前 WAV 压缩模式为 2。AudioManager 在运行时按清单的首尾帧开启整段正向循环。场景选曲走 enter_room，首领状态走 start_encounter 和 end_encounter。播放音效使用 effect，第三个参数表示是否浸水。清单内的文件名也是事件 ID，改名时同步检查调用处。

## 网页 Web Audio

通过 HTTP(S) 提供静态包，以下示例假设页面旁有 `audio/` 目录，里面保存清单和两个 WAV 子目录。使用 JavaScript 模块，在“开始游戏”的点击或触摸处理函数中调用 `await ctx.resume()`。进入房间前用 `preload(entry)` 解码该区所需的音频，再在动作发生时同步调用 `play(entry)`。

```js
const base = new URL("./audio/", document.baseURI);
const catalog = await fetch(new URL("audio_manifest.json", base)).then(r => r.json());
const ctx = new AudioContext();
const buffers = new Map();

async function preload(entry) {
  const response = await fetch(new URL(entry.path, base));
  if (!response.ok) throw new Error(response.statusText);
  const buffer = await ctx.decodeAudioData(await response.arrayBuffer());
  buffers.set(entry.path, buffer);
}

function play(entry) {
  const source = ctx.createBufferSource();
  const gain = ctx.createGain();
  source.buffer = buffers.get(entry.path);
  gain.gain.value = 10 ** (entry.recommended_gain_db / 20);
  if (entry.loop) {
    source.loop = true;
    source.loopStart = entry.loop.start_frame / entry.sample_rate_hz;
    source.loopEnd = source.buffer.duration;
  }
  source.connect(gain).connect(ctx.destination);
  source.onended = () => { source.disconnect(); gain.disconnect(); };
  source.start();
  return { source, gain };
}

// 进入口腔前预载，开始游戏的点击处理函数中 resume 后播放。
const mouth = catalog.assets.find(e => e.path === "bgm/01_mouth_daylight.wav");
await preload(mouth);
// const music = play(mouth);
```

本包 BGM 均为整段循环。Web Audio 解码会适配设备采样率，`loopEnd` 直接用解码后缓冲区时长，可覆盖 48 kHz 设备。循环点以秒传入 Web Audio；清单帧号采用左闭右开区间，WAV 的 `smpl` 则记录最后一个包含的采样帧。短音效可复用已解码的缓冲区，每次触发新建一个 source。[Web Audio 解码](https://developer.mozilla.org/en-US/docs/Web/API/BaseAudioContext/decodeAudioData) · [循环终点](https://developer.mozilla.org/en-US/docs/Web/API/AudioBufferSourceNode/loopEnd)

## 离线重建与质检

在本目录执行，制作环境为 Python 3.13.13、NumPy 2.5.5、SciPy 1.18.1。orchestra.py 负责采样演奏与混音，score.py 保存配器与谱面，foley.py 保存拟音。build_audio.py 负责母带、循环标记、清单和质检。

只读核对当前母带和清单可运行

```sh
python3 -B build_audio.py --verify
```

修改配器或音色后执行下列命令会重建所有 WAV 和清单。需要保留试验版本时先在副本中重建。

```sh
python3 -B build_audio.py
python3 -B heart_suites.py  # 另需 soundfile。重建夜街、花房和两条变速伴奏
python3 -B worldline_chime.py  # 另需 FFmpeg
python3 -B build_audio.py --verify
```

新增文件时同步更新工程映射表、宣发索引及清单数量检查。用仓库同步工具分发至 Godot 并更新 source_sha256.json，再运行 Godot 导入及 test_audio_and_ghost.gd。对照游戏内混音时保持相同的主音量，避免直接比较单个母带的响度。
