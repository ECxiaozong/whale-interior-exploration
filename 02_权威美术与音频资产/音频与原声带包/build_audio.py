#!/usr/bin/env python3
"""Offline score, Foley synthesizer and on-disk verifier for Whale Requiem."""
import argparse
import hashlib
import json
import math
import struct
import tempfile
import wave
from pathlib import Path

import numpy as np
from scipy import signal

from score import SCORES, render_music
from foley import render_cue, EXTRA

ROOT = Path(__file__).resolve().parent
SR = 44100
BGM_LUFS = -20.0
SFX_PEAK = 23197  # -3.00 dBFS at signed PCM16 scale
# The softer movement cues were mixed at lower peaks for repeated playback.
MOVEMENT_PEAKS = {
    'hippo_step_bone': 19400,
    'hippo_step_flesh': 19000,
    'hippo_jump': 20200,
    'hippo_land': 21900,
    'hippo_push_box': 20200,
}



def edge(t, attack, release):
    ramp = np.minimum(1, t/attack)
    return np.sin(np.pi/2*ramp)**2 * np.sin(np.pi/2*np.minimum(1,(t[-1]-t)/release))**2


# Stem, design/use, gameplay event, player trim dB, tonal center (None for Foley).
CUES = [
    ("hippo_step_bone","硬骨脚步 · 小爪碰骨的双击","硬骨表面步态落足帧，每步一次",-14,None),
    ("hippo_step_flesh","软肉脚步 · 低软挤压","肉壁地面步态落足帧，每步一次",-13,None),
    ("hippo_jump","起跳 · 弹起的脚垫和短气流","本体成功起跳的离地帧",-13,None),
    ("hippo_land","落地 · 脚垫与地腔回响","空中转接地的首帧",-12,None),
    ("hippo_push_box","推箱 · 粗糙边缘断续摩擦","推力实际造成箱子位移时按推步触发",-14,None),
    ("hippo_hurt","受伤 · 短促吸气与低撞击","普通受伤结算时一次；河豚扎刺使用专用音",-7,None),
    ("hippo_death","死亡 · 下落的弦音与远涌","生命归零或致命挤压进入复活流程",-6,"D 小调"),
    ("hippo_eat_orange","吃橘子 · 橘皮脆裂与汁水","确认吃掉一颗橘子、成功消耗时一次",-8,None),
    ("shrimp_shoot_air","对空虾光 · 脆泡与闪光","有效射击落空并产生空气反冲",-12,None),
    ("shrimp_shoot_hard","硬面反冲 · 爆裂与骨腔低频冲击","命中硬实体同帧起音，游戏侧执行两帧顿帧，音频继续",-9,None),
    ("shrimp_shoot_soft_muffled","软肉吸能 · 短促棉闷声","虾击软肉判定成立",-11,None),
    ("shrimp_shoot_water","水下射击 · 液下闷爆与上浮泡群","清水中射击的介质反馈",-11,None),
    ("shrimp_break_rock","碎岩 · 裂纹、碎片与落石","脆岩破碎状态提交时一次",-10,None),
    ("shrimp_ignite_candle","点烛 · 火花擦亮和小焰颤鸣","虾光使一支未点燃的蜡烛亮起",-10,None),
    ("puffer_inflate","鼓起 · 气囊扩张与扣紧","E 切换成功进入河豚形态",-9,None),
    ("puffer_deflate","收起 · 降调放气","E 切换成功退出河豚形态",-10,None),
    ("puffer_wind_float","乘风 · 掠过肋管的气柱泛音","鼓起后进入有效上升气流时一次",-13,None),
    ("puffer_spike_poke","轻扎 · 尖刺触点与细小漏气","河豚碰鱼骨刺且实际扣半心时一次",-8,None),
    ("puffer_water_breach","深潜破水 · 上涌、破面与水滴","河豚由深水被动上浮并冲破水面",-9,None),
    ("octo_hat_pop","小章鱼帽 · 弹出与抖腕","按住 Shift 成功唤出章鱼帽的首帧",-10,None),
    ("octo_suction_attach","吸牢 · 真空吸盘短鸣","首次吸附粗糙表面或可吸物成功",-9,None),
    ("octo_suction_climb","攀爬 · 交替换腕","扒墙或倒吊移动的换腕动画事件",-13,None),
    ("octo_slip_mucus","滑脱 · 粘丝抻长再断开","触及粘液导致尝试附着失败或现有附着滑脱",-9,None),
    ("octo_pull_plug","轻拔 · 韧带张紧后通气","吸牢可拔轻骨刺或轻栓并成功拔出",-8,None),
    ("octo_k17_heavy_yank","K17 · 吸牢、后坐爆发、重锚脱槽","保持 Shift 吸牢重门或船锚，虾反冲使重物成功脱栓；单次组合反馈",-5,None),
    ("teeth_snap","鲸齿咬合 · 两列硬骨撞合","口腔机关完成一次闭合的接触帧",-8,None),
    ("plate_press","踏板 · 承重下沉与卡榫","压板由弹起变为压下",-10,None),
    ("plate_timer_tick","压板计时 · 短木钟","限时双压板倒数的每个计时脉冲",-12,None),
    ("gate_open","机关门 · 锁舌、轨道与限位闩","机关条件满足且门开始由关转开",-9,None),
    ("salt_dissolve","溶盐 · 细粒崩解与液面冒泡","盐块进入可溶介质并开始溶解",-11,None),
    ("altar_save_chime","祭坛存档 · 白光短吟与悬铃","与祭坛交互成功、存档回满血时一次",-11,"F 大调"),
    ("whale_ghost_roar","鲸魂低吼 · 胸腔次音与远处啸鸣","大脑突破、鲸魂苏醒或导演指定的追近演出点",-10,None),
]

