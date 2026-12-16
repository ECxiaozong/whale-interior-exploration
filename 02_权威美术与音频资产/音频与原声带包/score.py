"""鲸魂曲 · 九首循环曲。以四分音符为时间单位，所有尾音和反射绕回同一条采样环。"""
from functools import lru_cache
import numpy as np
from scipy import signal

RATE = 22050
TAU = np.pi * 2
SCORES = [
    ("01_mouth_daylight", "潮光初照", "口腔", "初醒与回访", 72, 3, 40, "F major", -6),
    ("02_stomach_acid_drip", "沉船下的花园", "胃袋", "探索", 64, 4, 32, "D minor", -6),
    ("03_lung_wind_chime", "沿风而上", "肺腔", "探索", 60, 3, 32, "G lydian", -6),
    ("04_heart_pulse_chamber", "双生脉搏", "心脏", "心室搏动", 96, 4, 32, "C minor", -6),
    ("05_brain_mirror_dream", "梦的背面", "大脑", "镜面与倒影", 75, 4, 32, "E minor", -6),
    ("06_requiem_whale_chase", "逆流", "终幕", "鲸魂追逐", 144, 3, 56, "D minor", -6),
    ("07_sky_garden", "晴空浮岛", "鲸背", "玻璃水庭", 90, 4, 30, "A major", -6),
    ("08_pelican", "摆渡人", "鹈鹕", "鹈鹕苏醒至饱食", 112, 3, 42, "D dorian", -6),
    ("09_jelly", "闭眼祷歌", "水母", "祭祀结束至击败", 100, 4, 32, "F# minor", -6),
]


