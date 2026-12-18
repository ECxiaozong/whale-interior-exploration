"""离线室内乐器。声库来源、剪辑及许可见 README，游戏不加载此文件或采样库。"""
from fractions import Fraction
from functools import lru_cache
from pathlib import Path

import numpy as np
from scipy import signal

RATE = 22050


@lru_cache(maxsize=1)
def library():
    bank = {}
    with np.load(Path(__file__).with_name("instruments.npz")) as archive:
        for key in archive.files:
            family, midi = key.split("_")
            bank.setdefault(family, {})[int(midi)] = archive[key]
    return bank


def lowpass(x, hz):
    return signal.sosfilt(signal.butter(2, hz, fs=RATE, output="sos"), x, axis=0)


@lru_cache(maxsize=128)
def sample(family, midi):
    bank = library()[family]
    src = min(bank, key=lambda n: abs(n-midi))
    ratio = Fraction(2**((src-midi)/12)).limit_denominator(300)
    y = signal.resample_poly(bank[src].astype(float)/32768, ratio.numerator, ratio.denominator)
    # 取最响的 200 ms 做参考，避免渐强采样按起音归一后压过旋律。
    block = RATE//5
    frames = y[:len(y)//block*block].reshape(-1,block)
    rms = np.sqrt(np.max(np.mean(frames**2,axis=1)))
    return y * min(5, .255/max(.01, rms))


def note(family, midi, seconds, strong=False):
    if family == "piano":
        family = "p9" if strong else "p6"
    held = family in ("air", "violin", "cello")
    release = .13 if held else .085 if family == "pluck" else .19
    n = round((seconds+release)*RATE)
    if family in ("ep", "chip"):
        t = np.arange(n)/RATE
        p = 2*np.pi*440*2**((midi-69)/12)*t
        if family == "ep":
            y = np.sin(p+.54*np.sin(2.002*p)*np.exp(-4*t))+.22*np.sin(2*p)*np.exp(-t)
            y *= .33*np.exp(-1.32*t)
        else:
            # 只在回答句点亮，限带脉冲在高音区不产生折返杂音。
            y = sum(np.sin(k*p)*np.sin(k*np.pi*.25)/k for k in range(1,7))
            y *= .38*np.exp(-4*t)
    else:
        y = sample(family, midi)[:n]
        t = np.arange(len(y))/RATE
    attack = .042 if held else .002
    return y * np.minimum(1,t/attack) * np.minimum(1,(t[-1]-t)/release)**1.5


def drum(kind, rng):
    t = np.arange(round(RATE*.52))/RATE
    noise = rng.standard_normal(t.size)
    if kind in ("kick", "heart", "echo", "skin"):
        f, slide, decay = {"kick":(53,1.61,12), "heart":(58,1.25,14),
                           "echo":(94,.57,23), "skin":(95,.86,17)}[kind]
        p = 2*np.pi*(f*t + slide*(1-np.exp(-53*t)))
        x = (.77*np.sin(p)+.24*np.sin(2*p))*np.exp(-decay*t)
        x += lowpass(noise,3700)*.35*np.exp(-255*t)
    elif kind in ("rim","clap"):
        x = (.49*np.sin(2*np.pi*202*t)+.26*np.sin(2*np.pi*463*t))*np.exp(-34*t)
        snap = noise-lowpass(noise,1400)
        x += snap*(.34*np.exp(-24*t)+.22*np.exp(-180*abs(t-.012)))
        if kind == "rim":
            x *= np.exp(-35*t)
    else:
        x = (noise-lowpass(noise,5250))*.54*np.exp(-(12 if kind=="brush" else 53)*t)
    return x*np.minimum(1,t*2000)*np.minimum(1,(t[-1]-t)*70)


class Session:
    """所有时间落到绝对采样点，包含跨循环的起音与残响。"""
    def __init__(self, beat, beats, seed):
        self.beat = beat
        self.rng = np.random.default_rng(seed)
        self.mix = np.zeros((round(RATE*beats*beat),2))
        self.bar_start = 0

    def put(self, at, y, gain, pan=0):
        start = round((self.bar_start+at)*self.beat*RATE) % len(self.mix)
        stereo = y[:,None] * (gain*np.sqrt([1-pan,1+pan]))
        n = min(len(y), len(self.mix)-start)
        self.mix[start:start+n] += stereo[:n]
        self.mix[:len(y)-n] += stereo[n:]

    def play(self, at, pitch, beats, family, gain, pan=0, reverse=False):
        y = note(family, pitch, beats*self.beat, gain>=.36)
        if reverse:
            y = y[::-1]
        elif family in ("violin", "cello", "air"):
            at -= .042/self.beat
        self.put(at, y, gain, pan)

    def hit(self, at, kind, gain, pan=0):
        self.put(at, drum(kind,self.rng), gain, pan)

    def finish(self, wet=.18):
        # 早反射严格锁定八分音符；不把节奏声拖成第二次重击。
        dry = self.mix
        out = dry.copy()
        t = np.arange(round(RATE*1.65))/RATE
        for channel in (0,1):
            ir = lowpass(self.rng.normal(size=t.size),4700)*np.exp(-4*t)*np.minimum(1,t/.06)
            ir *= wet/np.linalg.norm(ir)
            ir[round(RATE*self.beat/2)] += wet*.39
            tail = signal.oaconvolve(dry[:,1-channel],ir)
            out[:,channel] += tail[:len(dry)]
            out[:len(tail)-len(dry),channel] += tail[len(dry):]
        hp = signal.butter(2,38,btype="highpass",fs=RATE,output="sos")
        y = signal.sosfilt(hp,np.vstack([out[-RATE:],out]),axis=0)[RATE:]
        return lowpass(y,7900)
