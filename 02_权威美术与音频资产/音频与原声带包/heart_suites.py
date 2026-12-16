"""第四幕室内乐。用《双生脉搏》的乐器重奏，输出等长、同起点的独立声部。"""
from pathlib import Path
import numpy as np
import soundfile as sf
from scipy import signal
from score import Score, RATE, sin, band, clock, envelope, render_music
from orchestra import Session, lowpass
from build_audio import pcm_master, loudness

ROOT = Path(__file__).with_name("heart")
PERIODS = (.5068, .6092, 60/78)


class Part(Score):
    def __init__(self, side, seed):
        super().__init__(3)
        self.beat = PERIODS[side]
        self.rng = np.random.default_rng(4040+seed)
        self.length = round(RATE*self.beat*16)
        self.mix = np.zeros((self.length, 2))

    def keys(self, at, notes, length, gain, pan=0):
        for j,n in enumerate(notes):
            t = clock(length*self.beat)
            q = 440*2**((n-69)/12)*t
            key = sin(q+.15*sin(2.01*q)*np.exp(-7*t))+.30*sin(1.003*q)+.14*sin(3*q)*np.exp(-6*t)
            key *= envelope(t,.006,min(.17,t[-1]*.38))*np.exp(-1.85*t)
            self.put(at+j*.014,key,gain,pan+(j-1)*.14)

    def finish(self):
        # 与主曲共用早反射，卷积尾声绕回开头。高通清出脚步和低鼓的位置。
        a = self.space(3)[::2]
        return signal.sosfilt(signal.butter(2,32,fs=RATE,btype="highpass",output="sos"),
                              np.tile(a,(2,1)),axis=0)[self.length:]


# 按本地录音听写的短句。列为起拍、音高、时值、力度。声源均由 score 合成。
# 《Thriller》副歌弱起，第二句略迟入。用拨弦给音头，簧管接住长音。
THRILLER = [
    (.5,68,.41,.75),(1,71,.44,.93),(1.5,68,.36,.76),
    (2,73,.64,1),(2.65,71,1.69,1),
    (6,71,.57,1),(6.59,70,.68,.97),(7.36,66,.67,.9),(8.04,68,.58,.85),
]

# 《Flowers》开头的钢琴循环。保留弱位提前的重音和右手跨八度的切分。
FLOWERS = [
    (.0,67,.58,.50),(.39,72,1.48,.76),(1.15,65,1.34,.68),
    (1.89,72,.69,.92),(2.24,65,1.65,.9),(3.05,74,1.25,.83),
    (3.67,67,.81,.81),(4.10,74,.8,.60),
    (5.03,72,.59,.99),(5.75,72,.46,1),(5.97,60,.64,.68),
    (6.77,65,.59,.78),(7.10,67,.62,1.15),(7.42,69,.6,.98),
    (7.88,77,.25,.93),(8.01,79,.28,.94),(8.14,74,.59,.87),
    (8.62,82,.61,1),(9.04,67,1.13,1),(9.04,79,.78,.68),
    (10.04,60,.65,.94),(10.45,65,.58,.79),(10.55,68,1.56,1.09),
    (11.06,63,1.39,.77),(11.06,72,.89,.55),(12.07,75,.95,.91),
    (13.08,74,.75,.84),(13.08,59,.73,.61),(13.55,62,1.21,.66),
    (14.95,60,.64,.91),(15.09,67,.68,.8),(15.52,68,.46,.7),
]

# 折戸伸治《野道》约 24 秒处，前两个十六分音符从循环尾部引入。
FIELD_PATH = [
    (-.5,85,.47,.76),(-.25,84,.48,.8),(0,80,1.45,1),
    (1.61,85,.56,.61),(1.87,84,.56,.64),(2.12,80,1.46,.78),
    (3.5,77,.56,.68),(3.75,78,.68,.84),(4,80,1.44,1.06),
    (6,82,1.11,.88),(6.75,80,1.07,.98),(7.75,73,.55,.8),
    (8,75,1.06,1),(8.75,82,.58,.77),(9,75,1.52,.99),
    (11.5,84,.39,.52),(11.62,85,.42,.53),(12,87,1.46,.76),
]


