# 鲸魂曲 · 数字原声带

**Whale Requiem (Original Game Soundtrack)**　·　7 首　·　12 分 06 秒

从[齿隙天光](mp3_320/01_Daylight_Through_the_Teeth.mp3)开始试听。 [中英双语导聆册](00_OST_Digital_Booklet_and_Liner_Notes.md) 收录全部曲目、调式和分段时间，也标出了三灵在追逐与海岸两曲中的出场位置。

## 发行文件

| 内容 | 位置 | 用途 |
|---|---|---|
| 7 首 FLAC | [flac_lossless](flac_lossless/) | 44,100 Hz、16-bit、立体声无损母带，FLAC 压缩级别 8 |
| 7 首 MP3 | [mp3_320](mp3_320/) | 同一 PCM 母带编码，320 kbps CBR，ID3v2.3 |
| 正方形封面 | [3000 × 3000 PNG](cover/WhaleRequiem_OST_Cover_3000x3000.png) | 8-bit RGB；鲸骨主画面按比例裁切，原海报的中英文字标另行排版 |
| 标签封面 | [600 × 600 JPEG](cover/cover_600x600.jpg) | 14 个音频文件均内嵌同一张正面封套 |
| 发行与质检清单 | [album_manifest.json](album_manifest.json) | 曲序、曲内时间、母带 PCM 与成品 SHA-256、各格式独立实测值 |

Steam Soundtrack 的标准音频 depot 使用 MP3，高品质可选 depot 使用 FLAC。文件名前两位是播放顺序。专辑名、曲名、艺术家、专辑艺术家、年份、流派与曲号已写入两个版本。发行署名采用项目名 **Whale Requiem**，年份为 **2026**。 [Steamworks 原声带指南](https://partner.steamgames.com/doc/store/application/soundtrackapp?l=english)

Bandcamp 上传七首 FLAC 和 3000 像素方形封面。导聆册中的中英文曲名与时间可直接用于专辑简介和试听章节。 [Bandcamp 音频上传要求](https://get.bandcamp.help/en/articles/15263088-how-do-i-upload-music) · [Bandcamp 封面要求](https://get.bandcamp.help/en/articles/15263106-bandcamp-design-tutorial)

## 离线构建与验证

在本目录运行。本机环境为系统 Python 3.9.6、NumPy 2.0.2、SciPy 1.13.1、Pillow 11.3.0、FFmpeg / ffprobe 8.1.2。FFmpeg 需要带 libmp3lame 和 ebur128 真峰值测量支持。

```sh
/usr/bin/python3 -B validate_ost_album.py
/usr/bin/python3 -B build_ost_album.py
```

第一条独立回读发行包，第二条从乐谱重建。合成器包含全部音色、固定随机种子、七份编曲和封面排版。重建封面时读取上一级项目的 `美术参考资产包/06_WhaleRequiem_鲸魂曲_像素主视觉封面海报.png`。构建临时 WAV 和待检成品写在本目录的临时子目录，14 个文件通过质检后替换发行文件。本机两次完整渲染的七份 FLAC、七份 MP3、两份封面与 JSON 清单均逐字节一致。

乐谱以四分音符和小节定位事件，每个声部独立设置音域、起音、声像和释放。房间反射顺时间衰减。混音先以 EBU R128 积分响度求增益，对孤立峰值使用平滑软拐点，再量化到有符号 16-bit PCM，回测至 −14.0 LUFS-I 附近。两个发行版本共用此次量化所得的母带。

## 质检读数

FLAC 与 MP3 均直接解码后送入 FFmpeg 的 `ebur128=peak=true`。下表为发行文件的实测值，积分响度和真峰值均显示至 0.1。完整每轨测量还包含响度范围、采样峰值、削波计数与边缘波形统计。

| # | FLAC · LUFS-I | FLAC · dBTP | MP3 · LUFS-I | MP3 · dBTP |
|---|---:|---:|---:|---:|
| 01 | −14.0 | −2.5 | −14.0 | −2.5 |
| 02 | −14.0 | −2.2 | −14.0 | −2.2 |
| 03 | −14.0 | −3.3 | −14.0 | −3.3 |
| 04 | −14.0 | −2.1 | −14.0 | −2.1 |
| 05 | −14.0 | −2.2 | −14.0 | −2.2 |
| 06 | −14.0 | −2.4 | −14.0 | −2.4 |
| 07 | −14.0 | −2.5 | −14.0 | −2.5 |

验证器逐首检查编码、采样率、声道、时长、解码后的精确帧数、标签和封面原始字节。它还直接统计浮点解码波形的满量程样本，检查两声道首末采样、首尾 10 ms 的最大相邻跳变及 50 ms 的 RMS。FLAC 解码后的交错 PCM 必须与编码前母带的 SHA-256 一致。整目录按文件实际字节求和，以十进制 65 MB 为交付上限。
