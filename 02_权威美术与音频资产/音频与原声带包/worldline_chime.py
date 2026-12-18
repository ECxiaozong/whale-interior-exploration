"""镜中来电 · 按用户提供的 Ringing 录音听写，以鲸魂曲乐器重奏。"""
from pathlib import Path
import subprocess

import numpy as np
from scipy import signal

from orchestra import RATE, Session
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
    score = Session(STEP,180,512)
    # 同音只交给一件乐器。保留来电的高八度轮廓，低音和鼓落在同一网格。
    for at,n,length in phrases(MELODY):
        score.play(at,n+12,length/STEP*.79,"harp",.39,-.08)
        if length >= 3*STEP:
            score.play(at,n,length/STEP*.69,"piano",.21,.12)
    for at,n,length in phrases(BASS):
        score.play(at,n,min(3,length/STEP*.84),"pluck",.244)
    for at,chord,length in phrases(CHORDS):
        for n,pan in zip(chord,(-.34,.26,-.15)):
            score.play(at,n,length/STEP*.88,"ep",.103,pan)
    for at in range(0,180,2):
        score.hit(at,"skin" if at%4==0 else "rim",.182 if at%4==0 else .096)
    stereo = score.finish(.16)
    length = len(stereo)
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
