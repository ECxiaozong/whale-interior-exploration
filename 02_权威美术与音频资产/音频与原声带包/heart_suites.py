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


def lead(part, side):
    if side==0:
        for at,n,d,v in THRILLER:
            part.play(at,n,d+.14,"harp",.24*v)
            part.play(at-.065,n,d+.15,"reed",.43*v)
    elif side==1:
        for at,n,d,v in FLOWERS:
            part.play(at,n,d+.28,"felt",.297*v,.10)
            part.keys(at,[n],d+.18,.093*v,.03)
    else:
        for at,n,d,v in FIELD_PATH:
            part.play(at,n,d,"felt",.201*v,.04)
            part.play(at,n,d+.18,"ice",.063*v,-.16)


def moon():
    stage, bass, response = [Part(0,i) for i in range(3)]
    lead(stage,0)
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
        # 两记心跳做底，停拍前半拍擦鞋。第四拍用木板强调定格。
        for i in range(3):
            stage.drum(start+i,"lub",.49 if i!=1 else .29)
            stage.drum(start+i+.26,"dub",.15)
            stage.drum(start+i+.5,"sand",.052,.25)
        stage.shoe(start+1,-.47)
        stage.shoe(start+2.5,.49)
        stage.drum(start+3,"skin",.43)
        stage.play(start+3,42,.55,"wood",.36)
        stage.play(start,49,2.6,"choir",.067,-.25)
        # 低音的上行四音跨过定格，舞伴醒来时加入，不打断副歌。
        for at,n,d in [(0,37,.31),(.76,44,.27),(1.76,37,.26),(2,35,.44),
                       (2.5,37,.44),(3,40,.44),(3.5,42,.43)]:
            bass.keys(start+at,[n],d,.4)
            bass.play(start+at,n+12,d,"pizz",.15)
        for at in [.45,1.5,2.25]:
            bass.drum(start+at,"brush",.063,-.17)
        for at in [.5,1.26,1.54,2.5]:
            response.keys(start+at,[56,59,64] if b!=1 else [54,58,61],.29,.102,.24)
    for at,ch,d in [(2,[61,64,68],.61),(2.65,[59,64,68],1.67),
                    (6,[59,64,68],.53),(6.59,[58,61,66],.69),(7.36,[54,58,61],.6)]:
        for j,n in enumerate(ch):
            response.play(at,n,d+.24,"reed",.15,.42*(j-1))
    return dict(heels=stage, walk=bass, brass=response)


def garden():
    dew, low, gold, air = [Part(1,i+3) for i in range(4)]
    lead(dew,1)
    changes = [(38,[53,57,60,64]),(43,[55,58,62,65]),(39,[55,58,63,67]),(41,[56,60,63,67])]
    for b,(root,ch) in enumerate(changes):
        t = b*4
        dew.drum(t,"lub",.32)
        dew.drum(t+.26,"dub",.14)
        for j in range(8):
            x = t+j*.5+.077*(j%2)
            dew.drum(x,"sand",.045 if j%2 else .024,.34)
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
    # 花冠只在主旋律的空隙回应，避免在同一音域叠加第二段旋律。
    for at,n in [(.14,62),(.43,64),(1,65),(1.27,60),(4.41,69),(4.77,67),
                 (9.58,75),(11.48,72),(12.65,70),(14,65),(14.4,62)]:
        air.play(at,n,.84,"reed",.19,.35)
        air.play(at+.09,n+12,.73,"ice",.049,-.39)
    return dict(dew=dew, roots=low, petals=gold, pollen=air)


def coast():
    surf, piano, wind = [Part(2,i+7) for i in range(3)]
    for ch in range(2):
        t = np.arange(surf.length)/surf.length
        foam = band(surf.rng,len(t),350,4100)
        waves = band(surf.rng,len(t),80,580)
        surf.mix[:,ch] += (.037*waves+.018*foam)*(.61+.38*sin(3*t+.09*ch)+.13*sin(5*t))
    lead(piano,2)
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
    gain = min(.83/np.max(abs(mix)),.093/np.mean(mix**2)**.5)
    for name,samples in parts.items():
        sf.write(ROOT/(name+".ogg"),gain*samples,RATE,subtype="VORBIS",compression_level=.36)


if __name__ == "__main__":
    ROOT.mkdir(exist_ok=True)
    for suite in (moon,garden,coast):
        render(suite)
