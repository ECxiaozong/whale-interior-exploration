# 鲸魂曲 · Whale Requiem

游戏原声与交互音效。六首区域配乐共 **3 分 06.8 秒**，均可从头至尾循环。32 个交互音效按游戏事件单次触发。所有 WAV 都是 44,100 Hz、16-bit 有符号线性 PCM，配乐为立体声，音效为单声道。

## 六幕试听与循环

| 幕 | 曲目 | 速度与结构 | 时长 | 听觉线索 |
|---|---|---|---:|---|
| 口腔 | [齿隙天光](bgm/01_mouth_daylight.wav) | 72 BPM · 3/4 × 12 | 30 s | A–C–G–F 四音呼唤落在毛毡琴般的柔音上，第二小节留出回望齿隙的空间。 |
| 胃囊 | [酸池滴漏](bgm/02_stomach_acid_drip.wav) | 64 BPM · 4/4 × 8 | 30 s | D 低音持续，降 E 贴近主音。左右错落的液滴和偏拍低鼓让祭坛周围渐显异样。 |
| 肺气道 | [肋间的风](bgm/03_lung_wind_chime.wav) | 50 BPM · 3/4 × 8 | 28.8 s | 长气流托起 G 利底亚和弦，清亮的升 C 与管音轮流浮出。 |
| 心脏 | [第二声心跳](bgm/04_heart_pulse_chamber.wav) | 96 BPM · 4/4 × 12 | 30 s | 每两拍有一组主搏与副搏。中段缩短脉冲音符，弦音在收缩间隙抬升。 |
| 大脑 | [镜下有梦](bgm/05_brain_mirror_dream.wav) | 75 BPM · 4/4 × 10 | 32 s | 右侧玻璃琴先发声，左侧低八度倒影反向运动、倒放起音，局部再偏移半音。 |
| 倒放归途 | [逆潮安魂曲](bgm/06_requiem_whale_chase.wav) | 145 BPM · 3/4 × 29 | 36 s | 口腔的四音动机进入 D 小调。三个八小节段落逐次加声部、抬高八度，最后五小节收回属和声，接回追逐首拍。 |

全曲以四分音符计 BPM。延音、跨小节起音、房间反射和节拍回声均环绕到同一采样缓冲区。文件在末拍与下一轮第一拍之间对齐，响度统一为 −18.0 LUFS-I。场景切换可用两个播放器短暂交叉淡化，同一首曲内部由播放器原生循环。

## 交互音与接线

[音效目录](sfx/) 按角色或机关命名。[元数据清单](audio_manifest.json) 的每条记录都给出相对路径、用途、游戏触发条件、建议播放增益、时长、帧数、声道数、BPM、调式和循环点。自由时值音效的 BPM 为 `null`，音高滑动或噪声类拟音的调式为 `null`。所有 SFX 的文件采样峰值均为 −3.00 dBFS。建议增益是游戏播放时额外施加的 dB 值。

| 组别 | 数量 | 触发与选音 |
|---|---:|---|
| 小河马 | 8 | 硬骨与软肉按脚下材质选音。起跳、落地、推箱、受伤、死亡各由对应事件播放。吃橘子的两口脆响后跟随上行 F 大调和弦，对应回复一心。 |
| 手枪虾 | 6 | 开枪按接触材质与介质选空气、硬实体、软肉或水下音。硬命中首帧起音，游戏逻辑执行两帧顿帧，音频尾响连续播放。破岩和点烛各有一次状态反馈。 |
| 河豚 | 5 | 鼓起、收起、进入气流和深潜破水分别触发。鱼骨刺实际扣半心时用专用轻扎漏气音，避免同时叠普通受伤声。乘风音仅在入风事件播放一次。 |
| 章鱼 | 6 | 帽子弹出、吸牢、换腕、粘液滑脱、拔轻栓各有独立音。K17 成功使用组合音，其中已写入吸盘、后坐力和重锚余振，可替代该次普通虾击与拔栓声。 |
| 机关与世界 | 7 | 牙齿闭合、压板按下、倒数、开门、溶盐、祭坛存档、鲸魂低吼分别触发。祭坛白光短吟跟随存档回满血事件。鲸魂低吼跟随苏醒或追近演出，头部命中另走伤害判定。 |

## Godot 4

1. 将本包的 `bgm/`、`sfx/` 和 `audio_manifest.json` 放入项目资源目录，例如 `res://audio/`。
2. 选中六首 BGM，在 Import 中使用 **PCM (Uncompressed)**，保留原采样率和立体声，关闭 Force 8 Bit、Edit Trim 和 Edit Normalize。将 Edit Loop Mode 设为 **Forward**，Loop Begin 填 `0`，Loop End 填 `-1`（文件末尾），点击 Reimport。32 个 SFX 采用相同 PCM 设置，Loop Mode 选 **Disabled**。[Godot WAV 导入设置](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_audio_samples.html)
3. 为音乐准备一个 `AudioStreamPlayer`，短音效用独立播放器或播放器池。将解析清单得到的条目及目标播放器传入以下函数。位置相关的机关、脚步可交给 `AudioStreamPlayer2D` 做空间定位。

```gdscript
func play_entry(player: AudioStreamPlayer, entry: Dictionary) -> void:
    player.stream = load("res://audio/" + str(entry["path"])) as AudioStreamWAV
    player.volume_db = float(entry["recommended_gain_db"])
    player.play()
```

区域音乐由 Forward 持续播放；追逐期间由终幕曲接管音乐层，越过旧区域边界时保留当前播放器。WAV 内另带标准 RIFF `smpl` 块，供支持采样循环标记的编辑器读取。[Godot AudioStreamWAV](https://docs.godotengine.org/en/stable/classes/class_audiostreamwav.html)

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

在本目录运行。依赖 Python 3、NumPy 和 SciPy。本次制作使用 Python 3.9.6、NumPy 2.0.2、SciPy 1.13.1，脚本内含乐谱、音色、固定随机种子及拟音时序，全部声音由本地合成。

```sh
/usr/bin/python3 -B build_audio.py --verify
/usr/bin/python3 -B build_audio.py
```

第一条只读回现有 WAV，核对 38 个文件的格式、长度、清单、SHA-256、有效电平和 4 倍过采样真峰值。对 SFX 另查精确采样峰值及整数采样总和；对 BGM 另查整小节总帧数、双声道两端零值、跨零方向、相邻斜率、接缝前后 50 ms 能量和内嵌循环标记。第二条重建全部 WAV，回读通过后重写清单。在其他机器上可将解释器替换为已安装依赖的 Python。

本次交付 **38/38 通过**。六首 BGM 双声道接缝跳变与两侧斜率差均为 **0 LSB**；32 个 SFX 的整数采样均值均为 **0**。全包最高 4 倍过采样真峰值为 **−2.75 dBTP**。FFmpeg 已独立解码全部文件，并以 EBU R128 复测六曲，六首均为 **−18.0 LUFS-I**。每个文件的测量值见清单中的 `qc`。游戏场景中的叠音平衡和触发时机仍需结合实机演出试听。
