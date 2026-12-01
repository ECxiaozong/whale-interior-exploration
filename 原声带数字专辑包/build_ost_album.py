#!/usr/bin/env python3
"""Offline score, stereo synthesis, mastering and release packaging."""
import hashlib
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import signal
from scipy.io import wavfile

ROOT = Path(__file__).resolve().parent
SR = 44100
ALBUM = "Whale Requiem (Original Game Soundtrack)"
ARTIST = "Whale Requiem"
YEAR = "2026"
GENRE = "Video Game Soundtrack"
COVER = "WhaleRequiem_OST_Cover_3000x3000.png"
STAGES = ("Intro", "A", "B", "Climax", "Coda")
# Starts in zero-indexed bars followed by the end. All tempi use quarters.
SCORES = [
    ("Daylight Through the Teeth","齿隙天光",72,3,"F major",[0,4,16,24,32,38]),
    ("Acid Drip in the Belly","酸池滴漏",64,4,"D Phrygian",[0,3,11,17,23,27]),
    ("Wind Between the Ribs","肋间的风",50,3,"G Lydian",[0,3,11,17,23,28]),
    ("The Second Heartbeat","第二声心跳",96,4,"C minor",[0,4,16,25,35,42]),
    ("Dream Beneath the Mirror","镜下有梦",75,4,"D Dorian / chromatic reflection",[0,4,14,22,29,34]),
    ("Requiem Against the Tide","逆潮安魂曲",145,3,"D harmonic minor",[0,8,32,56,84,97]),
    ("Morning Shore Epilogue","海岸破晓尾声",76,3,"F major",[0,4,16,25,33,40]),
]
# Open voicings from the game, with new cadences written below.
CHORDS = [
    [(41,57,60,64),(40,55,60,64),(38,53,57,60),(34,53,57,62),
     (43,55,58,62),(36,55,58,64),(41,53,57,60),(45,55,60,64)],
    [(38,53,57,63),(38,51,55,58),(39,55,58,65),(36,51,55,62),
     (38,53,57,60),(43,53,58,63),(39,55,58,62),(38,51,57,62)],
    [(43,59,66,69),(45,61,64,71),(42,57,62,66),(40,55,62,66),
     (43,57,61,66),(47,59,62,69),(45,61,64,67),(38,57,64,67)],
    [(36,55,60,63),(36,55,58,62),(32,55,60,63),(31,53,58,62),
     (36,55,60,67),(39,55,58,63),(41,53,56,63),(31,55,59,65)],
    [(38,57,60,64),(43,55,59,64),(41,57,60,67),(40,55,59,62),
     (38,53,57,64),(35,53,57,62),(43,55,59,65),(45,55,60,64)],
    [(38,53,57,62),(34,53,58,62),(41,53,57,60),(33,52,57,61),
     (38,53,57,62),(31,55,58,62),(34,53,58,65),(33,52,55,61)],
    [(41,53,57,64),(45,55,60,64),(34,53,57,62),(36,55,58,62),
     (38,53,57,60),(43,55,58,65),(36,55,60,64),(41,53,57,60)],
]
TONICS = (65,62,67,60,62,62,65)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def ff(*args):
    return subprocess.run(["ffmpeg","-nostdin","-hide_banner","-loglevel","error","-y",*map(str,args)],check=True)


def ramp(x):
    return .5 - .5*np.cos(np.pi*np.clip(x,0,1))


