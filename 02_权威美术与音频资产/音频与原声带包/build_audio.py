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

ROOT = Path(__file__).resolve().parent
SR = 44100
TAU = 2 * np.pi
BGM_LUFS = -18.0
SFX_PEAK = 23197  # -3.00 dBFS at signed PCM16 scale
# The softer movement cues were mixed at lower peaks for repeated playback.
MOVEMENT_PEAKS = {
    'hippo_step_bone': 9175,
    'hippo_step_flesh': 8519,
    'hippo_jump': 9830,
    'hippo_land': 12451,
    'hippo_push_box': 9830,
}

# File stem, title, use, trigger, quarter-note BPM, meter numerator, bars, mode, gain.
SCORES = [
    ("01_mouth_daylight", "齿隙天光", "口腔起点 · 温暖中留一点孤独", "首次进入口腔及追逐前回访", 72, 3, 12, "F 大调", -6),
    ("02_stomach_acid_drip", "酸池滴漏", "胃囊 · 祭坛旁的湿脉冲", "进入胃囊探索区", 64, 4, 8, "D 弗里吉亚", -6),
    ("03_lung_wind_chime", "肋间的风", "肺气道 · 呼吸与悬空的余音", "进入肺与气道探索区", 50, 3, 8, "G 利底亚", -6),
    ("04_heart_pulse_chamber", "第二声心跳", "心脏走廊 · 动脉收缩与献祭壁画", "进入心脏走廊", 96, 4, 12, "C 小调", -6),
    ("05_brain_mirror_dream", "镜下有梦", "大脑镜像 · 美梦和腐化支点同时显现", "进入镜像区至突破大脑前", 75, 4, 10, "D 多利亚，镜下半音染色", -6),
    ("06_requiem_whale_chase", "逆潮安魂曲", "倒放归途 · 鲸魂苏醒、三灵断后、重见天光", "突破大脑触发追逐时接管区域音乐，逃出鲸口时淡出", 145, 3, 29, "D 和声小调，含自然小调经过音", -6),
]

# Bass MIDI note, followed by an independently voiced upper chord.
MOUTH = [(41,(57,60,64)),(40,(55,60,64)),(38,(53,57,60)),(34,(53,57,62)),
         (43,(55,58,62)),(36,(55,58,64)),(41,(53,57,60)),(45,(55,60,64)),
         (38,(53,57,65)),(34,(53,60,62)),(36,(55,58,62)),(36,(52,55,62))]
STOMACH = [(38,(53,57,63)),(38,(51,55,58)),(39,(55,58,65)),(36,(51,55,62)),
           (38,(53,57,60)),(43,(53,58,63)),(39,(55,58,62)),(38,(51,57,62))]
LUNG = [(43,(59,66,69)),(45,(61,64,71)),(42,(57,62,66)),(40,(55,62,66)),
        (43,(57,61,66)),(47,(59,62,69)),(45,(61,64,67)),(38,(57,64,67))]
HEART = [(36,(55,60,63)),(36,(55,58,62)),(32,(55,60,63)),(31,(53,58,62)),
         (36,(55,60,67)),(39,(55,58,63)),(41,(53,56,63)),(31,(55,59,65)),
         (32,(56,60,67)),(34,(53,58,65)),(31,(55,60,62)),(31,(53,59,62))]
MIRROR = [(38,(57,60,64)),(43,(55,59,64)),(41,(57,60,67)),(40,(55,59,62)),
          (38,(53,57,64)),(35,(53,57,62)),(43,(55,59,65)),(45,(55,60,64)),
          (40,(55,59,65)),(38,(57,60,64))]
CHASE = [(38,(53,57,62)),(34,(53,58,62)),(41,(53,57,60)),(33,(52,57,61)),
         (38,(53,57,62)),(31,(55,58,62)),(34,(53,58,65)),(33,(52,55,61))]

def clock(seconds):
    return np.arange(max(2, round(seconds * SR))) / SR

def hz(note):
    return 440 * 2 ** ((note - 69) / 12)