CUES.extend((key,title,title,gain,None) for key,title,gain in EXTRA)


def db(value):
    return 20*math.log10(max(value,1e-15))

def loudness(y):
    """BS.1770 K-weighting, 400 ms stereo energy blocks and two-stage gating."""
    def biquad(freq,q,gain=None):
        k = math.tan(math.pi*freq/SR)
        den = 1+k/q+k*k
        a = [1,2*(k*k-1)/den,(1-k/q+k*k)/den]
        if gain is None:
            return [1,-2,1],a
        vh = 10**(gain/20)
        vb = vh**.4996667741545416
        return np.array([vh+vb*k/q+k*k,2*(k*k-vh),vh-vb*k/q+k*k])/den,a
    weighted = y
    for filt in (biquad(1681.974450955533,.7071752369554196,3.999843853973347),
                 biquad(38.13547087602444,.5003270373238773)):
        weighted = signal.lfilter(*filt,weighted,axis=0)
    cumulative = np.r_[0,np.cumsum(np.sum(weighted**2,axis=1))]
    span = round(SR*.4)
    starts = np.arange(0,len(y)-span+1,round(SR*.1))
    energies = (cumulative[starts+span]-cumulative[starts])/span
    keep = energies[energies > 10**((-70+.691)/10)]
    if not len(keep):
        return -math.inf
    keep = keep[keep > np.mean(keep)*.1]
    return -.691+10*math.log10(np.mean(keep))

def anchor_crossing(y):
    # Two millisecond local baseline correction; match tangents at both zero samples.
    # There is no whole-track fade or silence inserted in the ambience.
    width = round(SR*.002)
    d = np.arange(width)[:,None]
    weight = .5+.5*np.cos(np.pi*d/(width-1))
    velocity = (y[1]-y[-2])/3
    velocity = np.where(velocity>=0,1,-1)*np.maximum(abs(velocity),.00035)
    tangent_weight = .5+.5*np.cos(np.pi*np.clip((d-1)/12,0,1))
    for direction,segment in ((1,y[:width]),(-1,y[:-width-1:-1])):
        segment -= weight*segment[0].copy()
        segment += tangent_weight*(direction*velocity*d-segment)

def pcm_master(y, music, peak=SFX_PEAK, existing=False):
    y = y.copy()
    if music:
        y -= y.mean(axis=0)
        if not existing:
            y = np.tanh(y*.82)
            y -= y.mean(axis=0)
        anchor_crossing(y)
        y *= 10**((BGM_LUFS-loudness(y))/20)
    else:
        t = np.arange(len(y))/SR
        window = edge(t,.0015,min(.026,t[-1]/4))[:,None]
        if not existing:
            y *= window
        y -= window*y.sum(axis=0)/window.sum()
        y *= (peak/32768)/np.max(abs(y))
    y[[0,-1]] = 0
    integers = np.rint(y*32768).astype(np.int32)
    if np.abs(integers).max() >= 32767:
        raise ValueError("Master exceeds PCM headroom")
    if not music:
        # Cancel the integral quantization residual to exactly zero PCM DC.
        residual = int(integers.sum())
        candidates = np.flatnonzero((abs(integers[:,0])>2)&(abs(integers[:,0])<peak-1))
        if residual:
            selected = candidates[np.linspace(0,len(candidates)-1,abs(residual),dtype=int)]
            np.add.at(integers[:,0],selected,-int(np.sign(residual)))
    return integers.astype("<i2")

def loop_chunk(n):
    # RIFF smpl end is inclusive; application manifest uses exclusive end.
    return struct.pack("<15I",0,0,round(1e9/SR),60,0,0,0,1,0,0,0,0,n-1,0,0)

