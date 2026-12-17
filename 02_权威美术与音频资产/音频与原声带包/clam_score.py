"""Original music for 蚌的一声. See CREDITS.txt for the sampled instruments."""

from pathlib import Path
import numpy as np, soundfile as sf
from scipy import signal

import orchestra as o

R = o.RATE
rng = np.random.default_rng(41)
s = np.sin
tau = 2 * np.pi
exp = np.exp


def T(d):
    return np.arange(round(R * d)) / R


def freq(m):
    return 440 * 2 ** ((m - 69) / 12)


def env(t, a=0.001, r=0.025):
    return np.clip(t / a, 0, 1) * np.clip((t[-1] - t) / r, 0, 1)


def band(y, l, h):
    return signal.sosfilt(
        signal.butter(2, [l, h], fs=R, btype="bandpass", output="sos"), y
    )


def tone(m, d, kind):
    t = T(d)
    p = tau * freq(m) * t
    if kind == "reed":
        f = freq(m) * (1 - 0.205 * exp(-t * 61) + 0.008 * s(33 * t))
        p = tau * np.cumsum(f) / R
        # Short, pitched consonant into a rounded, moving vowel.
        center = 480 + 670 * exp(-(((t - 0.052) / 0.057) ** 2))
        y = sum(
            s(k * p + 0.3 * k)
            * (
                0.45 / k
                + 0.68 * exp(-(((k * freq(m) - center) / 290) ** 2))
                + 0.2 * exp(-(((k * freq(m) - 1700) / 320) ** 2))
            )
            for k in range(1, 10)
        )
        return np.tanh(y * 0.9) * exp(-t * 2.7) * env(t, 0.013, min(0.067, d * 0.42))
    if kind == "bass":
        p = p + 0.14 * (1 - exp(-100 * t))
        x = np.tanh(
            1.28 * s(p)
            + 0.55 * s(2 * p) * exp(-6 * t)
            + 0.3 * s(3 * p) * exp(-23 * t)
            + 0.18 * s(5 * p) * exp(-35 * t)
        )
        return (
            x * 0.82 * exp(-1.8 * t) + o.note("pluck", m + 12, d)[: len(t)] * 0.43
        ) * env(t, 0.004, 0.053)
    if kind == "tine":
        y = (
            s(p + 0.68 * s(2 * p) * exp(-8 * t))
            + 0.28 * s(p * 2.003) * exp(-4 * t)
            + 0.17 * s(6.99 * p) * exp(-23 * t)
        )
        return y * env(t, 0.003, min(d * 0.5, 0.14)) * exp(-t * 2.5)
    if kind == "wood":
        return (
            (0.84 * s(p) + 0.45 * s(p * 1.515) + 0.32 * s(p * 3.93))
            * env(t, 0.0006)
            * exp(-t * 34)
        )
    if kind == "drop":
        return s(p * (0.74 + 0.85 * t / d)) * exp(-t * 20) * env(t, 0.002)


def kit(k):
    t = T(0.42)
    n = rng.normal(size=len(t))
    e = env(t, 0.0004)
    if k == "kick":
        return (
            s(tau * (51 * t + 1.53 * (1 - exp(-68 * t)))) * exp(-13 * t)
            + band(n, 440, 6200) * exp(-315 * t) * 0.85
        ) * e
    if k == "snap":
        return e * (
            band(n, 970, 7800)
            * (
                0.66 * exp(-22 * t)
                + 0.55 * exp(-228 * abs(t - 0.01))
                + 0.37 * exp(-197 * abs(t - 0.021))
            )
            + s(tau * (192 * t + 0.34 * (1 - exp(-120 * t)))) * 0.65 * exp(-25 * t)
        )
    if k in ["ts", "sh"]:
        return band(n, 5600, 10200) * exp(-(59 if k == "ts" else 18) * t) * e
    if k == "ring":
        y = sum(
            s(tau * f * t) * a * exp(-d * t)
            for f, a, d in [
                (1174, 0.86, 10),
                (1763, 0.61, 8),
                (2353, 0.31, 12),
                (3506, 0.38, 26),
                (5115, 0.21, 38),
            ]
        )
        return y * e


class Session:
    def __init__(self, length):
        self.x = np.zeros((round(length * R), 2))

    def add(self, start, y, g, pan=0):
        i = round(start * R)
        n = min(len(self.x) - i, len(y))
        if n > 0:
            self.x[i : i + n] += g * y[:n, None] * np.sqrt([1 - pan, 1 + pan])

    def done(self):
        a = self.x.copy()
        for i, d in enumerate([0.021, 0.033, 0.047, 0.072, 0.113, 0.137]):
            k = int(d * R)
            a[k:] += self.x[:-k, ::-1] * (0.064 - i * 0.008)
        a *= np.minimum(1, np.arange(len(a))[::-1, None] / 300)
        return a