def edge(t, attack, release):
    def ramp(x):
        return 0.5 - 0.5 * np.cos(np.pi * np.clip(x, 0, 1))
    return ramp(t / attack) * ramp((t[-1] - t) / release)

def noise(t, rng, lo, hi):
    sos = signal.butter(2, (lo, hi), btype="bandpass", fs=SR, output="sos")
    y = signal.sosfilt(sos, rng.standard_normal(len(t) + 2048))[2048:]
    return y / max(1e-9, np.sqrt(np.mean(y*y)))

def sine(phase):
    return np.sin(TAU * phase)

def instrument(note, seconds, voice):
    t = clock(seconds)
    f = hz(note)
    p = f*t
    if voice == "felt":
        body = sine(p) + .38*sine(2*p)*np.exp(-4*t) + .17*sine(3*p)*np.exp(-8*t)
        return body * np.exp(-2.1*t) * edge(t,.009,.09)
    if voice == "glass":
        return (sine(p + .12*np.exp(-2.6*t)*sine(2.01*p)) + .24*sine(3.002*p)*np.exp(-2*t)
                + .09*sine(5.41*p)*np.exp(-4*t)) * np.exp(-1.65*t)*edge(t,.006,.18)
    if voice == "chip":
        p = p + .13*t*sine(4.6*t)
        # Additive narrow pulse; finite harmonics keep high notes clean.
        y = sum(np.sin(np.pi*k*.32) / k * sine(k*p) for k in range(1,8))
        return y*(.42+.58*np.exp(-5*t))*edge(t,.014,min(.11,seconds/3))
    if voice == "reed":
        p = p + .13*np.minimum(t,.4)*sine(4.1*t)
        return (sine(p)+.27*sine(3*p)+.09*sine(5*p)) * edge(t,.09,.16)
    if voice == "strings":
        p = p + .033*sine(4.85*t)
        y = sum((sine(k*p)+.7*sine(k*1.0019*p))/(k**1.35) for k in range(1,7))
        return y * edge(t,min(.24,seconds*.28),min(.24,seconds*.33))
    if voice == "pad":
        return (.65*sine(p)+.34*sine(p*1.0016+.08)+.17*sine(2*p)
                + .08*sine(3*p)*(.6+.4*sine(.42*t))) * edge(t,.43,.52)
    if voice == "bass":
        return (sine(p)+.26*sine(2*p)+.12*sine(3*p)*np.exp(-4*t)) * (.62+.38*np.exp(-4*t))*edge(t,.018,min(.13,seconds/3))
    raise ValueError(voice)

def bend(t, start, end):
    """Phase of an exponential pitch glide, in cycles."""
    k = math.log(end/start)/t[-1]
    return start*t if abs(k)<1e-10 else start*np.expm1(k*t)/k

def drum(kind, rng):
    seconds, start, end, decay = {
        "lub":(.28,96,42,15), "dub":(.19,121,52,22), "kick":(.23,139,45,17),
        "rim":(.19,420,163,26), "tick":(.082,2300,1350,58), "drop":(.38,440,800,13),
        "snare":(.19,220,106,22), "wash":(.45,850,430,8)
    }[kind]
    t = clock(seconds)
    p = bend(t,start,end)
    body = sine(p) + .22*sine(2*p)
    if kind in ("tick","snare","wash","rim"):
        lo,hi = (2800,8800) if kind in ("wash","tick") else (650,5100)
        body = .25*body + .58*noise(t,rng,lo,hi)
    return body*np.exp(-decay*t)*edge(t,.002,.018)

