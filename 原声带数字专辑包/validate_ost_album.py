#!/usr/bin/env python3
"""Read back the release with FFmpeg, compare PCM and inspect container artwork."""
from pathlib import Path
import hashlib
import json
import re
import subprocess
import sys

sys.dont_write_bytecode = True
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent
COVER = "WhaleRequiem_OST_Cover_3000x3000.png"


def require(ok, msg):
    if not ok:
        raise ValueError(msg)


def run(*cmd):
    return subprocess.run(list(map(str,cmd)),stdout=subprocess.PIPE,stderr=subprocess.PIPE,check=True)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def meter(path):
    log = run("ffmpeg","-nostdin","-hide_banner","-nostats","-i",path,"-map","0:a:0",
              "-af","ebur128=peak=true:framelog=verbose","-f","null","-").stderr.decode()
    summary = log.rsplit("Summary:",1)[-1]
    def value(pattern):
        match = re.search(pattern,summary)
        require(match,f"{path.name}: missing R128 summary value")
        return float(match[1])
    return dict(lufs_i=value(r"I:\s*([-\d.]+) LUFS"),dbtp=value(r"Peak:\s*([-\d.]+) dBFS"),
                lra_lu=value(r"LRA:\s*([\d.]+) LU"))


def check_cover(root):
    for name,fmt,size in ((COVER,"PNG",3000),("cover_600x600.jpg","JPEG",600)):
        p = root/"cover"/name
        with Image.open(p) as img:
            img.load()
            require((img.size,img.mode,img.format)==((size,size),"RGB",fmt),f"cover format: {name}")
        if fmt=="PNG":
            require(p.read_bytes()[24:26]==bytes((8,2)),"PNG must be truecolour 8-bit")


def check_track(root,release,track,codec):
    info = track["files"][codec]
    p = root/info["path"]
    def check(ok,msg):
        require(ok,f"{p.name}: {msg}")
    check(sha(p.read_bytes())==info["sha256"],"file hash")
    probe = json.loads(run("ffprobe","-v","error","-show_streams","-show_format","-of","json",p).stdout)
    audio = [s for s in probe["streams"] if s["codec_type"]=="audio"]
    art = [s for s in probe["streams"] if s["disposition"]["attached_pic"]]
    check(len(audio)==1 and len(art)==1 and len(probe["streams"])==2,"audio/cover stream count")
    a = audio[0]
    check((a["codec_name"],a["sample_rate"],a["channels"])==(codec,"44100",2),"codec/rate/channels")
    check(88<=float(probe["format"]["duration"])<=140,"duration")
    check((art[0]["codec_name"],art[0]["width"],art[0]["height"])==("mjpeg",600,600),"cover stream")
    copied = run("ffmpeg","-v","error","-i",p,"-map","0:v:0","-c","copy","-f","image2pipe","-").stdout
    check(sha(copied)==release["embedded_cover_sha256"],"embedded artwork bytes")
    tags = {k.lower():v for k,v in probe["format"]["tags"].items()}
    expected = {k:release[k] for k in ("album","artist","genre")}
    expected.update(date=release["year"],album_artist=release["artist"],title=track["title"],track=f"{track['number']}/7")
    for k,v in expected.items():
        check(tags.get(k)==v,f"tag {k} = {tags.get(k)!r}, expected {v!r}")
    if codec=="flac":
        check(int(a["bits_per_raw_sample"])==16,"PCM bit depth")
    else:
        with p.open("rb") as f:
            check(f.read(5)==b"ID3\x03\x00","ID3v2.3")
        check(int(a["bit_rate"])==320000,"320 kbps audio")
    qc = meter(p)
    check(abs(qc["lufs_i"]+14)<=.5,"album mastering loudness")
    # The summary rounds to tenths; require a tenth of a dB guard at the ceiling.
    check(qc["dbtp"]<=-1.1,"true peak headroom")
    raw = run("ffmpeg","-v","error","-xerror","-i",p,"-map","0:a:0","-c:a","pcm_f32le","-f","f32le","-").stdout
    x = np.frombuffer(raw,dtype="<f4").reshape(-1,2)
    check(len(x)==track["frames"] and 90<=len(x)/44100<=135,"decoded length / gapless trim")
    peak = np.max(np.abs(x))
    clipped = np.count_nonzero((x>=32767/32768)|(x<=-1))
    check(np.isfinite(peak) and clipped==0,"sample clipping")
    if codec=="flac":
        check(sha(np.rint(x*32768).astype("<i2").tobytes())==track["pcm_s16le_sha256"],"lossless master PCM hash")
    check(np.max(np.abs(x[:,0]-x[:,1]))>.01,"dual mono")
    # Both channel endpoints, maximum slope in the first/last 10 ms, RMS in 50 ms.
    edge = np.stack((x[:2205],x[-2205:][::-1]))
    rms = np.sqrt(np.mean(np.square(edge),axis=1)).max(axis=1)
    delta = np.abs(np.diff(edge[:,:441,:],axis=1)).max()
    check(np.abs(edge[:,0,:]).max()<.001 and delta<.008 and rms.max()<.008,"fade endpoints/edge transient")
    qc.update(sample_peak_dbfs=round(float(20*np.log10(peak)),3),clipped_samples=int(clipped),
              edge_rms_50ms=[round(float(v),7) for v in rms],edge_max_step_10ms=round(float(delta),7))
    return qc


def check_release(root,release,extra_bytes=0):
    tracks = release["tracks"]
    require([t["number"] for t in tracks]==list(range(1,8)),"seven ordered tracks")
    require(release["album"]=="Whale Requiem (Original Game Soundtrack)" and
            release["genre"]=="Video Game Soundtrack" and bool(re.fullmatch(r"\d{4}",release["year"])),"release tags")
    require(sha((root/"cover"/COVER).read_bytes())==release["cover_sha256"],"front cover hash")
    require(sha((root/"cover/cover_600x600.jpg").read_bytes())==release["embedded_cover_sha256"],"JPEG hash")
    for codec,folder in (("mp3","mp3_320"),("flac","flac_lossless")):
        expected = {f"{t['number']:02}_{t['title'].replace(' ','_')}.{codec}" for t in tracks}
        require({p.name for p in (root/folder).iterdir()}==expected,f"{folder} contents")
        for t in tracks:
            require(t["files"][codec]["path"]==f"{folder}/{t['number']:02}_{t['title'].replace(' ','_')}.{codec}",
                    "release path")
    total = extra_bytes+sum(p.stat().st_size for p in root.rglob("*") if p.is_file())
    require(total<=65_000_000,f"package exceeds 65 MB ({total:,} bytes)")
    return total


def validate():
    manifest = json.loads((ROOT/"album_manifest.json").read_text(encoding="utf-8"))
    for name in ("00_OST_Digital_Booklet_and_Liner_Notes.md","README.md","build_ost_album.py","validate_ost_album.py"):
        require((ROOT/name).stat().st_size>0,name)
    check_cover(ROOT)
    total = check_release(ROOT,manifest)
    for t in manifest["tracks"]:
        for codec in ("flac","mp3"):
            qc = check_track(ROOT,manifest,t,codec)
            print(f"{t['number']:02} {codec:4} {t['duration_s']:7.3f}s  {qc['lufs_i']:5.1f} LUFS-I  {qc['dbtp']:5.1f} dBTP  clips={qc['clipped_samples']}",flush=True)
    print(f"PASS  14 files  {sum(t['duration_s'] for t in manifest['tracks']):.3f}s  {total:,} bytes")


if __name__=="__main__":
    validate()