def clock(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def sin(x):
    return np.sin(TAU * x)


def band(rng, n, low, high):
    filt = signal.butter(2, [low, high], fs=RATE, btype="bandpass", output="sos")
    x = signal.sosfilt(filt, rng.standard_normal(n))
    return x / max(1e-8, x.std())


def envelope(t, attack, release):
    return np.sin(np.minimum(1, t / attack) * np.pi/2)**2 * np.sin(
        np.minimum(1, (t[-1]-t) / release) * np.pi/2)**2


@lru_cache(maxsize=300)
def voice(kind, note, ticks):
    """固定音高和时值的声部共用波形。发音位置、力度和演奏时差在谱面上处理。"""
    f = 440 * 2**((note-69)/12)
    rng = np.random.default_rng(1401+note)
    t = clock(ticks/100)
    p = f*t
    if kind in ("silk","reed","choir"):
        # Three independently bowed / blown partial series, with slow intonation drift.
        y = np.zeros_like(t)
        for k in (-1, 0, 1):
            drift = .0026*k*t + .00085*sin(t*(.48+.09*k)+rng.random())
            q = p + f*(drift + .00012*sin(t*(4.64+.18*k))*np.minimum(1,t*2))
            for j in range(1, min(12, int(8000/f))):
                wt = j**-1.38
                if kind == "choir":
                    wt *= .45 + 1.55*np.exp(-((j*f-680)/170)**2) + .85*np.exp(-((j*f-1220)/185)**2)
                if kind == "reed":
                    wt *= (1 if j%2 else .35)*np.exp(-.3*(j-1))
                y += wt*sin(q*j+rng.random())
        y /= max(y.std(), .1)
        y += band(rng,len(t),f*1.2,3400)*(.058 if kind=="reed" else .017)
        return .55*y*envelope(t, .16 if kind=="reed" else .64, min(.8,t[-1]*.42))*(.82+.18*sin(.37*t))
    if kind == "bass":
        y = sin(p)+.49*sin(2*p)+.22*sin(3*p)+.14*sin(4*p)*np.exp(-2*t)
        return y*envelope(t,.044,.33)*np.exp(-.3*t)
    # Struck strings, tines and hollow wooden bars. Higher modes decay more quickly.
    ratios, levels, decay = {
        "felt": ([1,2.0006,3.003,4.008,5.016,6.034,7.05],[1,.46,.23,.14,.09,.044,.03],1.22),
        "harp": ([1,2,3,4.001,5.006,6.018,8.04],[1,.66,.14,.25,.09,.07,.055],1.94),
        "ice": ([1,2.01,2.995,4.14,5.43,7.92],[1,.12,.15,.23,.055,.03],1.33),
        "wood": ([1,2.7,4.09,6.3],[1,.32,.21,.07],6.4),
        "pizz": ([1,2,3,4,5,6],[1,.74,.45,.35,.16,.08],4.5),
    }[kind]
    y = np.zeros_like(t)
    for r,amp in zip(ratios,levels):
        if f*r>8700:
            continue
        phase = p*r+.002*r*f/100*np.exp(-24*t)
        double = .31*sin(phase*1.0023) if kind in ("felt","ice") else 0
        y += amp*(sin(phase)+double)*np.exp(-decay*(.73+.28*r)*t)
    y += .16*band(rng,len(t),390,3900)*np.exp(-65*t)
    return y * envelope(t,.003 if kind!="felt" else .009,.14)


class Score:
    def __init__(self, i):
        self.rng = np.random.default_rng(26338+i)
        _,_,_,_,bpm,self.meter,self.bars,_,_ = SCORES[i]
        self.beat = 60/bpm
        self.length = round(RATE*self.beat*self.meter*self.bars)
        self.mix = np.zeros((self.length,2))
        self.bar = 0

    def put(self, at, y, gain, pan):
        first = round((self.bar*self.meter+at)*self.beat*RATE) % self.length
        n = min(self.length-first,len(y))
        angle = (1+pan)*np.pi/4
        for ch, balance in enumerate((np.cos(angle),np.sin(angle))):
            self.mix[first:first+n,ch] += y[:n]*(gain*balance)
            self.mix[:len(y)-n,ch] += y[n:]*(gain*balance)

    def play(self, at, note, dur, kind, level, pan=0, reverse=False):
        y = voice(kind,note,round(dur*self.beat*100))
        self.put(at+self.rng.uniform(-.014,.014), y[::-1] if reverse else y,
                 level*self.rng.uniform(.91,1.05),pan)

    def drum(self, at, kind, level, pan=0):
        f, bend, decay, air, lo, hi = {
            'lub': (49, 1.25, 11,.09, 85, 520),
            'dub': (73, .72, 15,.14, 160, 660),
            'skin':(83, 1.2, 7,.23, 170, 1700),
            'rim':(223, .4, 21,.29, 720, 3800),
            'sand':(0,0,17,1,2800,7900),
            'brush':(0,0,6,.65,600,4700),
        }[kind]
        t = clock(5.5/decay)
        p = f*t + bend*(1-np.exp(-55*t))
        y = (sin(p)+.32*sin(p*1.985)+.17*sin(p*2.77))*np.exp(-decay*t)
        y += air*band(self.rng,len(t),lo,hi)*np.exp(-decay*1.65*t)
        self.put(at,y*envelope(t,.003,.04),level,pan)

    def space(self, i):
        # Late reflections cross the loop boundary. No silent head, truncated release or tiled noise.
        n = self.length
        for ch in range(2):
            t = clock(3.8)
            tail = band(self.rng,len(t),170,3500)
            tail *= (1-np.exp(-18*t))*np.exp(-1.92*t)
            tail *= (.56 if i in (0,2,4,8) else .34)/np.linalg.norm(tail)
            for delay,amp in [(.032,.14),(.069,.1),(.124,.072),(.29,.061)]:
                tail[int(RATE*delay*(1+.19*ch))] += amp
            wet = signal.oaconvolve(self.mix[:,ch],tail)
            self.mix[:,ch] += wet[:n]
            self.mix[:len(wet)-n,ch] += wet[n:]
            # A little surf, air or distant timber. Keep a clean band for short effects.
            bed = band(self.rng,n,72,1400 if i in (2,6) else 480)
            breath = sin(np.arange(n)/n*(7+i)+.13*ch)
            self.mix[:,ch] += bed*(.012+.009*breath)*(.5 if i in (3,5,7) else 1)
        return signal.resample_poly(self.mix,2,1,axis=0)


# Each cell holds the bass and an open voicing. Four sections take different paths home.
CHORDS = {
 'F':(41,53,60,64,69), 'C':(36,55,60,64,67), 'Dm':(38,53,57,60,64),
 'Bb':(34,53,58,62,65), 'Gm':(43,55,58,62,69), 'Am':(45,52,57,60,67),
 'A7':(33,52,55,61,64), 'Eb':(39,51,58,63,67), 'G':(43,55,59,62,69),
 'D':(38,54,57,62,66), 'Em':(40,55,59,62,66), 'Bm':(35,54,59,62,69),
 'A':(45,52,57,61,68), 'Cm':(36,51,55,60,62), 'Ab':(32,51,56,60,67),
 'Fm':(41,53,56,60,63), 'B7':(35,51,57,59,66), 'Fs':(42,54,57,61,68),
 'Cs':(37,53,56,61,68), 'E':(40,52,56,59,66), 'B':(35,54,59,63,66),
}
FORMS = [
 ["F C Dm Bb F Am Bb C","Dm Bb Gm Am Bb F Gm C","Bb C Am Dm Gm F Bb C","Dm Am Bb F Eb Bb Gm C","F Am Dm C Bb Gm Bb C"],
 ["Dm Eb Dm Bb Gm Eb Bb A7","Dm Am Eb Dm Bb Gm Eb A7","Bb F Gm Dm Eb Cm Gm A7","Dm Eb Gm Bb Dm Am Eb A7"],
 ["G D A Bm G A D D","Em Bm G D Em G A A","Bm A G D G Em Bm A","G D Em A Bm A D D"],
 ["Cm Ab Eb Bb Cm Fm Ab G","Cm Eb Ab Bb Fm Cm Ab G","Ab Bb Cm Eb Fm Ab Bb G","Cm Fm Eb Ab Bb Fm Ab G"],
 ["Em C G D Am Em C B7","Em Bm C G Am C Em B7","Em Eb Cm B7 Em C Am B7","C G Em D C Am Em B7"],
 ["Dm Bb F C Gm Dm Bb A7","Dm C Bb Gm F Am Bb C","Bb C Dm F Gm Bb A7 A7","Dm F Bb A7 Dm C Bb A7","Bb Gm F C Dm F Gm A7","Dm Bb Dm C Gm Eb Bb A7","Dm F Bb C Gm Dm Bb A7"],
 ["A E Fs D A Bm D E","Fs E D A Bm A D E","D E A Fs D Bm A E","A Fs D Bm D E"],
 ["Dm G Dm Am F C G Am","Dm Am G F Em G Dm A7","Dm F G Em Am Dm G A7","Bb C Dm G F Am G A7","Dm G Am F G Dm Bb A7","Dm A7"],
 ["Fs D Bm Cs Fs A D Cs","Bm D Fs E D Bm A Cs","Fs A D E Bm Fs D Cs","D E Fs A Bm D Bm Cs"],
]
# 主句逐小节写，避免动机平移到不同的和弦上。元组为拍点、音高、时值。
# 终幕保留开场的 A-C-G，后一句往下落回 D。
THEMES = [
    [[(0,69,1.25),(1.5,72,.5),(2,79,.9)], [(0,76,1.25),(1.5,74,.4),(2,72,.75)],
     [(.5,69,.75),(1.5,65,1.1)], [(0,65,1),(1,62,1.5)]],
    [[(.5,62,2),(3.5,65,.38)], [(0,67,2.25),(3,63,.75)],
     [(0,62,1.75),(2,69,.75),(3,65,.75)], [(0,62,2.25)]],
    [[(0,71,1.75),(2,74,.75)], [(0,81,1.5),(1.5,78,.6),(2.5,76,.4)],
     [(0,73,1.5),(2,69,.75)], [(.5,71,1.9)]],
    [[(.5,67,1),(2,72,.75),(3.5,75,.45)], [(0,75,1.5),(2,72,.75)],
     [(0,70,1),(1.5,67,1.5)], [(0,65,.75),(1,62,1.75)]],
    [[(0,71,1.5),(2,79,1.25)], [(.5,76,1.5),(2.5,72,1)],
     [(0,71,2),(2,67,1.5)], [(0,69,2.25)]],
    [[(0,69,1.25),(1.5,72,.45),(2,79,.86)], [(0,77,1.45),(1.5,74,1.2)],
     [(0,72,.85),(1,69,1.65)], [(0,67,1),(1,64,1.25)]],
    [[(.5,76,1),(2,73,.7),(3,71,.5)], [(0,68,1.25),(1.5,71,.5),(2,76,1.5)],
     [(.5,73,1.35),(2,69,.7),(3,68,.5)], [(0,66,2.5)]],
    [[(0,65,.5),(1,69,.5),(1.5,74,1)], [(0,71,.45),(1,67,.8),(2,62,.5)],
     [(.5,64,.5),(1.5,67,.45),(2,72,.6)], [(0,69,1.25)]],
    [[(0,73,1.75),(2.5,80,1.25)], [(0,81,2),(3,78,.75)],
     [(0,74,1.5),(2,73,1.5)], [(0,68,2.75)]],
]
REPLIES = [
    [[(0,2,1.4),(1.5,1,.42),(2,0,.9)],[(0,1,2.4)],[(1,0,.9),(2,1,.9)],[(0,2,1.75)]],
    [[(1,0,.6),(2.5,2,.7)],[(0,1,2.5)],[(1.5,1,.6),(2.5,0,.6),(3.5,1,.4)],[(0,0,2.4)]],
    [[(.5,0,.8),(1.5,1,.8)],[(0,2,2)],[(0,3,.82),(1,2,.88),(2,1,.8)],[(0,0,2.3)]],
    [[(.5,1,1),(2,2,.7)],[(0,1,1.5),(2.5,0,.85)],[(0,0,.63),(1.5,1,1.15)],[(0,2,2)]],
    [[(0,1,2)],[(2,2,1.7)],[(0,2,1.3),(2,1,1.3)],[(0,0,3)]],
    [[(0,0,.45),(.5,1,.45),(1,2,1.65)],[(0,2,1),(1.5,1,1.2)],[(0,0,1.5),(2,1,.7)],[(0,2,2.25)]],
    [[(0,1,.7),(1.5,2,1)],[(0,3,1),(1.5,2,1.85)],[(.5,0,.81),(2,1,1.45)],[(0,2,2)]],
    [[(0,2,.45),(2/3,1,.28),(1,0,.5)],[(1,0,.48),(1+2/3,1,.28),(2,2,.65)],[(0,2,.5),(1,1,.58)],[(0,0,1.25)]],
    [[(.5,0,1.9),(3,1,.63)],[(0,2,2.45)],[(0,3,1.65),(2.5,2,.85)],[(0,1,2.85)]],
]
# 四小节尾句的落点。胃袋留第三小节空拍，追逐段用两个短八分推动，
# 鹈鹕保留三连音。各段以不同转位从当前和弦出发。
CADENCES = [
    [[(0,1.35),(1.5,.9)],[(0,2.1)],[(.5,.75),(1.5,.43),(2,.7)],[]],
    [[(.5,1.2),(2,1.5)],[(0,2.7)],[],[(2,.66),(3,.62)]],
    [[(1,1.48)],[(0,.92),(1,1.63)],[(0,2.46)],[]],
    [[(.5,.85),(2,1.35)],[(0,1.5)],[(0,.83),(1.5,.92),(3,.58)],[]],
    [[(0,1.74)],[(2,1.36)],[(0,1.32),(2,1.32)],[]],
    [[(0,.41),(.5,.4),(1,1.61)],[(0,1.3),(1.5,.41),(2,.72)],[(0,.87),(1,1.57)],[(0,1.3)]],
    [[(.5,.76),(1.5,1.25)],[(0,1.52),(2.5,.9)],[(0,2.62)],[(2,.75)]],
    [[(0,.41),(2/3,.26),(1,.57)],[(0,.57),(2,.57)],[(1,.4),(1+2/3,.26),(2,.42)],[]],
    [[(0,2.25)],[(.5,1.28),(2,1.74)],[(0,.68),(1,2.25)],[]],
]
LEADS = ["piano","cello","air","piano","ep","violin","harp","piano","violin"]
ANSWERS = ["air","piano","harp","ep","piano","piano","piano","harp","ep"]


def arrange(s, i, b, ch):
    root, lo, mid, hi, top = ch
    part, k = divmod(b,8)
    m = SCORES[i][5]
    s.bar_start = m*b
    # 不同段落交换主唱和回答，过门减薄低频。最后两小节给循环留气口。
    quiet = part == [3,2,1,2,2,4,1,3,2][i]
    last = b == SCORES[i][6]-1
    opening = k < 4 and part == 0
    if opening:
        for at,n,d in THEMES[i][k]:
            s.play(at,n,d,LEADS[i],.43 if at==0 else .355,.08)
    elif k<4 and part in (1,3,5):
        # 各曲的对句保留自己的节奏。音程随低音进行，重复时下移或换乐器。
        pitches = [lo+12,mid+12,hi+12,top+12]
        pattern = REPLIES[i][k]
        for at, degree, length in pattern:
            note = pitches[degree]
            if note>83 or (part==3 and note>=72):
                note -= 12
            voice = ANSWERS[i] if part!=3 else LEADS[i]
            s.play(at,note,length,voice,.33 if at==0 else .282,-.085)
    elif not last:
        voice_id = ANSWERS[i] if part%2 or quiet else LEADS[i]
        pattern = CADENCES[i][k%4]
        degrees = ((2,1,0),(1,2,1),(0,1,2),(1,0,1))
        for j,(at,duration) in enumerate(pattern):
            if quiet and j>0:
                continue
            degree = degrees[(k+part)%4][j]
            n = (lo,mid,hi)[degree]+12
            s.play(at,n,duration,voice_id,.31 if j==0 else .25,.12)
    # 长弓和低音不同步铺满。尽量让走路、机关和听答留出自己的位置。
    if not quiet or k%2==0:
        bass = "cello" if i in (1,4,8) and not opening else "pluck"
        s.play(0,root,m*.72 if bass=="cello" else 1.25,bass,
               .28 if i in (1,5,7) else .20,0)
    if not quiet and i in (0,2,4,5,6,8) and k not in (3,7):
        s.play(0,mid,m-.36,"violin" if mid>=57 else "cello",.107,-.33)
    if not quiet and i in (0,1,2,3,6,8):
        # 只补一个内声，避免主旋律与高八度的色彩音相撞。
        s.play(0,lo,m-.38,"ep" if i!=1 else "harp",.135,-.21)
    if last and i!=3:
        s.play(0,hi,1.25,"ep",.18,-.25)
        return

    if i==0:  # 三拍水面，第二拍的竖琴接住第一拍钢琴。
        if not quiet or k%2:
            s.play(1,mid,.75,"harp",.157,-.43)
            s.play(2,hi,.63,"harp",.132,.36)
        if k in (3,7):
            s.play(2.5,mid+12,.31,"ep",.13,.42)
    elif i==1:  # 舱板与滴水固定在后半拍，不在完整长句上撒随机音。
        if not quiet:
            s.hit(0,"skin",.18)
            s.hit(2.5,"rim",.093,-.33)
        s.play(1.5,mid,.52,"harp",.167,-.4)
        if k%2:
            s.play(3.5,hi+12,.34,"ep",.125,.45)
    elif i==2:
        if not quiet:
            for j,n in enumerate([mid,hi,mid][:2+k%2]):
                s.play(1+j*.5,n,.67,"harp",.168-.02*j,(j-1)*.36)
        if k in (3,7):
            s.play(1,hi+12,1.38,"piano",.17,-.2,True)
    elif i==3:
        for beat in range(4):
            v = (.365,.21,.283,.197)[beat]
            s.hit(beat,"heart",v)
            s.hit(beat+.26,"echo",v*.44)
        if not quiet and not last:
            for j in (1,3):
                s.play(j+.5,mid if j==1 else hi,.31,"harp",.124,-.29)
            if part in (1,3):
                s.hit(2.5,"hat",.066,.28)
    elif i==4:
        # 左边呼吸，右边回答。倒影只反转包络，和弦内同音相隔八度。
        s.play(.5,hi,1.25,"piano",.188,-.52,True)
        s.play(2,hi+12,.82,"harp",.147,.50)
        if not quiet and k%2:
            s.play(3,mid,.69,"ep",.135,.2)
    elif i==5:
        if not quiet:
            for j,n in enumerate([lo,mid,hi,mid,lo,mid] if k%2 else [lo,hi,mid,hi,lo,mid]):
                s.play(j*.5,n,.31,"piano",.185 if j%2==0 else .097,(j%2-.5)*.5)
            s.hit(0,"kick",.39)
            s.hit(2,"rim",.23,.19)
            if k==7:
                for t in (2.5,2.75):
                    s.hit(t,"skin",.175)
        elif k%2:
            s.play(1,hi,.95,"cello",.20,-.27)
    elif i==6:
        if not quiet:
            for j,n in enumerate([lo,mid,hi]):
                s.play([0,1.5,2.5][j],n,.8,"ep",.206-j*.018,.34-j*.26)
            s.hit(2,"brush",.074,.41)
        if k in (3,6):
            s.play(3.5,hi+12,.35,"chip",.119,.31)
    elif i==7:
        # 摆渡人的三拍走路低音，后半拍故意做成三连音。
        if not quiet:
            s.hit(0,"skin",.275)
            s.hit(1+2/3,"rim",.178,.32)
            s.hit(2+2/3,"hat",.119,-.29)
        for at,n in [(1,hi),(1+2/3,mid),(2,lo)]:
            s.play(at,n,.28,"harp",.23 if at==1 else .15,-.3)
    elif i==8:
        s.hit(0,"heart",.326)
        if not quiet:
            s.hit(2,"skin",.223)
            for j,n in enumerate([lo,mid,hi]):
                s.play(j+.5,n,.67,"ep",.174,(-1)**j*.44)
        if k in (3,7):
            s.play(2,hi+12,1.44,"harp",.18,.31,True)


def render_music(index, bpm=None):
    from orchestra import Session
    _,_,_,_,base,meter,bars,_,_ = SCORES[index]
    bpm = bpm or base
    s = Session(60/bpm, bars*meter, 26338+index)
    chords = " ".join(FORMS[index]).split()
    assert len(chords)==bars
    for b,key in enumerate(chords):
        arrange(s,index,b,CHORDS[key])
    y = s.finish([.22,.19,.25,.103,.24,.129,.17,.125,.206][index])
    # 统一为原速的谱面读头。游戏按 bpm/base 播放，还原重奏时的原调和时值。
    return signal.resample_poly(y, 2*bpm, base, axis=0, padtype="wrap")[:round(RATE*2*60*bars*meter/base)]