class AlbumTrack:
    def __init__(self, spec, seed):
        _,_,_,_,bpm,self.meter,self.bars,_,_ = spec
        self.beat = 60/bpm
        self.frames = round(SR*self.bars*self.meter*self.beat)
        self.mix = np.zeros((self.frames,2))
        self.rng = np.random.default_rng(seed)
        self.bar = 0

    def add(self, beat, y, level, pan):
        at = round((self.bar*self.meter+beat)*self.beat*SR) % self.frames
        y = y[:,None] * (level*np.array([math.cos((pan+1)*math.pi/4), math.sin((pan+1)*math.pi/4)]))
        cut = min(len(y),self.frames-at)
        self.mix[at:at+cut] += y[:cut]
        self.mix[:len(y)-cut] += y[cut:]

    def note(self, at, pitch, beats, voice, level, pan=0):
        self.add(at,instrument(pitch,beats*self.beat,voice),level,pan)

    def hit(self, at, kind, level, pan=0):
        self.add(at,drum(kind,self.rng),level,pan)

    def harmony(self, chord, level):
        for i,n in enumerate(chord):
            self.note(-.24+i*.035,n,self.meter+.65,"pad",level,(-.62,.23,.58)[i])

    def line(self, events, voice, level, pan):
        for at,pitch,duration in events:
            self.note(at,pitch,duration,voice,level,pan)

    def ocean(self, tonic, act):
        # Periodic filtered water, stereo breathing and an integer-cycle deep drone.
        t = np.arange(self.frames)/SR
        period = self.frames/SR
        for ch in range(2):
            raw = self.rng.standard_normal(self.frames)
            sos = signal.butter(2,(80 if act==2 else 36,1150 if act==2 else 450),
                                btype="bandpass",fs=SR,output="sos")
            bed = signal.sosfilt(sos,np.r_[raw[-SR:],raw])[SR:]
            breath = (.52+.42*sine((3 if act==2 else 2)*t/period+ch*.04))**2
            phase = round(hz(tonic)*period)*t/period + .045*sine(t/period)
            self.mix[:,ch] += (.074 if act==2 else .038)*bed/np.std(bed)*(.2+breath)
            self.mix[:,ch] += .08*(sine(phase)+.21*sine(2*phase))*(.76+.22*sine(2*t/period))

    def room(self, act):
        # Reflections and tempo echo wrap around the same sample ring as note releases.
        dry = self.mix.copy()
        for delay,level,swap in ((.027,.10,False),(.049,.08,True),(.077,.062,False),
                                 (.119,.045,True),(.173,.035,False),(.211,.026,True),
                                 (self.beat*.75,.11 if act in (0,2,4) else .055,True),
                                 (self.beat*1.5,.048,False)):
            reflection = dry[:,::-1] if swap else dry
            self.mix += level*np.roll(reflection,round(delay*SR),axis=0)

def mouth(s,b):
    root,ch = MOUTH[b]
    s.harmony(ch,.125)
    s.note(0,root,2.4,"bass",.31)
    for at,i in ((.8,0),(1.55,1),(2.35,2)):
        s.note(at,ch[i]+(12 if b in (6,7,8,9) else 0),1.18,"felt",.19,-.36)
    # A four-note call (A C G F), answered across two measures.
    phrases = [
        [(0,69,1.25),(1.5,72,.78),(2.5,67,.5)],[(0,65,1.75),(2.25,67,.52)],
        [(0,69,1),(1.25,65,.6),(2,64,.85)],[(.35,62,2.15)],
        [(0,67,.85),(1,70,.85),(2.25,69,.55)],[(0,67,1.6),(2,64,.85)],
        [(.25,69,.75),(1.25,72,1),(2.5,77,.48)],[(0,76,1.55),(2,72,.85)],
        [(0,74,1.2),(1.5,69,.7),(2.35,65,.58)],[(0,70,1.6),(2,69,.75)],
        [(0,67,1),(1.25,62,.6),(2,64,.9)],[(.1,67,1.65),(2.5,64,.42)]]
    s.line(phrases[b],"felt",.53,.12)
    # Quiet pulse doubling on the opening note gives the mallet a handheld-console edge.
    at,pitch,duration = phrases[b][0]
    s.note(at,pitch,min(.63,duration),"chip",.115,.09)
    if b%3==2:
        s.note(1.82,ch[-1]+12,1.5,"glass",.105,.56)

