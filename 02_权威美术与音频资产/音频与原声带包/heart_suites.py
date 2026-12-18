"""从心脏主曲重建两个变速伴奏，按运行时的读头长度编码。"""
from pathlib import Path
import numpy as np
import soundfile as sf
from score import render_music
from build_audio import pcm_master

ROOT = Path(__file__).with_name("heart")

if __name__ == "__main__":
    ROOT.mkdir(exist_ok=True)
    for bpm in (108,120):
        pcm = pcm_master(render_music(3,bpm),True)
        assert len(pcm)==80*44100
        with sf.SoundFile(ROOT/f"pulse_{bpm}.ogg","w",44100,2,subtype="VORBIS",
                          compression_level=.58) as dest:
            for block in np.split(pcm,80):
                dest.write(block/32768)
        assert sf.info(ROOT/f"pulse_{bpm}.ogg").frames == len(pcm)