def save_wav(path, pcm, music):
    channels = pcm.shape[1]
    fmt = struct.pack("<HHIIHH",1,channels,SR,SR*channels*2,channels*2,16)
    chunks = [(b"fmt ",fmt)]
    if music:
        chunks.append((b"smpl",loop_chunk(len(pcm))))
    chunks.append((b"data",pcm.tobytes()))
    with path.open("wb") as out:
        out.write(struct.pack("<4sI4s",b"RIFF",4+sum(8+len(data) for _,data in chunks),b"WAVE"))
        for tag,data in chunks:
            out.write(struct.pack("<4sI",tag,len(data)))
            out.write(data)

def catalog():
    entries = []
    for stem,title,use,trigger,bpm,meter,bars,mode,gain in SCORES:
        n = round(SR*bars*meter*60/bpm)
        entries.append(dict(path=f"bgm/{stem}.wav", title=title, use=use, trigger=trigger,
                            bpm=bpm, meter=f"{meter}/4", bars=bars, mode=mode,
                            recommended_gain_db=gain, loop=dict(start_frame=0,end_frame_exclusive=n)))
    for stem,use,trigger,gain,mode in CUES:
        entries.append(dict(path=f"sfx/{stem}.wav",use=use,trigger=trigger,bpm=None,
                            meter=None,bars=None,mode=mode,recommended_gain_db=gain,loop=None))
    return entries

def require(condition, message):
    if not condition:
        raise ValueError(message)

def inspect_file(entry, path=None):
    path = path if path is not None else ROOT/entry["path"]
    raw = path.read_bytes()
    music = entry["loop"] is not None
    with wave.open(str(path),"rb") as inp:
        n = inp.getnframes()
        channels = inp.getnchannels()
        require((inp.getframerate(),inp.getsampwidth(),inp.getcomptype(),channels)==
                (SR,2,"NONE",2 if music else 1),"unexpected PCM format")
        payload = inp.readframes(n)
    require(len(payload)==2*channels*n,"truncated PCM")
    require(raw[:4]==b"RIFF" and raw[8:12]==b"WAVE" and
            struct.unpack_from("<I",raw,4)[0]==len(raw)-8,"invalid RIFF extent")
    chunks = {}
    pos = 12
    while pos+8<=len(raw):
        tag,size = struct.unpack_from("<4sI",raw,pos)
        chunks[tag] = (pos+8,size)
        pos += 8+size+(size%2)
    require(pos==len(raw),"bad RIFF chunk layout")
    p = np.frombuffer(payload,dtype="<i2").reshape(n,channels).astype(np.int32)
    y = p/32768
    peak = np.max(abs(p))
    rms = np.sqrt(np.mean(y*y))
    tp = np.max(abs(signal.resample_poly(y,4,1,axis=0,window=("kaiser",8.6))))
    require(0.01<rms and 0<peak<32767 and tp<1,"silence or clipping")
    require(np.all(p[[0,-1]]==0),"nonzero endpoints")
    metrics = dict(sample_peak_dbfs=round(db(peak/32768),3),rms_dbfs=round(db(rms),3),
                   true_peak_4x_dbtp=round(db(tp),3),dc_max_abs_lsb=round(float(np.max(abs(p.mean(axis=0)))),6))
    if music:
        bpm,bars = entry["bpm"],entry["bars"]
        beats = bars*int(entry["meter"].split("/")[0])
        require(60<=n/SR<=120 and n==entry["loop"]["end_frame_exclusive"] and
                abs(n*bpm-beats*60*SR)==0,"loop not exactly on beat grid")
        offset,size = chunks[b"smpl"]
        require(size==60 and raw[offset:offset+size]==loop_chunk(n),"incorrect sampler loop")
        integrated = loudness(y)
        require(abs(integrated-BGM_LUFS)<.12,"music loudness off target")
        require(np.max(abs(p.mean(axis=0)))<2,"excess DC")
        # Triple junction: last incoming step, seam jump, first outgoing step.
        # With both endpoints at zero the two exterior slopes must keep direction.
        incoming,outgoing = p[-1]-p[-2],p[1]-p[0]
        require(np.all(incoming*outgoing>0) and np.max(abs(incoming-outgoing))<=6,
                "loop crossing direction or tangent mismatch")
        width = round(.025*SR)
        margin = np.r_[y[-width:],y[:width]]
        seam_rms = np.sqrt(np.mean(margin**2))
        require(seam_rms>rms*.15,"gap across seam")
        metrics.update(integrated_lufs=round(integrated,3),seam_jump_lsb=int(np.max(abs(p[-1]-p[0]))),
                       seam_slope_difference_lsb=int(np.max(abs(incoming-outgoing))),
                       seam_window_rms_dbfs=round(db(seam_rms),3))
    else:
        target_peak = MOVEMENT_PEAKS.get(path.stem, SFX_PEAK)
        require(b"smpl" not in chunks and peak==target_peak and int(p.sum())==0,
                "SFX peak normalization, DC or loop mismatch")
    return dict(frames=n,duration_s=round(n/SR,9),channels=channels,
                sample_rate_hz=SR,encoding="PCM_S16LE",sha256=hashlib.sha256(raw).hexdigest(),qc=metrics)