class Players:
    """Score positions use beats relative to the bar. Releases run forward only."""
    def __init__(self, track):
        self.track = track
        _,_,bpm,self.meter,_,self.cuts = SCORES[track]
        self.beat = 60/bpm
        self.mix = np.zeros((round(self.cuts[-1]*self.meter*self.beat*SR),2))
        self.bar = 0
        self.rng = np.random.default_rng(73090 + track)

    def place(self, at, samples, level, pan):
        start = round((self.bar*self.meter+at)*self.beat*SR)
        if start < 0:
            samples, start = samples[-start:], 0
        length = min(len(samples),len(self.mix)-start)
        if length <= 0:
            return
        gain = level*np.array([math.cos((1+pan)*math.pi/4),math.sin((1+pan)*math.pi/4)])
        self.mix[start:start+length] += samples[:length,None]*gain

    def note(self, at, midi, beats, voice, level, pan=0):
        dur = beats*self.beat
        t = np.arange(round(dur*SR))/SR
        p = 2*np.pi*t*(440*2**((midi-69)/12))
        # Instruments have individual onsets, overtone motion and release curves.
        if voice in ("felt","pluck","bell","reverse"):
            attack,decay = {"felt":(.012,2.4),"pluck":(.005,4.3),
                            "bell":(.011,1.5),"reverse":(.014,2.1)}[voice]
            ratio = 2.012 if voice == "bell" else 2
            tone = np.sin(p)+.42*np.sin(ratio*p)*np.exp(-2*t)+.18*np.sin(3.01*p)*np.exp(-5*t)
            if voice in ("bell","pluck"):
                tone += .18*np.sin((4.72 if voice == "bell" else 5)*p)*np.exp(-6*t)
            y = tone*np.exp(-decay*t)*ramp(t/attack)*ramp((dur-t)/min(.19,dur*.28))
            if voice == "reverse":
                y = y[::-1]
        else:
            attack,release = {"bass":(.024,.14),"cello":(.13,.24),"pipe":(.12,.21),
                              "bow":(.17,.28),"veil":(.45,.5),"reed":(.055,.11)}[voice]
            env = ramp(t/min(attack,dur*.28))*ramp((dur-t)/min(release,dur*.34))
            if voice in ("bow","cello"):
                q = p+.12*ramp(t/.3)*np.sin(2*np.pi*4.7*t)
                tone = sum((np.sin(k*q)+.34*np.sin(k*q*1.0017))/k**1.55 for k in range(1,6))
                env *= .72+.28*ramp(t/(.75*dur))
            elif voice in ("pipe","reed"):
                q = p+.095*np.sin(2*np.pi*4.1*t)*ramp(t/.35)
                tone = np.sin(q)+(.16 if voice=="pipe" else .38)*np.sin(3*q)+.09*np.sin(5*q)
                env *= .89+.11*np.sin(3.8*t)
            elif voice=="bass":
                tone = np.sin(p)+.32*np.sin(2*p)+.14*np.sin(3*p)*np.exp(-3*t)
                env *= .72+.28*np.exp(-2*t)
            else:
                tone = .78*np.sin(p)+.24*np.sin(1.002*p+.2)+.13*np.sin(2*p)
            y = tone*env
        self.place(at,y,level,pan)

    def hit(self, at, kind, level, pan=0):
        dur,base,fall,decay = {"lub":(.32,47,63,13),"dub":(.19,58,82,20),
                               "shell":(.15,530,1200,37),"drip":(.30,690,-320,14),
                               "brush":(.18,175,230,24)}[kind]
        t = np.arange(round(dur*SR))/SR
        ph = 2*np.pi*(base*t + fall*.035*(-np.expm1(-t/.035)))
        y = np.sin(ph)+.23*np.sin(2*ph)
        if kind in ("shell","brush"):
            y += .5*np.sin(ph*2.38)+.28*np.sin(ph*4.16)
        self.place(at,y*np.exp(-decay*t)*ramp(t/.003)*ramp((dur-t)/.025),level,pan)

    def air(self, shore=False):
        # A smooth, coloured surge beneath discrete breakers or pipe breaths.
        n = len(self.mix)
        t = np.arange(n)/SR
        sos = signal.butter(3,(110,820 if shore else 510),fs=SR,btype="bandpass",output="sos")
        wash = signal.sosfilt(sos,self.rng.normal(size=n))
        swell = (.5+.5*np.sin(2*np.pi*t/(6.8 if shore else 9.1)+.34*np.sin(.39*t)))**2
        mono = wash/np.std(wash)*swell*(.072 if shore else .033)
        self.mix[:,0] += mono
        self.mix[114:,1] += .88*mono[:-114]


