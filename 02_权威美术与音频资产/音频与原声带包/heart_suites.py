"""第四幕室内乐。用《双生脉搏》的乐器重奏，输出等长、同起点的独立声部。"""
from pathlib import Path
import numpy as np
import soundfile as sf
from scipy import signal
from score import Score, RATE, sin, band, clock, envelope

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

    def shoe(self, at, pan):
        # 鞋跟、空心骨板和轻微滑动。
        self.drum(at,"rim",.19,pan)
        self.play(at+.018,53,.26,"wood",.12,pan)
        t = clock(.20)
        y = band(self.rng,len(t),850,5300)*.12+sin(880*t-1330*t*t)*.08
        self.put(at+.04,y*envelope(t,.027,.15),.41,pan)

    def finish(self):
        # 与主曲共用早反射，卷积尾声绕回开头。高通清出脚步和低鼓的位置。
        a = self.space(3)[::2]
        return signal.sosfilt(signal.butter(2,32,fs=RATE,btype="highpass",output="sos"),
                              np.tile(a,(2,1)),axis=0)[self.length:]


def moon():
    stage, bass, response = [Part(0,i) for i in range(3)]
    # 幕后的铰链。摩擦每次黏住再弹开，越开越慢，短响和木腔分在两侧。
    t = clock(.83)
    tooth = 1.0-t/.83
    drag = 315+155*tooth+35*sin(4*t)+12*sin(19*t)
    phase = np.cumsum(drag)/RATE
    gate = (.53+.47*sin(17*t-8*t*t))**2
    rub = sin(phase)+.36*sin(2.007*phase)+.15*band(stage.rng,len(t),750,3600)
    stage.put(.03,rub*gate*envelope(t,.1,.21),.157,.58)
    stage.play(1.55,43,.36,"wood",.23,-.34)
    for b in range(4):
        start = b*4
        # 两记心跳做底，停拍前半拍擦鞋。第四拍只敲一下合上的棺盖。
        for i in range(3):
            stage.drum(start+i,"lub",.49 if i!=1 else .29)
            stage.drum(start+i+.26,"dub",.15)
            stage.drum(start+i+.5,"sand",.052,.25)
        stage.shoe(start+1,-.47)
        stage.shoe(start+2.5,.49)
        stage.drum(start+3,"skin",.43)
        stage.play(start+3,41,.55,"wood",.36)
        stage.play(start,48 if b!=3 else 43,2.6,"choir",.084,-.25)
        # 移到 Cm，提前和压缩上行低音的末两音，让出定格。
        for at,n,d in [(0,36,.67),(.77,48,.22),(1.47,34,.26),(1.76,36,.6),(2.44,39,.25),(2.73,41,.22)]:
            if b==3 and at>1: n-=5
            bass.keys(start+at,[n],d,.38)
            bass.play(start+at,n+12,d,"pizz",.13)
        for at in [.45,1.5,2.25]:
            bass.drum(start+at,"brush",.063,-.17)
        for j,at in enumerate([.5,1.28,1.52,2.5]):
            response.keys(start+at,[55,58,63] if b!=3 else [53,59,62],.29,.13,.15)
            response.play(start+at,[67,70,72,75][j]-(5 if b==3 else 0),.33,"harp",.11,-.36)
    return dict(heels=stage, walk=bass, brass=response)


def garden():
    dew, low, gold, air = [Part(1,i+3) for i in range(4)]
    # 两小节钢琴始终在。花开后加入碎拍、和弦与高音答句。
    changes = [(41,[57,60,64,67]),(38,[53,57,60,64]),(34,[53,56,60,62]),(36,[52,58,62,67])]
    for b,(root,ch) in enumerate(changes):
        t = b*4
        # 第二圈仍用相同的高声部，半音经过音从 A 走向 G，低音与和声换色。
        for offset,n in [(0,72),(.57,69),(1.0,68),(1.58,67),(2.55,65 if b%2==0 else 64)]:
            dew.play(t+offset,n,1.15,"felt",.161 if offset!=1 else .09,-.21)
        dew.drum(t,"lub",.32)
        dew.drum(t+.26,"dub",.14)
        for j in range(8):
            x = t+j*.5+.077*(j%2)
            dew.drum(x,"sand",.045 if j%2 else .024,.34)
            if j in [0,3,6]:
                dew.play(x,ch[j%4]+12,1.26,"ice",.038,-.55+.16*j)
        dew.play(t-.25,ch[1],4.36,"silk",.08,.25)
        for j in [0,1.57,2.5,3.78]:
            low.drum(t+j,"skin",.29 if j<3 else .12)
        for j in [1.025,3.025]:
            low.drum(t+j,"rim",.21,-.23)
            low.drum(t+j+.012,"brush",.17,.03)
        for j,n in [(0,root),(1.58,root+7),(2.55,root),(3.56,root+12)]:
            low.play(t+j,n,.94,"bass",.30)
        for j,d,g in [(0,1.52,.165),(1.6,.67,.12),(2.56,1.28,.143)]:
            gold.keys(t+j,ch,d,g,-.17)
        for j,n in enumerate([[65,74,72,69],[65,67,69,72],[68,75,74,70],[67,62,64,65]][b]):
            x = t+[.08,.82,1.57,2.56][j]
            air.play(x,n,1.44,"felt",.19,.34)
            air.play(x+.75,n,1.26,"ice",.045,-.48)
    return dict(dew=dew, roots=low, petals=gold, pollen=air)


def coast():
    surf, piano, wind = [Part(2,i+7) for i in range(3)]
    for ch in range(2):
        t = np.arange(surf.length)/surf.length
        foam = band(surf.rng,len(t),350,4100)
        waves = band(surf.rng,len(t),80,580)
        surf.mix[:,ch] += (.037*waves+.018*foam)*(.61+.38*sin(3*t+.09*ch)+.13*sin(5*t))
    for b,(root,notes) in enumerate([(41,[60,64,67,72]),(41,[60,64,67,72]),
                                     (39,[58,62,65,67]),(39,[58,62,65,67])]):
        t = 4*b
        surf.play(t,root,4.4,"bass",.133)
        for j,n in enumerate([0,1,3,2,1,2]):
            piano.play(t+j*.5,notes[n],2.45,"felt",.154 if j!=2 else .21,-.31+.09*j)
        for j in [0,2]:
            wind.play(t+j*.46,notes[j],4,"silk",.102,.4-j*.36)
        # 遥远的海风铃回应第三幕，下行两音交给心瓣合唱。
        for j,n in enumerate([[79,76],[72,79],[77,74],[72,67]][b]):
            wind.play(t+j*2+.5,n,2.68,"ice",.102,.56-j*.94)
            wind.play(t+j*2+.57,n-12,2.42,"choir",.102,-.29)
    return dict(surf=surf, piano=piano, wind=wind)


def render(arrange):
    parts = {key: p.finish() for key,p in arrange().items()}
    mix = sum(parts.values())
    gain = min(.83/np.max(abs(mix)),.093/np.mean(mix**2)**.5)
    for name,samples in parts.items():
        sf.write(ROOT/(name+".ogg"),gain*samples,RATE,subtype="VORBIS",compression_level=.36)


if __name__ == "__main__":
    ROOT.mkdir(exist_ok=True)
    for suite in (moon,garden,coast):
        render(suite)
