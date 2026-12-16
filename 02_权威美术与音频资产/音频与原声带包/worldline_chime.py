"""镜中来电 · 按用户提供的 Ringing 录音听写，以鲸魂曲乐器重奏。"""
from pathlib import Path
import subprocess

import numpy as np
from scipy import signal

from score import RATE, SCORES, Score, voice
from build_audio import SR, loudness

# 八分音符为一格，右侧数字为 MIDI 音高。持续到下一次换音，不二次敲击长音。
STEP = 60 / 160 / 2
THEME = [(0, 60), (3, 58), (6, 63), (8, 60), (11, 58), (14, 55), (15, 56),
         (16, 58), (19, 56), (22, 63), (24, 55), (27, 56)]
MELODY = (THEME + [(32, 60), (35, 58), (38, 63), (40, 65), (43, 63), (45, 68),
                   (46, 67), (47, 60)] +
          [(i+64, n+12) for i, n in THEME] +
          [(96, 70), (98, 72), (99, 73), (101, 75), (103, 77), (110, 82), (120, 81)])

ROOTS = [(0, 37), (8, 39), (15, 37), (16, 36), (22, 39), (24, 41), (30, 39)]
BASS = (ROOTS + [(32, 37), (40, 39), (43, 42), (46, 34), (48, 41), (54, 39),
                 (56, 36), (59, 34), (62, 31)] +
        [(i+64, n) for i, n in ROOTS] +
        [(96, 42), (104, 34), (106, 36), (107, 37), (109, 39), (111, 42),
         (112, 41), (118, 36), (120, 29)])

# 背景声部和低音有独立的换和弦位置。
HARMONY = [(0, (61, 65, 68)), (8, (63, 67, 70)), (16, (60, 63, 67)), (24, (60, 65, 68))]
CHORDS = (HARMONY + [(32, (61, 65, 68)), (40, (63, 67, 70)), (43, (61, 66, 70)),
                     (46, (62, 65, 70)), (48, (60, 65, 68)), (54, (58, 63, 67)),
                     (56, (60, 63, 67)), (59, (58, 62, 65)), (62, (55, 58, 62))] +
          [(i+64, chord) for i, chord in HARMONY] +
          [(96, (61, 66, 70)), (104, (58, 61, 65)), (107, (61, 65, 68)),
           (109, (63, 66, 70)), (112, (60, 65, 70)), (120, (60, 65, 69)), (126, (63, 67, 70))])


def phrases(notes):
    # 24 秒后回到开头，尾奏跟随录音淡出。
    events = notes + [(128+i, n) for i, n in notes if i < 52]
    for (start, note), (end, _) in zip(events, events[1:] + [(180, None)]):
        yield start, note, (end-start)*STEP


def render_full():
    track = next(i for i, row in enumerate(SCORES) if row[0] == "05_brain_mirror_dream")
    score = Score(track)
    score.beat = STEP
    for at, note, length in phrases(MELODY):
        # 玻璃琴给起音，持续的簧管和弦音承接它的尾音。
        score.put(at, voice("ice", note+12, round(100*min(.64, length+.16))), .129, -.09)
        score.put(at, voice("felt", note, round(100*min(.92, length+.20))), .132, .16)
        for kind, pitch, level, pan in [("reed", note, .196, -.10), ("silk", note+12, .108, .20)]:
            y = voice(kind, pitch, round(100*(length+.25)))
            if length > 1:
                # 长音上保留小幅揉弦，音头和换音仍在原拍点。
                samples = np.arange(len(y))
                t = samples / RATE
                vibrato = np.clip((t-.23)*2.5, 0, 1) * np.sin(2*np.pi*5.4*t)
                y = np.interp(samples + 2.9*vibrato, samples, y)
            score.put(at, y, level, pan)
    for at, note, length in phrases(BASS):
        score.put(at, voice("bass", note, round(100*(length+.19))), .167, 0)
        score.put(at, voice("pizz", note+12, round(100*(length+.08))), .076, .10)
    for at, chord, length in phrases(CHORDS):
        for note, pan in zip(chord, [-.54, .42, -.25]):
            score.put(at, voice("silk", note, round(100*(length+.32))), .047, pan)
            score.put(at, voice("harp", note, round(100*(length+.09))), .065, -pan)
    for at in range(180):
        i = at % 128
        if (i < 120 and (i%8 in (0, 5) or i in (9, 25, 41, 73, 89, 105))) or i in (121, 123, 125):
            score.drum(at, "skin", .204)
        if i%4 == 2:
            score.drum(at, "rim", .061)
            score.drum(at, "brush", .078)
        score.drum(at, "sand", .038 if i%2 == 0 else .022)
        if i in (31, 63, 95, 119, 127):
            score.drum(at, "brush", .11)
    length = round(180 * STEP * RATE)
    dry = score.mix[:length]
    stereo = dry.copy()
    for delay, gain in [(.032, .14), (.069, .10), (.124, .072), (.29, .061), (.375, .085)]:
        n = round(delay * RATE)
        stereo[n:] += gain * dry[:-n, ::-1]
    time = np.arange(length) / RATE
    fade = np.interp(time, [27, 28.5, 30, 31.5, 32.25, 33, 33.75],
                     [1, .67, .30, .058, .013, .001, 0])
    stereo *= fade[:, None]
    stereo = signal.resample_poly(stereo, SR//RATE, 1, axis=0)
    stereo *= min(.84/np.abs(stereo).max(), 10**((-16-loudness(stereo))/20))
    return stereo.astype("<f4")


def render():
    # 取前四小节，保留原混音的响度。最后一拍半与房间配乐交叉淡化。
    clip = render_full()[:round(32 * STEP * SR)].copy()
    tail = round(3 * STEP * SR)
    clip[-tail:] *= np.cos(np.linspace(0, np.pi/2, tail))[:, None] ** 2
    return clip


if __name__ == "__main__":
    out = Path(__file__).parent / "sfx/worldline_chime.mp3"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR),
                    "-ac", "2", "-i", "-", "-c:a", "libmp3lame", "-b:a", "320k", str(out)],
                   input=render().tobytes(), check=True)