def friends(s, who, root, chord, bar, level):
    # A snapped short-short-long cell, a rising open fifth, and a curling low turn.
    if who == 0:
        for at,v in ((.45,.65),(.72,.48),(1.5,.9)):
            s.hit(at,"shell",level*v,-.44)
        s.note(1.5,chord[0]+12,.7,"pluck",level,-.44)
    elif who == 1:
        for at,interval,dur in ((.1,0,.85),(1.12,7,1.55)):
            s.note(at,chord[0]+12+interval,dur,"pipe",level,.46)
    else:
        for at,n,dur in ((0,root+12,.88),(.93,root+19,.48),(1.49,root+17,.48),(2,root+12,.96)):
            s.note(at,n,dur,"cello",level,-.2)


def daylight(s,b,k,stage,r,ch):
    melody = [(69,72,67),(65,0,67),(69,65,64),(62,0,0),
              (67,70,69),(67,0,64),(69,72,77),(76,0,72)]
    line = melody[k%8] if stage!=2 else [(74,72,69),(70,0,65),(67,69,64),(65,0,60)][k%4]
    for j,p in enumerate(line):
        if p:
            s.note((0,1.45,2.35)[j],p+(12 if stage==3 and k>=4 else 0),
                   (2.1 if line[1]==0 else 1.4,1,.85)[j],"felt",(.55,.4,.36)[j],.08)
    for j in range(3):
        s.note(.62+.8*j,ch[j],1.3,"pluck",.18,-.38)
    if stage>=2:
        s.note(.35,ch[(k+1)%3]-12,2.48,"cello",.24,-.32)
    if stage==3:
        s.note(1.6,ch[2]+12,1.75,"bell",.23,.46)


def belly(s,b,k,stage,r,ch):
    for at,d in ((0,1.1),(1.65,.4),(2.73,.78)):
        s.note(at,r+(12 if at==1.65 else 0),d,"bass",.42)
    s.hit(0,"lub",.45)
    for j,at in enumerate((.78,2.25,3.74) if k%2==0 else (.48,1.92,3.12)):
        s.hit(at,"drip",(.28,.14,.20)[j],(-.48,.36,.17)[j])
    p = (69,67,70,67,72,70,67,63)[k%8]
    s.note(.50 if k%2==0 else 1.25,p,1.58,"reed",.31,.12)
    if stage>=2:
        friends(s,0,r,ch,k,.34)
        s.note(3.32,ch[1]+12,.48,"pluck",.23,-.25)
    if stage==3:
        s.note(2.4,63 if k%2==0 else 62,1.45,"bow",.32,.36)
        s.hit(3.5,"dub",.36)


def lung(s,b,k,stage,r,ch):
    pairs = [(78,81),(83,81),(81,78),(74,0),(78,85),(83,81),(76,73),(74,0)]
    a,z = pairs[k%8]
    s.note(.1,a,2.05,"pipe" if stage==1 else "bell",.47,.22)
    if z:
        s.note(2.12,z,1.52,"bell",.32,.42)
    s.note(.82,ch[1],1.95,"pipe",.25,-.4)
    if stage>=2 and k%2==0:
        friends(s,1,r,ch,k,.21)
    if stage==3:
        s.note(.48,ch[0]-12,2.4,"cello",.3,-.25)
        s.note(1.52,85,1.56,"bell",.24,-.36)


def heart(s,b,k,stage,r,ch):
    for at in (0,2):
        s.hit(at,"lub",.86)
        s.hit(at+.44,"dub",.62)
        s.note(at+.08,r,1.33,"bass",.34)
    p = (67,65,63,62,67,70,68,67)[k%8]
    s.note(.77 if k%2==0 else .24,p,1.5+k%2*.72,"cello",.36,.12)
    if stage>=2:
        for j,n in enumerate(ch[:2 if stage==2 else 3]):
            s.note(.58+j*.09,n+(12 if stage==3 and j==2 else 0),3.1,"bow",.17,-.45+j*.42)
    if stage==3:
        for j in range(3):
            s.note(2.75+j*.5,ch[(j+k)%3]+12,.31,"reed",.2,.32)


def mirror(s,b,k,stage,r,ch):
    line = [(74,77,81,76),(76,79,83,78),(77,81,84,79),(76,79,83,74),
            (74,77,81,83),(77,76,72,71),(79,83,81,77),(81,84,79,76)][k%8]
    for j,p in enumerate(line):
        at = (.12,.94,1.72,2.76)[j]
        s.note(at,p,1.23,"bell",.32,.4)
        s.note(at+.22,136-p-(stage>=2 and j==2),1.09,"reverse",.27,-.52)
    if stage>=2:
        s.note(.46,51 if k%2==0 else 50,3.1,"bow",.21,-.2)
    if stage==3:
        s.note(.03,ch[0]+12,2.9,"pipe",.29,.18)