def finish(x):
    return np.tanh(x * 1.29) * 0.88


def effect(k):
    a = Session(0.97)
    if k == "land":
        a.add(0, kit("kick"), 0.7)
        a.add(0, kit("snap"), 0.34)
        a.add(0.001, tone(79, 0.22, "wood"), 0.61, -0.2)
        a.add(0.006, tone(68, 0.17, "wood"), 0.42, 0.2)
        a.add(0.003, tone(38, 0.24, "bass"), 0.42)
    if k in ("answer", "shine"):
        a.add(0, kit("snap"), 0.36)
        a.add(0.005, kit("ts"), 0.18)
        for m in (53, 60, 64, 69):
            a.add(0, tone(m, 0.18, "tine"), 0.148)
        if k == "shine":
            a.add(0, kit("ring"), 0.093)
            for i, m in enumerate((81, 88)):
                a.add(
                    0.019 + i * 0.055, o.note("harp", m, 0.25), 0.265, (-1) ** i * 0.34
                )
    if k in ("close", "perfect"):
        a.add(0, kit("kick"), 0.74)
        a.add(0, kit("snap"), 0.79)
        a.add(0.002, tone(79, 0.22, "wood"), 0.57, -0.2)
        a.add(0.009, tone(68, 0.17, "wood"), 0.48, 0.2)
        for m in (50, 57, 65, 72, 76):
            a.add(0, tone(m, 0.241, "tine"), 0.101)
        if k == "perfect":
            a.add(0.016, kit("ring"), 0.145)
            for i, m in enumerate((81, 88)):
                a.add(
                    0.038 + i * 0.045, o.note("harp", m, 0.21), 0.22, (-1) ** i * 0.34
                )
    if k == "early":
        a.add(0, tone(66, 0.18, "wood"), 0.44)
        a.add(0.01, kit("ts"), 0.16)
    if k == "bonk":
        for at, m, g in [(0, 76, 0.47), (0.131, 73, 0.29), (0.22, 72, 0.17)]:
            a.add(at, tone(m, 0.18, "wood"), g)
        a.add(0, tone(53, 0.18, "drop"), 0.4)
    if k == "gulp":
        a.add(0, tone(59, 0.16, "drop"), 0.48)
        a.add(0.092, tone(47, 0.175, "drop"), 0.38)
        a.add(0.33, tone(54, 0.194, "reed"), 0.43)
        a.add(0.375, tone(81, 0.12, "drop"), 0.24)
    if k == "coda":
        for i, m in enumerate([65, 69, 72, 76, 81, 84, 88]):
            a.add(0.055 * i, o.note("harp", m, 0.39), 0.45, i * 0.19 - 0.57)
        a.add(0.32, kit("sh"), 0.15)
    return finish(a.done())