def synth(part, at, midi, beats, gain, kind, pan=0):
    # 低音快速闭合，铜管保留宽度。有限泛音的锯齿避免高频折返。
    t = clock(beats*part.beat+.049)
    f = 440*2**((midi-69)/12)
    q = f*t+.0018*f*(1-np.exp(-140*t))
    def saw(phase):
        return sum(sin(k*phase)/k for k in range(1, min(18,int(7600/f)+1)))
    if kind=="bass":
        y = .7*sin(q)+.42*lowpass(saw(q)+.3*saw(2*q),750)*(.5+1.24*np.exp(-29*t))
        env = (.45+.55*np.exp(-12*t))*np.minimum(1,t/.003)
    else:
        y = lowpass(saw(q*1.004)+saw(q*.996),1750)*.52
        if kind=="lead":
            y += .46*sin(q)
        env = (.41+.48*np.exp(-7*t))*np.minimum(1,t/.011)
    y *= env*np.minimum(1,(t[-1]-t)/.049)
    part.put(at,y,gain,pan)


def moon():
    stage, bass, response = [Session(PERIODS[0],16,4040+i) for i in range(3)]
    for at,n,d,v in THRILLER:
        synth(stage,at,n,d*.9,.27*v,"lead")
    for b in range(4):
        x = b*4
        # 每小节最后一拍定格。脚跟与拍手同时落地，第四拍内不再加音。
        for j in [0,1.75,2] if b%2==0 else [0,.75,2,2.5]:
            stage.hit(x+j,"kick",.49 if j in (0,2) else .29)
        for j in (1,3):
            stage.hit(x+j,"clap",.46)
            stage.hit(x+j,"rim",.19,-.3)
        for j in range(6):
            stage.hit(x+j/2,"hat",.155 if j%2 else .073,.42)
        for j,n,d in [(0,37,.37),(.75,44,.22),(1.75,37,.19),(2,35,.36),(2.5,37,.32),(3,40,.15)]:
            synth(bass,x+j,n,d,.38,"bass")
        for j in (.5,1.5,2.25):
            for n in ([56,59,64] if b!=1 else [54,58,61]):
                synth(response,x+j,n,.107,.069,"brass",.48)
    for at,ch,d in [(2,[61,64,68],.41),(2.65,[59,64,68],.31),
                    (6,[59,64,68],.37),(6.59,[58,61,66],.3),
                    (10,[61,64,68],.23),(10.65,[59,64,68],.3),
                    (14,[59,64,68],.19),(14.59,[58,61,66],.18)]:
        for j,n in enumerate(ch):
            synth(response,at,n,d,.106,"brass",.45*(j-1))
    return dict(heels=stage,walk=bass,brass=response)


def garden():
    dew, low, gold, air = [Session(PERIODS[1],16,4043+i) for i in range(4)]
    # 保留手弹的切分，重复音不延长穿过下次触键。
    for i,(at,n,d,v) in enumerate(FLOWERS):
        next_at = next((x for x,m,_,_ in FLOWERS[i+1:] if m==n),16.0)
        dew.play(at,n,min(d,next_at-at), "piano",.52*v,.08)
    changes = [(38,[53,57,60,64]),(43,[55,58,62,65]),(39,[55,58,63,67]),(41,[56,60,63,67])]
    for b,(root,ch) in enumerate(changes):
        x = b*4
        for j in (0,1.5625,2.5,3.75):
            dew.hit(x+j,"kick",.4 if j<3 else .16)
        for j in (1,3):
            dew.hit(x+j,"clap",.24,-.22)
        for j in range(8):
            # 只有反拍镲向后靠，钢琴弱起和军鼓不再一起往后拖。
            dew.hit(x+j*.5+.056*(j%2),"hat",.106 if j%2 else .137,.38)
        for j,n in [(0,root),(1.5625,root+7),(2.5,root),(3.5625,root+12)]:
            low.play(x+j,n,.66,"pluck",.376)
        for j,d,g in [(0,1.4,.12),(1.5625,.60,.069),(2.5,1.19,.086)]:
            for a,n in enumerate(ch):
                gold.play(x+j+a*.011,n,d,"ep",g,-.32)
    for at,n in [(4.5,69),(4.75,67),(9.5,75),(11.5,72),(12.75,70),(14,65),(14.5,62)]:
        air.play(at,n,.38,"air",.115,-.31)
    return dict(dew=dew,roots=low,petals=gold,pollen=air)