def stomach(s,b):
    root,ch = STOMACH[b]
    s.harmony(ch,.095)
    for at,dur in ((0,1.25),(1.65,.42),(2.73,.78)):
        s.note(at,root+(12 if at==1.65 else 0),dur,"bass",.35,-.08)
    for at,vel in ((0,.52),(2.65,.32),(3.45,.14)):
        s.hit(at,"lub",vel)
    for i,at in enumerate((.72,2.23,3.74) if b%2==0 else (.47,1.9,3.12)):
        s.hit(at,"drop",(.22,.12,.16)[i],(-.58,.45,.08)[i])
    pitch = (69,67,70,67,72,70,67,63)[b]
    s.note(.48 if b%2==0 else 1.24,pitch,1.4,"reed",.24,.14)
    s.note(2.5,pitch+(1 if b in (0,4) else -2),.65,"glass",.18,-.42)
    if b in (3,7):
        s.note(3.42,63,.53,"chip",.16,.38)

def lung(s,b):
    root,ch = LUNG[b]
    s.harmony(ch,.13)
    s.note(-.1,root,3.2,"pad",.34,-.08)
    phrase = [[(0,78,1.6),(2.2,81,.7)],[(.25,83,2.2)],[(.55,81,1.15),(2,78,.75)],
              [(.1,74,1.9)],[(.35,78,.82),(1.42,85,1.15)],[(.42,83,1.7),(2.45,81,.5)],
              [(0,76,1.32),(1.75,73,.92)],[(.16,74,2.08)]][b]
    s.line(phrase,"glass",.36,.29)
    if b in (1,3,5,7):
        s.note(2.28,ch[1]+12,.53,"chip",.118,-.24)
    s.note(1.15,ch[1],1.7,"reed",.18,-.4)
    if b%2==0:
        s.note(2.5,ch[0]+12,1.1,"felt",.17,-.52)
    for j in range(3):
        s.note(.55+j*.74,ch[j],.5,"felt",.10,.48-j*.18)

def heart(s,b):
    root,ch = HEART[b]
    s.harmony(ch,.079)
    for at in (0,2):
        s.hit(at,"lub",.86)
        s.hit(at+.44,"dub",.62)
        s.note(at+.05,root,1.35,"bass",.31)
    for j,pitch in enumerate(ch):
        s.note(.58+j*.045,pitch,2.9,"strings",.112,(-.55,.23,.63)[j])
    arch = (67,65,63,62,67,70,68,67,72,70,67,62)
    s.note(.82 if b%2==0 else .28,arch[b],1.34 if b%2==0 else 2.5,"reed",.29,.1)
    for at in ((2.75,3.25,3.75) if 4<=b<=9 else (3.5,)):
        s.note(at,ch[(int(4*at)+b)%3]+12,.24,"chip",.15,-.30)

def mirror(s,b):
    root,ch = MIRROR[b]
    s.harmony(ch,.135)
    s.note(.15,root,3.3,"pad",.30)
    phrases = [(74,77,81,76),(76,79,83,78),(77,81,84,79),(76,79,83,74),
               (74,77,81,83),(77,76,72,71),(79,83,81,77),(81,84,79,76),
               (76,79,77,74),(77,76,72,69)]
    for j,(at,n) in enumerate(zip((.12,.94,1.72,2.76),phrases[b])):
        s.note(at,n,1.15,"glass",.30 if j==0 else .245,.37)
        # Reflection around D5, then displaced an octave into the lower register.
        inv = 2*74-n-12
        if b in (4,5,8) and j==2:
            inv -= 1
        y = instrument(inv,1.1*s.beat,"felt")[::-1]
        s.add(at+.22,y,.22,-.48)
    if b%2:
        s.note(3.23,ch[0]+12,.65,"chip",.12,-.05)