def finish_master(entry, path):
    music = entry["loop"] is not None
    peak = MOVEMENT_PEAKS.get(path.stem)
    if not music and peak is None:
        return inspect_file(entry)
    try:
        return inspect_file(entry)
    except (ValueError, KeyError):
        pass
    with wave.open(str(path),"rb") as inp:
        channels = inp.getnchannels()
        require((inp.getframerate(),inp.getsampwidth(),inp.getcomptype(),channels)==
                (SR,2,"NONE",2 if music else 1),"unexpected PCM format")
        frames = inp.getnframes()
        samples = np.frombuffer(inp.readframes(frames),dtype="<i2").reshape(frames,channels)
    pcm = pcm_master(samples/32768,music,peak or SFX_PEAK,existing=True)
    with tempfile.TemporaryDirectory(dir=ROOT,prefix=".audio-master-") as directory:
        staged = Path(directory)/path.name
        save_wav(staged,pcm,music)
        info = inspect_file(entry,staged)
        staged.replace(path)
    return info

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--verify",action="store_true",help="verify shipped WAVs and manifest without writing")
    modes.add_argument("--finish-masters",action="store_true",help="finish the shipped mixes without resynthesizing")
    args = parser.parse_args()
    expected = catalog()
    manifest_path = ROOT/"audio_manifest.json"
    if args.verify:
        doc = json.loads(manifest_path.read_text(encoding="utf-8"))
        require(len(doc["assets"])==len(expected),"stale manifest count")
    for index,entry in enumerate(expected):
        path = ROOT/entry["path"]
        try:
            if args.finish_masters:
                info = finish_master(entry,path)
            elif args.verify:
                info = inspect_file(entry)
            else:
                path.parent.mkdir(exist_ok=True)
                music = entry["loop"] is not None
                y = render_music(index) if music else render_cue(path.stem)
                save_wav(path,pcm_master(y,music,MOVEMENT_PEAKS.get(path.stem,SFX_PEAK)),music)
                info = inspect_file(entry)
            entry.update(info)
            if args.verify:
                stored = doc["assets"][index]
                # Hash and integer fields are exact; allow a tiny DSP library tolerance.
                require({k:v for k,v in entry.items() if k!="qc"}==
                        {k:v for k,v in stored.items() if k!="qc"},"manifest or checksum mismatch")
                require(entry["qc"].keys()==stored["qc"].keys() and
                        all(abs(v-stored["qc"][k])<=.002 for k,v in entry["qc"].items()),"QC mismatch")
            print(f"OK  {entry['path']:40} {info['duration_s']:7.3f} s  {info['qc']['sample_peak_dbfs']:7.3f} dBFS",flush=True)
        except Exception as exc:
            raise RuntimeError(f"{path.name}: {exc}") from exc
    # Indexed performance bank, generated independently by clam_score.py.
    bank = "heart/clam.wav"
    with wave.open(str(ROOT / bank), "rb") as stream:
        require((stream.getnframes(), stream.getframerate(), stream.getnchannels(), stream.getsampwidth()) ==
                (99 * 22050, 22050, 2, 2), "clam PCM slots")
    require({p.relative_to(ROOT).as_posix() for p in ROOT.rglob("*.wav")}==
            {e["path"] for e in expected} | {bank},"unexpected WAV inventory")
    require(len({e["sha256"] for e in expected})==len(expected),"duplicate WAV content")
    if not args.verify:
        doc = dict(title="鲸魂曲 · Whale Requiem",audio_format="44.1 kHz / 16-bit little-endian linear PCM",
                   loop_convention="Frames per channel, [start_frame, end_frame_exclusive); null = one-shot.",
                   gain_convention="Playback trim in dB relative to unity; stored level is measured under qc.",
                   null_convention="Free-time cues have null bpm, meter and bars. Untuned Foley has null mode.",
                   integration_guide="README.md",assets=expected)
        manifest_path.write_text(json.dumps(doc,ensure_ascii=False,indent=2,allow_nan=False)+"\n",encoding="utf-8")
    print(f"PASS  {len(SCORES)} music loops + {len(CUES)} one-shots = {len(expected)} WAV")

if __name__=="__main__":
    main()