def phrase(group, b, variant):
    a = Session(b * 6)

    def add(t, x, g, p=0):
        a.add(t * b, x, g, p)

    def note(t, m, d, k, g, p=0):
        add(t, tone(m, d * b, k), g, p)

    def chord(t, notes, d, v):
        for i, m in enumerate(notes):
            note(t + 0.005 * i, m, d, "tine", v, (-1) ** i * 0.48)
            add(
                t + 0.004 * i,
                o.note("piano", m, d * b * 0.67),
                v * 0.78,
                (-1) ** i * 0.39,
            )
            if group == 2:
                add(t + 0.007 * i, o.note("harp", m + 12, d * b * 0.58), v * 0.82, -0.4)

    for i in [0, 1.56, 2, 3.78, 4, 5.57]:
        add(i, kit("kick"), 0.56 if i == int(i) else 0.34)
    for i in [1, 3, 5]:
        add(i, kit("snap"), 0.43, 0.03)
    for i in [1.79, 3.27, 4.78]:
        add(i, kit("snap"), 0.083, 0.22)
    for i in range(6):
        add(i, kit("ts"), 0.11, -0.24)
        add(i + 0.54, kit("sh" if i in (1, 4) else "ts"), 0.127, 0.36)
        if group and i in [0, 2, 3, 5]:
            add(i + 0.78, kit("ts"), 0.066, 0.23)
    for t, m, d in [
        (0, 38, 0.84),
        (1.28, 45, 0.19),
        (1.55, 48, 0.33),
        (2, 43, 0.7),
        (2.8, 38, 0.17),
        (3.55, 43, 0.18),
        (3.78, 39, 0.16),
        (4, 40, 0.47),
        (4.56, 47, 0.31),
        (5, 33, 0.47),
        (5.56, 37, 0.37),
    ]:
        note(t, m, d, "bass", 0.46)
    for t, ns, d, v in [
        (0, [53, 60, 64, 69], 0.93, 0.135),
        (1.54, [53, 60, 64, 69], 0.32, 0.115),
        (2.29, [53, 59, 64, 69], 0.32, 0.138),
        (3, [53, 59, 64, 69], 0.67, 0.106),
        (4, [55, 59, 62, 66], 0.67, 0.121),
        (5, [55, 61, 65, 70], 0.4, 0.133),
        (5.57, [55, 61, 64, 69], 0.32, 0.14),
    ]:
        chord(t, ns, d, v)
    for j, (t, m, d) in enumerate(
        [
            (0.53, 69, 0.22),
            (0.79, 72, 0.19),
            (1, 74, 0.41),
            (1.56, 69, 0.24),
            (2, 67, 0.65),
            (2.8, 64, 0.14),
            (3, 67, 0.25),
            (3.54, 69, 0.36),
            (4, 71, 0.23),
            (4.29, 74, 0.19),
            (4.56, 76, 0.32),
            (5, 73, 0.39),
            (5.54, 69, 0.27),
        ]
    ):
        if variant and group == 1:
            m = [72, 69, 65, 69, 67, 64, 62, 67, 71, 74, 76, 73, 69][j]
        if variant and group == 2:
            m = [69, 76, 74, 72, 71, 67, 64, 67, 66, 71, 74, 70, 69][j]
        note(t, m, d, "reed", 0.29 if j < 5 else 0.24, 0.08)
        if j in [2, 4, 7, 10, 12]:
            add(t, o.note("harp", m + 12, 0.19), 0.23, -0.27)
    if group == 1:
        for t, m in [
            (0.28, 74),
            (1.78, 69),
            (2.55, 74),
            (3.78, 76),
            (4.78, 72),
            (5.28, 67),
        ]:
            note(t, m, 0.24, "wood", 0.16, -0.56)
    if group == 2:
        for t, m in [(1.28, 81), (2.55, 79), (3.28, 76), (4.78, 83), (5.28, 81)]:
            note(t, m, 0.22, "drop", 0.096, 0.48)
    return a.done()


# 6 s per throw, then 1 s per hit. The unused space includes the silent catch window.
BPM = [102] * 5 + [93] * 2 + [112] * 3 + [82] * 2 + [72] * 3


def build():
    tracks = []
    for i, tempo in enumerate(BPM):
        g, j = divmod(i, 5)
        b = 60 / tempo
        bed = phrase(g, b, j >= 2)
        a = Session(6)
        a.add(0, kit("ring"), 0.395)
        a.add(0, tone(72, 0.15, "drop"), 0.09)
        if j == 0:
            a.add(0, kit("kick"), 0.39)
            for beat in range(1, 6):
                a.add(
                    beat * b,
                    tone(74 if beat % 2 else 67, 0.17, "wood"),
                    0.38 if beat % 2 else 0.3,
                    (1 if beat % 2 else -1) * 0.23,
                )
        else:
            # On the change of tempo, mark all six beats under the new melody before dropping out.
            if j == 2 and g:
                for beat in range(1, 6):
                    a.add(
                        beat * b, tone(74 if beat % 2 else 67, 0.17, "wood"), 0.23, -0.3
                    )
            windows = [
                [],
                [(0, 6)],
                [(0, 3.32 - g * 0.28), (4.54, 6 - g * 0.32)],
                [(0, 2.34 - g * 0.2), (3.51, 4.17 - g * 0.17)],
                [(0, [2.28, 1.98, 1.65][g])],
            ][j]
            t = np.arange(len(bed)) / R
            for l, r in windows:
                gain = np.clip((r * b - t) / 0.023, 0, 1)
                if l:
                    gain *= np.clip((t - l * b) / 0.006, 0, 1)
                a.x[: len(bed)] += bed * gain[:, None]
        tracks.append(finish(a.done()))
    for k in (
        "perfect",
        "close",
        "early",
        "bonk",
        "gulp",
        "coda",
        "land",
        "shine",
        "answer",
    ):
        hit = effect(k)
        tracks.append(np.pad(hit, ((0, R - len(hit)), (0, 0))))
    sf.write(
        Path(__file__).parent / "heart" / "clam.wav",
        np.concatenate(tracks),
        R,
        subtype="PCM_16",
    )


if __name__ == "__main__":
    build()