def chase(s,b,k,stage,r,ch):
    for at in (0,1.5):
        s.hit(at,"lub",.68 if at==0 else .43)
    s.hit(2 if k%2==0 else 1,"brush",.46,.16)
    for j in range(6):
        s.note(j*.5,r+(12 if j in (2,5) else 0),.39,"bass",.4 if j%3==0 else .29)
        if stage>=2 or k>=8:
            s.note(.04+j*.5,ch[(0,1,2,1,0,2)[j]]+(12 if k%16>=8 else 0),.38,"pluck",.24,-.34)
    phrase = [(69,72,67),(65,65,67),(69,72,77),(76,73,69),
              (74,72,69),(70,67,65),(70,74,77),(76,73,69)][k%8]
    for j,p in enumerate(phrase):
        at,d = ((0,.94),(1,1.28),(2.47,.51))[j]
        s.note(at,p+(12 if stage==3 and k>=16 else 0),d,"reed",.38,.12)
        s.note(at,p-12,d+.12,"bow",.26)
    if stage==2:
        friends(s,(k//8)%3,r,ch,k,.25)
    if stage==3:
        for who in range(min(3,1+k//6)):
            friends(s,who,r,ch,k,(.30,.25,.28)[who])
    if k%8==7:
        for j in range(3):
            s.hit(2.22+j*.25,"brush",.22+j*.075,.24)


def shore(s,b,k,stage,r,ch):
    # Different rhythm from track one: late entrance and an answering pickup.
    melody = [(69,67,65),(72,0,69),(74,72,69),(67,0,64),
              (65,69,72),(70,0,67),(69,67,64),(65,0,0)]
    for j,p in enumerate(melody[k%8]):
        if p:
            s.note((.28,1.55,2.38)[j],p,(1.72,1.12,1.18)[j],"felt",(.47,.32,.29)[j],.1)
    s.note(.6,ch[0],1.55,"pluck",.19,-.38)
    s.note(1.8,ch[-1],1.46,"pluck",.17,-.3)
    if stage==2:
        friends(s,min(2,k//3),r,ch,k,.16)
    if stage==3:
        s.note(.18,ch[1],2.4,"cello",.23,-.28)
        s.note(1.42,ch[-1]+12,1.9,"bell",.20,.44)


ARRANGE = (daylight,belly,lung,heart,mirror,chase,shore)


def render(track):
    s = Players(track)
    if track in (2,6):
        s.air(shore=track==6)
    tonic = TONICS[track]
    for b in range(s.cuts[-1]):
        s.bar = b
        stage = int(np.searchsorted(s.cuts[1:],b,side="right"))
        k = b-s.cuts[stage]
        length = s.cuts[stage+1]-s.cuts[stage]
        progression = CHORDS[track]
        idx = (k+(4 if stage==2 else 0))%8
        if stage==0:
            idx = (0,0,4,7)[k%4]
        if stage==4:
            idx = (4,5,1,7)[k%4] if k<length-2 else 0
        r,*ch = progression[idx]
        if track==4 and stage==2 and k==0:
            # One empty bar; cut pre-existing releases with a short raised-cosine edge.
            pos = round(b*s.meter*s.beat*SR)
            fade = round(.06*SR)
            s.mix[pos:pos+fade] *= ramp(np.linspace(1,0,fade))[:,None]
            s.mix[pos+fade:] = 0
            continue
        if stage in (0,4):
            end = stage==4
            if end and k>=length-2:
                if k==length-2:
                    s.note(0,tonic-24,s.meter*1.72,"veil",.38)
                    for j,p in enumerate((tonic,tonic+(4 if track in (0,2,6) else 3),tonic+7)):
                        s.note(.16+j*.32,p,s.meter*1.33-j*.30,"felt" if j<2 else "bell",.31-j*.06,-.2+j*.2)
                continue
            s.note(0,r,s.meter*.94,"veil" if end or track!=5 else "bass",.34)
            p = ((tonic+4 if track in (0,2,6) else tonic+3),tonic+7,tonic+2,tonic)[k%4]
            v = ("felt","pluck","pipe","cello","reverse","bow","felt")[track]
            s.note(.32,p,s.meter*(.78 if end else .62),v,.37,.11)
            s.note(s.meter*.65,ch[k%3],1.4,"bell" if track in (2,4) else "felt",.19,-.32)
            if track==3 and (not end or k<2):
                s.hit(0,"lub",.52)
                s.hit(.44,"dub",.31)
            if track==5 and (not end or k<4):
                s.hit(0,"lub",.46)
                s.note(1.5,r+12,.72,"bass",.31)
            if track==1:
                s.hit(2.3,"drip",.19,.43)
            continue
        for j,p in enumerate(ch):
            s.note(.055*j,p,s.meter+.25,"veil",(.098,.114,.14)[stage-1],(-.34,.1,.38)[j])
        if track not in (1,3,5):
            s.note(0,r,s.meter*.92,"bass" if track!=2 else "veil",.39)
        ARRANGE[track](s,b,k,stage,r,ch)

    # Short early reflections, plus a quiet tempo-related reflection across the stereo field.
    dry = s.mix.copy()
    for seconds,amount in ((.034,.095),(.079,.067),(.137,.041),(s.beat*.75,.080)):
        d = round(seconds*SR)
        s.mix[d:] += amount*dry[:-d,::-1]
    for at,seconds in ((0,.65),(-1,2.8)):
        n = round(seconds*SR)
        env = ramp(np.linspace(0,1,n))[:,None]
        if at==0:
            s.mix[:n] *= env
        else:
            s.mix[-n:] *= env[::-1]
    return s.mix


def make_cover(directory):
    source = ROOT.parent/"美术参考资产包"/"06_WhaleRequiem_鲸魂曲_像素主视觉封面海报.png"
    with Image.open(source) as poster:
        poster = poster.convert("RGB")
    square = Image.new("RGB",(600,600),(10,20,55))
    art = poster.crop((668,0,1920,939)).resize((600,450),Image.Resampling.NEAREST)
    square.paste(art)
    draw = ImageDraw.Draw(square)
    draw.rectangle((0,450,599,451),fill="#7784bc")

    # Recover the actual two logotype lines and Chinese lockup from the approved poster.
    def lettering(box, xy, scale):
        crop = poster.crop(box)
        mask = Image.fromarray((np.min(np.asarray(crop),axis=2)>116).astype("uint8")*255)
        wh = tuple(round(d*scale) for d in crop.size)
        square.paste(crop.resize(wh,Image.Resampling.NEAREST),xy,mask.resize(wh,Image.Resampling.NEAREST))

    lettering((66,319,557,405),(25,490),.492)
    lettering((66,423,658,530),(280,490),.492)
    lettering((72,551,229,600),(26,555),.55)
    # Pillow's fixed 6x11 bitmap typeface is independent of installed system fonts.
    font = ImageFont.load_default_imagefont()
    def tracked(x,y,line,spacing,ink):
        for c in line:
            draw.text((x,y),c,font=font,fill=ink)
            x += spacing
    tracked(26,464,"ORIGINAL GAME SOUNDTRACK",8,"#b9c9eb")
    tracked(506,464,"I - VII",10,"#d99cba")
    draw.line((129,572,452,572),fill="#596489")
    # Plot the four-note call on the same baseline as the original Chinese title.
    nodes = [(474,568),(504,558),(534,574),(564,581)]
    draw.line(nodes,fill="#8793bf",width=1)
    for x,y in nodes:
        draw.polygon([(x-3,y),(x,y-3),(x+3,y),(x,y+3)],fill="#edc8ca")
    dest = directory/"cover"
    dest.mkdir()
    square.resize((3000,3000),Image.Resampling.NEAREST).save(dest/COVER,compress_level=9)
    square.save(dest/"cover_600x600.jpg",quality=92,subsampling=0)
    return source


def master(track, work):
    from validate_ost_album import meter
    mix = render(track)
    tmp = work/"working.wav"
    # Measure the float premix before setting gain. A smooth knee catches isolated peaks.
    mix /= np.max(np.abs(mix))
    wavfile.write(tmp,SR,mix.astype(np.float32))
    measured = meter(tmp)["lufs_i"]
    gain = 10**((-14-measured)/20)
    for attempt in range(4):
        x = mix*gain
        amplitude = np.abs(x)
        knee,ceil = .62,.79
        high = amplitude>knee
        x[high] = np.sign(x[high])*(knee+(ceil-knee)*np.tanh((amplitude[high]-knee)/(ceil-knee)))
        pcm = np.rint(x*32767).astype("<i2")
        wavfile.write(tmp,SR,pcm)
        measured = meter(tmp)["lufs_i"]
        if abs(measured+14)<=.10:
            return tmp,digest(pcm.tobytes())
        gain *= 10**((-14-measured)/20)
    raise RuntimeError(f"Master gain did not converge: {measured}")


def build():
    from validate_ost_album import check_track, check_cover, check_release
    with tempfile.TemporaryDirectory(dir=ROOT,prefix=".render-") as name:
        work = Path(name)
        poster = make_cover(work)
        check_cover(work)
        art = work/"cover/cover_600x600.jpg"
        release = dict(album=ALBUM,artist=ARTIST,year=YEAR,genre=GENRE,sample_rate_hz=SR,
                       channels=2,master_bits=16,artwork_source=poster.name,
                       cover_sha256=digest((work/"cover"/COVER).read_bytes()),
                       embedded_cover_sha256=digest(art.read_bytes()),tracks=[])
        for folder in ("flac_lossless","mp3_320"):
            (work/folder).mkdir()
        for i,(title,zh,bpm,meter_num,mode,cuts) in enumerate(SCORES):
            print(f"{i+1}/7  {title}",flush=True)
            wav,pcm_hash = master(i,work)
            stem = f"{i+1:02}_{title.replace(' ','_')}"
            frames = round(cuts[-1]*meter_num*60/bpm*SR)
            track = dict(number=i+1,title=title,title_zh=zh,bpm=bpm,meter=f"{meter_num}/4",mode=mode,
                         frames=frames,duration_s=frames/SR,pcm_s16le_sha256=pcm_hash,
                         sections=[dict(name=s,bar=b+1,start_s=round(b*meter_num*60/bpm,4))
                                   for s,b in zip(STAGES,cuts)],files={})
            tags = dict(title=title,album=ALBUM,artist=ARTIST,album_artist=ARTIST,genre=GENRE,
                        date=YEAR,track=f"{i+1}/7")
            metadata = [arg for k,v in tags.items() for arg in ("-metadata",f"{k}={v}")]
            for codec,folder,opts in (("flac","flac_lossless",["-c:a","flac","-compression_level","8"]),
                                      ("mp3","mp3_320",["-c:a","libmp3lame","-b:a","320k","-id3v2_version","3"])):
                path = Path(folder)/(stem+"."+codec)
                ff("-i",wav,"-i",art,"-map","0:a:0","-map","1:v:0","-map_metadata","-1",
                   *opts,"-threads:a","1","-c:v","copy","-disposition:v","attached_pic",
                   "-metadata:s:v","title=Album Cover","-metadata:s:v","comment=Cover (front)",
                   *metadata,work/path)
                track["files"][codec] = dict(path=path.as_posix(),sha256=digest((work/path).read_bytes()))
                track["files"][codec]["qc"] = check_track(work,release,track,codec)
            release["tracks"].append(track)
        (work/"working.wav").unlink()
        (work/"album_manifest.json").write_text(json.dumps(release,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
        # Include root documentation, scripts and any other existing files in the budget.
        outputs = [p for p in work.rglob("*") if p.is_file()]
        replacements = {p.relative_to(work) for p in outputs}
        old = sum(p.stat().st_size for p in ROOT.rglob("*") if p.is_file()
                  and work not in p.parents and p.relative_to(ROOT) not in replacements)
        check_release(work,release,old)
        for p in outputs:
            target = ROOT/p.relative_to(work)
            target.parent.mkdir(exist_ok=True)
            os.replace(p,target)


if __name__=="__main__":
    build()
