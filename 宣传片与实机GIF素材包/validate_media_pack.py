"""Inspect the delivered bitstreams independently from the native renderer."""
import array
import hashlib
import json
import math
import re
import struct
import subprocess
import sys
from fractions import Fraction
from pathlib import Path

from PIL import Image, ImageChops, ImageStat

ROOT = Path(__file__).resolve().parent
MOVIE = ROOT/"01_WhaleRequiem_60s_Teaser_Trailer_1080p.mp4"
SHEET = ROOT/"00_宣传片分帧预览接触表.png"
LOOPS = (
    "01_mouth_contrast_and_shrimp_recoil.gif", "02_wall_2x2_material_matrix_demo.gif",
    "03_puffer_acid_immunity_and_breach.gif", "04_octopus_ceiling_and_k17_anchor.gif",
    "05_brain_mirror_spirits_to_skeletons.gif", "06_whale_ghost_boss_chase_escape.gif",
)
TIMES = (2,8,15,20,25,31,36,39,43,48,54,58)
RATE = 44100


def require(ok, message):
    if not ok:
        raise ValueError(message)


def probe(path, *options):
    command=["ffprobe","-v","error",*options,"-of","json",str(path)]
    return json.loads(subprocess.check_output(command))


def decode(path, *options):
    command=["ffmpeg","-nostdin","-hide_banner","-loglevel","error","-xerror","-i",str(path),*options]
    return subprocess.check_output(command)


def faststart(path):
    atoms=[]
    end=path.stat().st_size
    with path.open("rb") as f:
        while f.tell()<end:
            start=f.tell()
            length,kind=struct.unpack(">I4s",f.read(8))
            if length==1: length=int.from_bytes(f.read(8),"big")
            if length==0: length=end-start
            require(f.tell()<=start+length<=end,"Invalid ISO BMFF box length")
            atoms.append(kind)
            f.seek(start+length)
    require(b"mdat" in atoms and b"moov" in atoms and atoms.index(b"moov")<atoms.index(b"mdat"),
            "moov must precede mdat")


