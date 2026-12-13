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
 'Bb':(34,53,57,62,65), 'Gm':(43,55,58,62,69), 'Am':(45,52,57,60,67),
 'A7':(33,52,55,61,64), 'Eb':(39,51,58,62,67), 'G':(43,55,59,62,69),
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
# Offset, melody note, length. Rests keep the room audible between calls.
CALLS = [
 [(0,69,1.35),(1.5,72,.75),(2.25,79,2.2),(5,76,.75),(6,74,2),(8.5,72,1),(9.5,69,2)],
 [(.5,62,2),(3.5,65,.6),(4,67,2.5),(7.5,63,1.4),(10,62,3)],
 [(0,71,2.25),(2.5,74,1),(4,81,2.4),(7,76,1.9),(9,73,2.5)],
 [(.5,67,1.25),(2,72,.9),(3.5,75,2.4),(7,74,.8),(8,70,1.3),(10,67,2.8)],
 [(0,71,2),(2,79,1.3),(3.5,78,1),(5,76,3),(9,74,1.5),(11.5,71,2)],
 [(0,69,1.4),(1.5,72,1),(2.5,79,2.8),(6,77,2.3),(9,76,1.5),(10.5,72,1.2)],
 [(.5,76,1.3),(2,73,.8),(3,71,2),(5.5,68,1.5),(7,69,1),(8,73,2),(10,76,2)],
 [(0,65,1),(1.5,69,.8),(2.5,74,1.5),(4,71,1.5),(6,69,.8),(7,65,1.2),(9,64,2.5)],
 [(0,73,2),(2.5,80,1),(4,81,2.5),(7,76,1),(8,74,2),(10.5,73,1.2),(12,68,3)],
]


def arrange(s,i,b,ch):
    root,lo,mid,hi,top = ch
    part, k = divmod(b,8)
    m = s.meter
    # Independent natural bass and slow chords, with space between movements.
    if k!=7 or i in (3,5,7,8):
        s.play(0,root,m+.45,"bass",.20 if i!=3 else .13)
    if i not in (5,7) or k%2==0:
        for j,note in enumerate(ch[1:4]):
            s.play(-.55+j*.09,note,m+1.4, "choir" if i in (4,8) else "silk",
                   (.048,.058,.075,.064,.052,.084,.07)[part]*(.68 if i==7 else 1), (j-1)*.55)
    lead = ("felt","reed","reed","harp","ice","silk","harp","wood","choir")[i]
    if k==0 and part in (0,2,4,6):
        for t,n,d in CALLS[i]:
            if part==2 and t>4:
                continue
            solo = "felt" if part==2 and i in (1,2,4,8) else lead
            s.play(t,n,d+.44,solo,.145 if i in (0,4,7) else .21,.13)
    if k in (4,5,6) and part in (1,2,3,5):
        s.play(.18,top+12,1.75,"ice" if i in (0,2,6) else "felt",.088,-.34)
        s.play(m-1.2,hi+12,1.44,lead,.136,.21)
    if i==0:
        if part!=3 or k>4:
            for j,n in enumerate(([lo,hi,mid],[mid,top,hi],[lo,mid,hi])[b%3]):
                s.play(.08+.69*j,n,2.1,"harp",.093-.013*j,-.42+j*.23)
        if k in (3,6) and part!=2:
            s.play(1.5,top+12,2.5,"ice",.056,.52)
    elif i==1:
        if part!=2 or k>=4:
            for at,v in [(0,.21),(2.75,.094)]:
                s.drum(at,"skin",v)
            if k%3:
                s.play(1.62,lo,1.2,"pizz",.129,-.35)
        for j in range(1+b%3):
            s.play(s.rng.uniform(.3,3.95),ch[1+j]+12,.67,"wood",s.rng.uniform(.04,.094),s.rng.uniform(-.84,.84))
        if k in (0,4):
            s.play(.2,mid-12,4.5,"choir",.14,-.32)
    elif i==2:
        if part!=1 or k>3:
            for j,n in enumerate([mid,hi,top,hi][:2+b%3]):
                s.play(.16+j*.61,n+12,2.58,"ice",.052,(j-1.5)*.43)
        if k in (3,7):
            s.play(-.7,mid,3.4,"harp",.097,-.42,True)
    elif i==3:
        for t in (0,1,2,3):
            v=.36 if not t%2 else .20
            s.drum(t,"lub",v)
            s.drum(t+.26,"dub",v*.65)
            if part in (1,2):
                s.drum(t+.5,"sand",.059,-.29)
            if (k+t)%3:
                s.play(t+.5,ch[1+(t+k)%4],.55,"wood",.14,.35)
        if k%2:
            s.drum(3.75,"rim",.096,.3)
    elif i==4:
        for j,n in enumerate([lo,hi,top] if k%2==0 else [mid,hi]):
            at=.5+j*1.13
            s.play(at,n+12,2.55,"felt",.071,.49)
            s.play(at-1.47,n-(1 if part==2 else 0),1.88,"ice",.089,-.49,True)
    elif i==6:
        for j,n in enumerate([mid,hi,top,lo]):
            if j==1 and k%2: continue
            s.play([0,.78,1.5,2.74][j],n+12*(j==2),1.45,"felt",.087,.36-j*.26)
        if part in (0,2):
            s.drum(2,"brush",.044)
            s.play(3.5,hi+12,1.65,"ice",.053,.6)
    elif i==5:
        for j,n in enumerate([lo,mid,hi,top,hi,mid] if part%2 else [lo,hi,mid,top,lo,mid]):
            s.play(.5*j,n+12*(part in (2,5)),.66,"pizz",.138 if j%3==0 else .076,(j%2-.5)*.6)
        if part!=4:
            s.drum(0,"skin",.32)
            s.drum(1.5,"lub",.26)
            s.drum(2,"rim",.122)
            if k==7:
                for t in (2.25,2.5,2.75): s.drum(t,"skin",.15)
    elif i==7:
        for j,n in enumerate([root+12,hi,mid,top]):
            s.play([0,1,1.66,2.5][j],n,.77,"pizz",.18 if not j else .115,-.3)
        s.drum(0,"skin",.23)
        if k%3: s.drum(1.66,"rim",.114,.42)
        s.drum(2.5,"brush",.056,.2)
    elif i==8:
        for j,n in enumerate([lo,mid,top,hi]):
            s.play(j+.5,n+12,1.32,"ice",.088,(-1)**j*.52,part==2)
        for at in (0,1.5,3):
            s.drum(at,"lub",.39 if at==0 else .22)
            if part!=1: s.drum(at+.19,"skin",.12)
        if k in (3,7):
            s.play(1.3,top+12,2.62,"harp",.125,.3,True)


def render_music(index):
    s = Score(index)
    chords = " ".join(FORMS[index]).split()
    assert len(chords)==s.bars
    for b,key in enumerate(chords):
        s.bar = b
        arrange(s,index,b,CHORDS[key])
    return s.space(index)