def coast():
    surf, piano, wind = [Part(2,i+7) for i in range(3)]
    for ch in range(2):
        t = np.arange(surf.length)/surf.length
        foam = band(surf.rng,len(t),350,4100)
        waves = band(surf.rng,len(t),80,580)
        surf.mix[:,ch] += (.037*waves+.018*foam)*(.61+.38*sin(3*t+.09*ch)+.13*sin(5*t))
    for at,n,d,v in FIELD_PATH:
        piano.play(at,n,d,"felt",.201*v,.04)
        piano.play(at,n,d+.18,"ice",.063*v,-.16)
    for b in range(4):
        root,ch = (37,[56,60,63,65]) if b<2 else (35,[54,58,63,66])
        t = b*4
        surf.play(t,root,3.36,"bass",.19)
        surf.play(t,root+12,1.06,"pizz",.18)
        surf.drum(t,"lub",.16)
        wind.keys(t+.50,[ch[0]],1.63,.22,-.25)
        wind.keys(t+1,ch,2.94,.098,-.18)
        for j,n in enumerate(ch):
            wind.play(t+.72+j*.036,n,3.02,"silk",.097,.48-j*.27)
        for at in [1,3]:
            wind.drum(t+at,"brush",.126,.33)
        for at,n in ([(1.75,56),(2.25,53),(3.14,60)] if b%2==0 else
                     [(1.65,56),(1.81,58),(1.97,61),(2.13,63),(3.21,56)]):
            wind.play(t+at,n,.52,"wood",.079,.35)
    # 将弱起挪到文件开头，伴奏同时平移，以免第一次进房漏听两个音。
    for part in (surf,piano,wind):
        part.mix = np.roll(part.mix,round(.5*part.beat*RATE),axis=0)
    return dict(surf=surf, piano=piano, wind=wind)


def render(arrange):
    parts = {key: p.finish() for key,p in arrange().items()}
    mix = sum(parts.values())
    if arrange==coast:
        gain = min(.83/np.max(abs(mix)),.093/np.mean(mix**2)**.5)
    else:
        peak = max(np.max(abs(v)) for v in [mix,*parts.values()])
        gain = min(.8/peak,10**((-20-loudness(signal.resample_poly(mix,2,1,axis=0)))/20))
    for name,samples in parts.items():
        sf.write(ROOT/(name+".ogg"),gain*samples,RATE,subtype="VORBIS",compression_level=.36)


if __name__ == "__main__":
    ROOT.mkdir(exist_ok=True)
    # 海边的三个声部沿用旧母带。需要重建时单独 render(coast)。
    for suite in (moon,garden):
        render(suite)
    for bpm in (108,120):
        pcm = pcm_master(render_music(3,bpm),True)
        assert len(pcm)==80*44100
        with sf.SoundFile(ROOT/f"pulse_{bpm}.ogg","w",44100,2,subtype="VORBIS",
                          compression_level=.58) as dest:
            for block in np.split(pcm,80):
                dest.write(block/32768)
        assert sf.info(ROOT/f"pulse_{bpm}.ogg").frames == len(pcm)