def chase(s,b):
    # 8 + 8 + 8 + 5 bars. The last five recall the companions, then lead back to D.
    root,ch = CHASE[b%8] if b<24 else [CHASE[k] for k in (0,5,1,7,7)][b-24]
    s.harmony(ch,.066)
    for at in (0,1.5):
        s.hit(at,"kick",.68 if at==0 else .45)
    s.hit(2 if b%2==0 else 1,"snare",.42,.08)
    if b in (7,15,23,28):
        for at in (2.25,2.5,2.75):
            s.hit(at,"snare",.17+(at-2)*.22,-.16)
    for j in range(6):
        s.hit(j*.5,"tick",.17 if j%2 else .105,.40*(-1)**j)
        s.note(j*.5,root+(12 if j in (2,5) else 0),.39,"bass",.38 if j%3==0 else .26)
    arp = (0,1,2,1,0,2) if (b//8)%2==0 else (2,1,0,2,1,0)
    for j,i in enumerate(arp):
        s.note(.02+j*.5,ch[i]+(12 if 8<=b<24 else 0),.37,"chip",.17,-.45)
    pitches = [(69,72,67),(65,65,67),(69,72,77),(76,73,69),
               (74,72,69),(70,67,65),(70,74,77),(76,73,69)][b%8]
    if b>=24:
        pitches = [(77,76,74),(74,70,67),(77,74,70),(76,73,69),(73,76,69)][b-24]
    rhythm = ((0,.93),(1,1.25),(2.5,.48)) if b%2==0 else ((0,1.42),(1.5,.7),(2.25,.7))
    for (at,duration),n in zip(rhythm,pitches):
        n += 12 if 16<=b<24 else 0
        s.note(at,n,duration,"chip",.34,.13)
        s.note(at,n-12,duration+.10,"strings",.24,.24)
    if 8<=b<24 or b>=26:
        s.note(.25,ch[1]+12,2.15,"reed",.16,.53)
    if b in (0,8,16,24):
        s.hit(0,"wash",.28,-.38)

def render_music(index):
    s = AlbumTrack(SCORES[index], 6711+index)
    s.ocean((29,26,31,24,26,26)[index],index)
    arrange = (mouth,stomach,lung,heart,mirror,chase)[index]
    for b in range(s.bars):
        s.bar = b
        arrange(s,b)
    s.room(index)
    return s.mix

# Stem, design/use, gameplay event, player trim dB, tonal center (None for Foley).
CUES = [
    ("hippo_step_bone","硬骨脚步 · 小爪碰骨的双击","硬骨表面步态落足帧，每步一次",-14,None),
    ("hippo_step_flesh","软肉脚步 · 低软挤压","肉壁地面步态落足帧，每步一次",-13,None),
    ("hippo_jump","起跳 · 上扬的三角波","本体成功起跳的离地帧",-9,None),
    ("hippo_land","落地 · 脚垫与地腔回响","空中转接地的首帧",-10,None),
    ("hippo_push_box","推箱 · 粗糙边缘断续摩擦","推力实际造成箱子位移时按推步触发",-12,None),
    ("hippo_hurt","受伤 · 两声带颤的短叫","普通受伤结算时一次；河豚扎刺使用专用音",-7,None),
    ("hippo_death","死亡 · 下行碎音与最后一声低鸣","生命归零或致命挤压进入复活流程",-6,"D 小调"),
    ("hippo_eat_orange","吃橘子 · 两口脆响与上行回血和弦","确认吃掉一颗橘子、结算回复一心时一次",-8,"F 大调"),
    ("shrimp_shoot_air","对空虾光 · 脆泡与闪光","有效射击落空并产生空气反冲",-10,None),
    ("shrimp_shoot_hard","硬面反冲 · 爆裂与骨腔低频冲击","命中硬实体同帧起音，游戏侧执行两帧顿帧，音频继续",-6,None),
    ("shrimp_shoot_soft_muffled","软肉吸能 · 短促棉闷声","虾击软肉判定成立",-9,None),
    ("shrimp_shoot_water","水下射击 · 液下闷爆与上浮泡群","清水中射击的介质反馈",-9,None),
    ("shrimp_break_rock","碎岩 · 裂纹、碎片与落石","脆岩破碎状态提交时一次",-8,None),
    ("shrimp_ignite_candle","点烛 · 火花擦亮和小焰颤鸣","虾光使一支未点燃的蜡烛亮起",-10,None),
    ("puffer_inflate","鼓起 · 气囊扩张与扣紧","E 切换成功进入河豚形态",-9,None),
    ("puffer_deflate","收起 · 降调放气","E 切换成功退出河豚形态",-10,None),
    ("puffer_wind_float","乘风 · 掠过肋管的气柱泛音","鼓起后进入有效上升气流时一次",-13,None),
    ("puffer_spike_poke","轻扎 · 尖刺触点与细小漏气","河豚碰鱼骨刺且实际扣半心时一次",-8,None),
    ("puffer_water_breach","深潜破水 · 上涌、破面与水滴","河豚由深水被动上浮并冲破水面",-7,None),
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
    ("altar_save_chime","祭坛存档 · 白光短吟与悬铃","与祭坛交互成功、存档回满血时一次",-8,"F 大调"),
    ("whale_ghost_roar","鲸魂低吼 · 胸腔次音与远处啸鸣","大脑突破、鲸魂苏醒或导演指定的追近演出点",-6,None),
]

class Foley:
    def __init__(self, index):
        self.y = np.zeros(SR*5)
        self.end = 0
        self.rng = np.random.default_rng(9800+index)

    def add(self, at, sound):
        pos = round(at*SR)
        end = pos+len(sound)
        self.y[pos:end] += sound
        self.end = max(self.end,end)

    def tone(self, at, dur, start, end, level, color="round", decay=2.4, attack=.003):
        t = clock(dur)
        p = bend(t,start,end)
        if color=="rubber":
            p += .08*sine(t*19)*np.exp(-4*t)
        if color=="growl":
            p += .20*sine(t*21)+.065*sine(t*39)
        harmonics = {"round":(1,.16,.06), "rubber":(1,.22,.24,.09),
                     "wood":(1,.13,.45,.08,.2), "metal":(1,.28,.15),
                     "growl":(1,.49,.38,.22,.21,.18,.13,.11),
                     "chip":(1,.52,.13,.22,.16,.05,.12)}[color]
        y = sum(g*sine(k*p) for k,g in enumerate(harmonics,1))
        if color=="metal":
            y += .51*sine(2.72*p)+.27*sine(4.19*p)
        self.add(at,level*y*np.exp(-decay*t/dur)*edge(t,attack,min(.055,dur*.31)))

    def air(self, at, dur, lo, hi, level, decay=2.7, attack=.003, flutter=0):
        t = clock(dur)
        y = noise(t,self.rng,lo,hi)
        if flutter:
            y *= .52+.48*sine(flutter*t+.15*sine(3*t))
        self.add(at,level*y*np.exp(-decay*t/dur)*edge(t,attack,min(dur*.28,.12)))

    def bubbles(self, at, span, count, pitch, level):
        for i in range(count):
            offset = (i+self.rng.uniform(0,.45))/count*span
            f = pitch*self.rng.uniform(.72,1.44)
            self.tone(at+offset,self.rng.uniform(.043,.098),f,f*1.64,
                      level*(1-.65*i/count),"round",2.8)

    def chime(self, at, note, dur, level, voice="glass"):
        self.add(at,level*instrument(note,dur,voice))

def render_cue(i):
    f = Foley(i)
    tone,air,blip = f.tone,f.air,f.bubbles
    if i==0:
        tone(0,.083,480,245,.62,"wood",4)
        tone(.019,.085,1060,770,.29,"metal",4.5)
        air(.002,.035,1020,3700,.18)
    elif i==1:
        tone(0,.124,140,63,.71,"rubber",3)
        air(.014,.105,130,650,.21)
        tone(.046,.084,230,155,.21)
    elif i==2:
        tone(0,.14,264,579,.58,"chip",.45,.009)
        tone(.097,.098,540,730,.29,"round",2)
    elif i==3:
        tone(0,.23,118,47,.85,"round",3.8)
        air(0,.119,180,1780,.26)
        tone(.038,.12,259,130,.28,"wood")
    elif i==4:
        air(0,.43,180,1950,.38,1.2,.021,23)
        for j in range(5):
            tone(.018+j*.064,.072,120+11*j,78,.27,"wood")
    elif i==5:
        tone(0,.108,640,433,.55,"rubber",.9)
        tone(.118,.21,480,172,.64,"chip",1.8,.006)
    elif i==6:
        for j,n in enumerate((74,69,65,62,57,50)):
            f.chime(j*.116,n,.34 if j<5 else .69,.42,"chip")
        tone(.55,.87,104,43,.52,"rubber",2.9,.035)
    elif i==7:
        for at,k in ((0,1),(.085,.74)):
            air(at,.058,1150,6500,.30*k,4)
            tone(at,.077,780,325,.27*k,"wood",3)
        for at,n in zip((.13,.19,.255,.327),(65,69,72,77)):
            f.chime(at,n,.64,.35)
        f.chime(.33,69,.54,.21,"felt")
    elif i==8:
        tone(0,.07,590,1340,.65,"rubber",2)
        air(.002,.046,2400,7100,.20,4)
        f.chime(.038,91,.18,.25)
    elif i==9:
        air(0,.116,530,6700,.48,5.7,.0015)
        tone(.002,.25,160,46,1.02,"growl",3.6)
        tone(.033,.20,450,224,.33,"metal",4.2)
        air(.036,.19,140,1500,.28,3.7)
    elif i==10:
        tone(0,.14,122,57,.83,"round",3.3,.006)
        air(.002,.117,65,460,.22,4,.007)
    elif i==11:
        tone(0,.19,190,61,.74,"rubber")
        air(.004,.16,160,1100,.28)
        blip(.046,.23,7,510,.27)
    elif i==12:
        air(0,.11,500,5200,.54,4)
        tone(0,.21,173,66,.57,"wood",3.8)
        for j,at in enumerate((.058,.097,.15,.207,.29,.39)):
            tone(at,.095,840-j*68,420-j*33,.38/(1+.2*j),"metal",4)
            air(at,.065,600,3200,.16/(1+.2*j))
    elif i==13:
        air(0,.12,1800,6900,.29,2.6)
        tone(.029,.105,650,1350,.34,"chip",2)
        air(.06,.26,520,2600,.13,3.1,.019,37)
        f.chime(.095,88,.26,.21)
    elif i==14:
        air(0,.39,350,2700,.21,.4,.07)
        tone(.015,.38,135,395,.55,"rubber",.15,.09)
        tone(.368,.122,519,376,.46,"round",3)
    elif i==15:
        tone(0,.38,472,92,.52,"rubber",1.8)
        air(.03,.49,750,3900,.25,2.1,.025,30)
    elif i==16:
        air(0,1.12,260,1650,.33,.42,.19)
        tone(.06,.94,309,420,.37,"round",.48,.17)
        tone(.19,.87,615,787,.17,"round",1.2,.18)
    elif i==17:
        air(0,.036,2600,8200,.31,3.6,.0014)
        tone(.002,.085,1120,475,.51,"rubber",4)
        air(.052,.46,1650,5300,.19,2.6,.029,39)
        tone(.06,.27,521,299,.18,"round",2)
    elif i==18:
        tone(0,.26,111,474,.63,"rubber",.32,.055)
        air(.17,.48,540,6000,.39,3,.023)
        blip(.28,.42,11,810,.22)
    elif i==19:
        tone(0,.107,285,690,.56,"rubber",.8)
        tone(.084,.128,825,579,.40,"round",2.5)
    elif i==20:
        tone(0,.096,581,119,.62,"rubber",1.8)
        tone(.064,.105,165,236,.38)
        air(0,.064,650,2060,.13)
    elif i==21:
        for at,p,g in ((0,332,.46),(.104,490,.32)):
            tone(at,.081,p,p*.45,g,"rubber",2.8)
            air(at,.052,470,1600,g*.31)
    elif i==22:
        tone(0,.32,260,685,.46,"rubber",.45,.024)
        air(.021,.34,420,2600,.18,1,.021,28)
        tone(.30,.20,690,146,.57,"rubber",2.6)
        blip(.44,.10,3,362,.16)
    elif i==23:
        tone(0,.18,147,330,.39,"wood",.35,.027)
        tone(.17,.14,390,93,.65,"rubber",3)
        air(.20,.34,580,2900,.25,2.4,.02)
    elif i==24:
        tone(0,.088,486,112,.52,"rubber",2)
        air(.034,.19,140,1300,.26,.6,.023,22)
        tone(.041,.175,84,147,.49,"growl",.25,.032)
        air(.19,.15,490,6200,.52,4,.0016)
        tone(.19,.54,134,42,1.0,"growl",3.1)
        for at,p,g in ((.203,367,.38),(.266,583,.29),(.43,309,.27),(.59,229,.16)):
            tone(at,.36,p,p*.89,g,"metal",3.3)
    elif i==25:
        tone(0,.16,271,118,.72,"wood",3.8)
        air(0,.068,700,4400,.39,3.3)
        tone(.022,.16,911,540,.37,"metal",4.9)
    elif i==26:
        tone(0,.118,144,81,.52,"wood",2.8)
        tone(.067,.092,748,455,.46,"metal",4.3)
    elif i==27:
        tone(0,.084,1390,1070,.46,"wood",4.2)
        tone(.009,.093,810,702,.34,"round",4)
    elif i==28:
        tone(0,.13,570,255,.53,"metal",3.9)
        air(.092,.94,130,1500,.34,.33,.12,15)
        tone(.09,.92,69,101,.48,"growl",.4,.095)
        tone(.99,.28,164,64,.72,"wood",3.8)
        tone(1.02,.22,476,399,.28,"metal",3.4)
    elif i==29:
        air(0,.89,970,6800,.27,1.9,.032,45)
        blip(.027,.65,23,750,.24)
        blip(.40,.47,8,400,.18)
    elif i==30:
        for at,n in zip((0,.14,.31,.47),(65,72,76,77)):
            f.chime(at,n,1.25,.36)
        for n in (53,60,65,69):
            f.chime(.16,n,1.66,.14,"pad")
        f.chime(.51,77,1.08,.15,"reed")
    elif i==31:
        tone(0,2.72,77,39,.70,"growl",.86,.21)
        tone(.09,2.49,152,67,.36,"rubber",1.21,.34)
        tone(.32,2.58,319,117,.25,"growl",1.65,.37)
        air(.05,2.45,90,740,.24,1.1,.28,19)
        tone(.91,2.1,487,220,.12,"round",1.36,.33)
    else:
        raise ValueError(i)
    return f.y[:f.end,None]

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
        require(24<=n/SR<=40 and n==entry["loop"]["end_frame_exclusive"] and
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
                y = render_music(index) if music else render_cue(index-len(SCORES))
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
    require({p.relative_to(ROOT).as_posix() for p in ROOT.rglob("*.wav")}==
            {e["path"] for e in expected},"unexpected WAV inventory")
    require(len({e["sha256"] for e in expected})==38,"duplicate WAV content")
    if not args.verify:
        doc = dict(title="鲸魂曲 · Whale Requiem",audio_format="44.1 kHz / 16-bit little-endian linear PCM",
                   loop_convention="Frames per channel, [start_frame, end_frame_exclusive); null = one-shot.",
                   gain_convention="Playback trim in dB relative to unity; stored level is measured under qc.",
                   null_convention="Free-time cues have null bpm, meter and bars. Untuned Foley has null mode.",
                   integration_guide="README.md",assets=expected)
        manifest_path.write_text(json.dumps(doc,ensure_ascii=False,indent=2,allow_nan=False)+"\n",encoding="utf-8")
    print("PASS  6 music loops + 32 one-shots = 38 WAV")

if __name__=="__main__":
    main()