def audio_check():
    data=array.array("f")
    data.frombytes(decode(MOVIE,"-map","0:a:0","-f","f32le","pipe:1"))
    if sys.byteorder!="little": data.byteswap()
    require(60*RATE*2<=len(data)<(60*RATE+1024)*2,"AAC sample duration")
    require(not any(data[38*RATE*2:40*RATE*2]),"Decoded AAC leaked into the silent beat")
    first=next((i//2 for i,v in enumerate(data[40*RATE*2:41*RATE*2]) if abs(v)>1e-5),RATE)
    require(first<RATE/30, "Roar/music did not resume on the first chase frame")
    peak=max(map(abs,data))
    require(0<peak<1 and all(map(math.isfinite,data)), "Non-finite or clipped decoded audio")
    for begin,end in [(0,14),(14,26),(26,38),(40,53),(53,60)]:
        for channel in range(2):
            samples=data[2*RATE*begin+channel:2*RATE*end:2]
            rms=math.sqrt(sum(x*x for x in samples)/len(samples))
            require(rms>.003,f"Quiet/absent channel {channel+1} at {begin}–{end}s")
    proc=subprocess.run(["ffmpeg","-hide_banner","-nostdin","-nostats","-i",str(MOVIE),
                         "-map","0:a:0","-af","loudnorm=print_format=json","-f","null","-"],
                        check=True,stderr=subprocess.PIPE,text=True)
    levels=json.loads(re.search(r'\{\s*"input_i".*?\}',proc.stderr,re.S)[0])
    tp=float(levels["input_tp"])
    require(math.isfinite(tp) and tp<=-1,"AAC input true peak above −1 dBTP")
    print(f"AAC 44100 Hz stereo | {levels['input_i']} LUFS-I | {tp:.2f} dBTP | "
          f"sample peak {20*math.log10(peak):.2f} dBFS | 38–40s: 88,200 zero sample pairs")


def hitstop_check():
    # Lossy H.264 may spend slightly different quantizers on two identical
    # source pictures, so use a decoded RGB tolerance in 8-bit sample units.
    data=decode(MOVIE,"-an","-vf","select='between(n,224,227)',scale=320:180:flags=neighbor",
                "-fps_mode","passthrough","-pix_fmt","rgb24","-f","rawvideo","pipe:1")
    stride=320*180*3
    require(len(data)==4*stride,"Missing hard-contact frames")
    frames=[Image.frombytes("RGB",(320,180),data[i:i+stride]) for i in range(0,len(data),stride)]
    change=[sum(ImageStat.Stat(ImageChops.difference(a,b)).mean)/3 for a,b in zip(frames,frames[1:])]
    require(change[0]>1 and change[1]<.12 and change[2]>1,"Hard recoil must hold frames 225–226 only")
    print("Hard recoil | 00:07.500 | frames 225 + 226 hold; movement resumes at 227")


def movie_check():
    meta=probe(MOVIE,"-count_frames","-show_streams","-show_format")
    streams=meta["streams"]
    require(len(streams)==2,"Expected exactly one video and one audio stream")
    v,= [s for s in streams if s["codec_type"]=="video"]
    a,= [s for s in streams if s["codec_type"]=="audio"]
    require((v["width"],v["height"],v["codec_name"],v["pix_fmt"],v["field_order"])==
            (1920,1080,"h264","yuv420p","progressive"),"Video format")
    require(v["color_space"]=="bt709","Video color matrix")
    require(Fraction(v["avg_frame_rate"])==Fraction(v["r_frame_rate"])==30,"Video FPS")
    require(int(v["nb_read_frames"])==1800,"Decoded frame count")
    require(a["codec_name"]=="aac" and a["channels"]==2 and a["channel_layout"]=="stereo"
            and int(a["sample_rate"])==RATE,"Audio format")
    for d in [v["duration"],a["duration"],meta["format"]["duration"]]:
        require(abs(float(d)-60)<.001,"60-second picture/audio lock")
    packets=probe(MOVIE,"-select_streams","v:0","-show_packets","-show_entries","packet=pts")
    times=sorted(int(p["pts"])*Fraction(v["time_base"]) for p in packets["packets"])
    require(times==[Fraction(n,30) for n in range(1800)],"Non-uniform video presentation clock")
    require(MOVIE.stat().st_size<=18_000_000,"MP4 exceeds 18 MB")
    faststart(MOVIE)
    decode(MOVIE,"-map","0:v:0","-map","0:a:0","-f","null","-")
    print(f"H.264 {v['profile']} | 1920×1080 progressive | yuv420p BT.709 | 1800 frames / 30 fps "
          f"| 60.000 s | faststart | {MOVIE.stat().st_size:,} B")
    hitstop_check()
    audio_check()


def loop_check(path):
    meta=probe(path,"-show_streams","-show_packets","-show_entries",
               "stream=codec_name,width,height,duration:packet=pts_time,duration_time")
    v,=meta["streams"]
    require((v["codec_name"],v["width"],v["height"])==("gif",640,360),f"{path.name}: GIF dimensions")
    require(path.stat().st_size<=2_500_000,f"{path.name}: exceeds 2.5 MB")
    packets=meta["packets"]
    frames=len(packets)
    duration=sum(Fraction(p["duration_time"]) for p in packets)
    require(30<=frames and Fraction(5,2)<=duration<=4,f"{path.name}: loop length")
    require(abs(float(duration)-frames/15)<.006,f"{path.name}: average 15-fps cadence")
    for n,p in enumerate(packets):
        require(abs(float(p["pts_time"])-n/15)<=.0051 and
                Fraction(p["duration_time"]) in (Fraction(6,100),Fraction(7,100)),f"{path.name}: GIF timing {n}")
    decode(path,"-map","0:v:0","-f","null","-")
    with Image.open(path) as gif:
        require(gif.info.get("loop")==0,f"{path.name}: Netscape infinite-loop metadata")
        require(gif.n_frames==frames,f"{path.name}: decoded frame count")
        different=set()
        for n in range(frames):
            gif.seek(n)
            rgb=gif.convert("RGB")
            small=rgb.resize((320,180),Image.Resampling.NEAREST)
            block=small.resize((640,360),Image.Resampling.NEAREST)
            require(ImageChops.difference(rgb,block).getbbox() is None,f"{path.name}: non-2× pixel block {n}")
            different.add(hashlib.sha256(small.tobytes()).digest())
        require(len(different)>=30,f"{path.name}: insufficient distinct animation")
    print(f"{path.name} | 640×360 | {frames} frames / {float(duration):.2f} s | 15 fps | ∞ | "
          f"{path.stat().st_size:,} B")


def contact_check():
    with Image.open(SHEET) as opened:
        require(opened.format=="PNG" and opened.size==(1920,1080),"Contact sheet format/dimensions")
        board=opened.convert("RGB")
    thumbs=[]
    for i,sec in enumerate(TIMES):
        x,y=16+(i%4)*480,82+(i//4)*326
        thumb=board.crop((x,y,x+448,y+252))
        # Seek independently to each requested timestamp in the published MP4.
        cmd=["ffmpeg","-v","error","-xerror","-nostdin","-ss",str(sec),"-i",str(MOVIE),
             "-an","-frames:v","1","-vf","scale=448:252:flags=neighbor","-pix_fmt","rgb24","-f","rawvideo","pipe:1"]
        require(thumb.tobytes()==subprocess.check_output(cmd),f"Panel {i+1} does not match {sec}s")
        require(ImageStat.Stat(thumb.convert("L")).stddev[0]>6,f"Empty/flat panel {i+1}")
        for j,other in enumerate(thumbs):
            error=ImageStat.Stat(ImageChops.difference(thumb,other)).mean
            require(sum(error)/3>1,f"Duplicate panels {j+1}, {i+1}")
        thumbs.append(thumb)
    print(f"Contact sheet | 1920×1080 | 12 distinct picture areas verified against MP4 | {SHEET.stat().st_size:,} B")


def main():
    movie_check()
    require({p.name for p in (ROOT/"gifs").glob("*.gif")}==set(LOOPS),"Expected six named GIFs")
    for name in LOOPS: loop_check(ROOT/"gifs"/name)
    contact_check()
    print("PASS")


if __name__=="__main__":
    main()
