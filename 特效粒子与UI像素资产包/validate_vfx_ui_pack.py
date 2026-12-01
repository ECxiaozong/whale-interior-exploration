#!/usr/bin/env python3
"""Independently check art, atlas contracts, Godot text resources and rebuilt bytes."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tempfile

sys.dont_write_bytecode=True
from PIL import Image
from build_vfx_ui_pack import products

ROOT=Path(__file__).resolve().parent
PLATE='00_VFX与UI资产总览检视图.png'
COMBAT={'shrimp_hard_hitstop':6,'shrimp_soft_muffle':5,'rock_shatter':6,'hippo_hurt_flash':5}
WORLD={'acid_splash_bubble':6,'water_breach_spray':6,'orange_heal_sparkle':6,'altar_white_cleanse':6,
       'altar_purple_corrupt':6,'mirror_ripple':6,'wind_streak':4,'k17_anchor_spark':6}
HUD={'health':'full half empty shield_full shield_half flash','shrimp':'locked ready active',
     'puffer':'locked ready active','octopus':'locked ready active','orange':'idle glint',
     'memory':'idle glint','system':'en zh volume_on volume_off reset_r'}
KEYS='W A S D SPACE LMB E SHIFT R ESC'.split()
STYLE_ITEMS={'bone_panel':['Panel/styles/panel','PanelContainer/styles/panel'],
             'altar_panel':['AltarPanel/styles/panel'],'mirror_panel':['MirrorPanel/styles/panel'],
             **{s:['Button/styles/'+s] for s in ('normal','hover','pressed')}}
DIMS={'vfx/vfx_combat_impact_sheet.png':(192,128),'vfx/vfx_world_magic_sheet.png':(192,256),
      'ui/hud_icons_sheet.png':(96,64),'ui/keycaps_sheet.png':(184,32),
      'ui/ui_panels_ninepatch.png':(72,48),'ui/whale_requiem_title_logo.png':(320,96),
      PLATE:(1920,1080),'source/mouth_stage.png':(320,180)}


def need(test,msg):
    if not test:
        raise ValueError(msg)


def unique_pairs(pairs):
    obj={}
    for k,v in pairs:
        need(k not in obj,f'Duplicate key: {k}')
        obj[k]=v
    return obj


def read_json(text):
    return json.loads(text,object_pairs_hook=unique_pairs)


def scan_png():
    files={p.relative_to(ROOT).as_posix() for p in ROOT.rglob('*.png')}
    need(files==set(DIMS),f'Unexpected/missing PNG: {files ^ set(DIMS)}')
    ims={}
    for name,size in DIMS.items():
        path=ROOT/name
        with Image.open(path) as src:
            need(src.format=='PNG' and src.mode=='RGBA' and src.size==size,name+': PNG/RGBA/dimensions')
            src.verify()
        with Image.open(path) as src:
            im=src.copy()
        levels={a for _,a in im.getchannel('A').getcolors(256)}
        expected={255} if name in (PLATE,'source/mouth_stage.png') else {0,255}
        need(levels==expected,name+': alpha values')
        need(im.getcolors(256) is not None,name+': palette/antialiasing')
        ims[name]=im
    board=ims[PLATE]
    need(board.getpixel((0,0))==(7,11,30,255),'Review plate background')
    preview=board.crop((40,159,1000,699))
    small=preview.resize((320,180),Image.Resampling.NEAREST)
    need(small.resize(preview.size,Image.Resampling.NEAREST).tobytes()==preview.tobytes(),'Preview must be native 3x')
    return ims


class Atlas:
    def __init__(self,stem,images):
        self.data=read_json((ROOT/(stem+'.json')).read_text())
        self.path=(Path(stem).parent/self.data['image']).as_posix()
        self.im=images[self.path]
        self.coverage=Image.new('1',self.im.size)
        need(self.data['size']==list(self.im.size) and self.data['origin']=='top_left' and
             self.data['units']=='pixels' and self.data['filter']=='nearest',stem+': geometry')
        self.stem=stem

    def frame(self,rect,size,grid):
        need(isinstance(rect,list) and len(rect)==4 and all(type(n) is int for n in rect),f'Rect: {rect}')
        x,y,w,h=rect
        need((w,h)==size and x%grid[0]==y%grid[1]==0 and 0<=x<=self.im.width-w and 0<=y<=self.im.height-h,
             f'{self.stem}: out of bounds/unaligned {rect}')
        box=(x,y,x+w,y+h)
        need(self.coverage.crop(box).getbbox() is None,f'{self.stem}: overlap {rect}')
        self.coverage.paste(1,box)
        pic=self.im.crop(box)
        need(pic.getchannel('A').getextrema()==(0,255),f'{self.stem}: empty/opaque cell {rect}')
        return pic

    def done(self):
        alpha=self.im.getchannel('A')
        alpha.paste(0,(0,0,*alpha.size),self.coverage)
        need(alpha.getbbox() is None,self.stem+': pixels in unused cells')


def parse_tres(path,kind,image):
    """Read sections and assignments, including the multiline Godot animation array."""
    sections=[]
    for line in path.read_text().splitlines():
        if not line.strip():
            continue
        if re.fullmatch(r'\[(gd_resource|ext_resource|sub_resource|resource)( [^\]]+)?\]',line):
            tag,*parts=shlex.split(line[1:-1])
            sections.append((tag,unique_pairs(p.split('=',1) for p in parts),[]))
        else:
            need(sections,'Data before Godot header')
            sections[-1][2].append(line)
    header,ext,*subs,main=sections
    need(header[:2]==('gd_resource',{'type':kind,'load_steps':str(len(subs)+2),'format':'3'}),'Godot resource header')
    need(ext[:2]==('ext_resource',{'type':'Texture2D','path':image,'id':'sheet'}) and (path.parent/image).is_file(),
         'Texture dependency')
    need(main[0]=='resource' and all(s[0]=='sub_resource' for s in subs),'Godot section sequence')
    sub=unique_pairs((attrs['id'],(attrs['type'],unique_pairs(line.split(' = ',1) for line in lines))) for _,attrs,lines in subs)
    return sub,'\n'.join(main[2])


def verify_vfx(a,expected):
    meta=a.data
    need(meta['cell_size']==[32,32] and meta['columns']==6 and meta['rows']==len(expected),'VFX grid')
    sub,main=parse_tres(ROOT/(a.stem+'.tres'),'SpriteFrames',meta['image'])
    need(main.startswith('animations = '),'SpriteFrames.animations')
    raw=re.sub(r'SubResource\("([\w]+)"\)',r'"\1"',main.removeprefix('animations = ')).replace('&"','"')
    anims=unique_pairs((v['name'],v) for v in read_json(raw))
    need(anims.keys()==expected.keys()==meta['animations'].keys(),a.stem+': animation names')
    used=set()
    for row,(name,count) in enumerate(expected.items()):
        item=anims[name]
        data=meta['animations'][name]
        need(data['row']==row and item['loop']==data['loop']==(name=='wind_streak') and
             item['speed']==data['fps']>0 and len(data['frames'])==len(item['frames'])==count,name+': playback')
        need(all(0<=n<32 for n in data['anchor_px']) and len(data['anchor_px'])==2,name+': pivot')
        seen=set()
        for i,(ref,frame) in enumerate(zip(item['frames'],data['frames'])):
            rect=frame['rect']
            need(rect==[32*i,32*row,32,32],name+': frame order')
            pic=a.frame(rect,(32,32),(32,32))
            seen.add(pic.tobytes())
            tid=ref['texture']
            need(tid not in used and tid in sub and ref['duration']==frame['duration']>0,name+': texture/timing')
            typ,props=sub[tid]
            need(typ=='AtlasTexture' and props=={'atlas':'ExtResource("sheet")','region':rect2(rect),
                                                  'filter_clip':'true'},name+': AtlasTexture')
            used.add(tid)
        need(len(seen)==count,name+': repeated drawing')
        if name=='shrimp_hard_hitstop':
            need(data['frames'][0]['duration']/data['fps']==2/60,'Contact hold must occupy 2 ticks')
    need(used==sub.keys(),'Unused AtlasTexture')
    a.done()


def rect2(rect):
    return 'Rect2('+', '.join(map(str,rect))+')'


def verify_ui(images):
    hud=Atlas('ui/hud_icons',images)
    h=hud.data
    need(h['cell_size']==[16,16] and h['rows']==4 and h['columns']==6 and
         h['health_slots']==3 and h['health_step']==0.5 and h['default_locale']=='en' and
         h['locales']==['en','zh_CN'] and h['groups'].keys()==HUD.keys(),'HUD contract')
    for name,states in HUD.items():
        frames=h['groups'][name]['frames']
        need(set(frames)==set(states.split()),name+': HUD states')
        pics={k:hud.frame(v['rect'],(16,16),(16,16)) for k,v in frames.items()}
        need(len({im.tobytes() for im in pics.values()})==len(pics),name+': identical states')
        if name=='health':
            for area,ref in [((0,0,8,16),'full'),((8,0,16,16),'empty')]:
                need(pics['half'].crop(area).tobytes()==pics[ref].crop(area).tobytes(),'Half-heart fill')
    hud.done()
    keys=Atlas('ui/keycaps',images)
    need(set(keys.data['keys'])==set(KEYS) and keys.data['grid_unit']==[8,16] and
         keys.data['cell_sizes']==[[16,16],[24,16]],'Key grid')
    x=0
    for name in KEYS:
        size=(24 if name in ('SHIFT','SPACE','ESC') else 16,16)
        data=keys.data['keys'][name]
        need(data['size']==list(size) and set(data['frames'])=={'normal','pressed'},name+': key states')
        pics=[]
        for row,state in enumerate(('normal','pressed')):
            rect=data['frames'][state]['rect']
            need(rect==[x,row*16,*size],name+': key layout')
            pics.append(keys.frame(rect,size,(8,16)).tobytes())
        need(pics[0]!=pics[1],name+': key travel')
        x+=size[0]
    keys.done()

    panels=Atlas('ui/ui_panels',images)
    p=panels.data
    need(p['cell_size']==[24,24] and p['columns']==3 and p['rows']==2,'Panel grid')
    sub,main=parse_tres(ROOT/'ui/whale_ui_theme.tres','Theme',p['image'])
    items=unique_pairs(line.split(' = ',1) for line in main.splitlines())
    expected_items={'AltarPanel/base_type':'&"PanelContainer"','MirrorPanel/base_type':'&"PanelContainer"'}
    need(sub.keys()==p['styles'].keys()==STYLE_ITEMS.keys(),'Theme styles')
    for name,style in p['styles'].items():
        rect=style['rect']
        panels.frame(rect,(24,24),(24,24))
        m=style['patch_margin']
        need(m==dict.fromkeys(('left','top','right','bottom'),8) and
             m['left']+m['right']<rect[2] and m['top']+m['bottom']<rect[3],name+': patch margins')
        typ,props=sub[name]
        expected_props={'region_rect':rect2(rect),'texture':'ExtResource("sheet")'}
        for side,value in m.items():
            for prefix in ('texture','content'):
                expected_props[f'{prefix}_margin_{side}']=f'{value:.1f}'
        need(typ=='StyleBoxTexture' and expected_props==props,name+': StyleBoxTexture')
        need(style['theme_items']==STYLE_ITEMS[name],name+': theme items')
        expected_items.update(dict.fromkeys(STYLE_ITEMS[name],f'SubResource("{name}")'))
    need(items==expected_items,'Missing or incorrect Theme bindings')
    panels.done()


def rebuild_check():
    rebuilt=products()
    manifest=unique_pairs((name,digest) for digest,name in
                          (line.split('  ',1) for line in (ROOT/'SHA256SUMS').read_text().splitlines()))
    runtime={str(p.relative_to(ROOT)) for folder in ('ui','vfx') for p in (ROOT/folder).iterdir()
             if p.suffix in {'.png','.tres','.json'}}
    need(set(rebuilt)==set(manifest)==runtime|{PLATE} and len(rebuilt)==15,'Generated file inventory')
    for name,data in rebuilt.items():
        actual=(ROOT/name).read_bytes()
        need(hashlib.sha256(data).hexdigest()==manifest[name]==hashlib.sha256(actual).hexdigest() and data==actual,
             name+': SHA-256 / byte mismatch')
    return len(rebuilt)


# Runtime checks stay opt-in. The transient project carries only the two import directories.
PROBE='''extends SceneTree

func _initialize() -> void:
    var ok := true
    for stem in ["vfx_combat_impact", "vfx_world_magic"]:
        var base := "res://vfx/" + str(stem)
        var data = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
        var frames := load(base + ".tres") as SpriteFrames
        if frames == null:
            ok = false
            continue
        for key in data.animations:
            var spec = data.animations[key]
            if not frames.has_animation(key) or frames.get_frame_count(key) != spec.frames.size():
                ok = false
                continue
            ok = ok and frames.get_animation_loop(key) == spec.loop and frames.get_animation_speed(key) == spec.fps
            for i in spec.frames.size():
                var atlas := frames.get_frame_texture(key,i) as AtlasTexture
                var r = spec.frames[i].rect
                ok = ok and atlas != null and atlas.atlas != null and atlas.region == Rect2(r[0],r[1],r[2],r[3])
                ok = ok and frames.get_frame_duration(key,i) == spec.frames[i].duration
    var theme := load("res://ui/whale_ui_theme.tres") as Theme
    var panels = JSON.parse_string(FileAccess.get_file_as_string("res://ui/ui_panels.json"))
    if theme == null:
        ok = false
    else:
        for spec in panels.styles.values():
            for binding in spec.theme_items:
                var bits = binding.split("/")
                var box := theme.get_stylebox(bits[2],bits[0]) as StyleBoxTexture
                var r = spec.rect
                ok = ok and box != null and box.texture != null and box.region_rect == Rect2(r[0],r[1],r[2],r[3])
                for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
                    ok = ok and box.get_texture_margin(side) == 8.0
    for file in ["hud_icons_sheet","keycaps_sheet","whale_requiem_title_logo"]:
        ok = ok and load("res://ui/" + file + ".png") is Texture2D
    print("WHALE_GODOT_OK" if ok else "WHALE_GODOT_FAILED")
    quit(0 if ok else 1)
'''


def godot_check(argument):
    exe=shutil.which(argument) or str(Path(argument).expanduser().resolve())
    need(Path(exe).is_file(),f'Godot executable missing: {argument}')
    with tempfile.TemporaryDirectory(prefix='.godot-probe-',dir=ROOT) as work:
        directory=Path(work)
        env=os.environ.copy()
        for var in ('HOME','XDG_DATA_HOME','XDG_CONFIG_HOME','XDG_CACHE_HOME','TMPDIR'):
            location=directory/('local_'+var.lower())
            location.mkdir()
            env[var]=str(location)
        for group in ('ui','vfx'):
            shutil.copytree(ROOT/group,directory/group,ignore=shutil.ignore_patterns('*.import'))
        (directory/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Whale UI Probe"\n'
                                              '[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
        (directory/'probe.gd').write_text(PROBE)
        for args in (['--version'],['--headless','--path',work,'--import'],
                     ['--headless','--path',work,'--script','res://probe.gd']):
            res=subprocess.run([exe,*args],cwd=work,env=env,capture_output=True,text=True,timeout=90)
            log=res.stdout+res.stderr
            need(not res.returncode and 'ERROR:' not in log,f'Godot {args[0]} ({res.returncode}): {log}')
            if args==['--version']:
                need(re.match(r'4\.4(?:\.|$)',log.strip()),'Expected Godot 4.4.x: '+log)
            if '--script' in args:
                need('WHALE_GODOT_OK' in log,'Godot probe did not finish')


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot',nargs='?',const='godot',metavar='EXECUTABLE',help='Run the optional Godot 4.4.x importer/probe')
    args=parser.parse_args()
    images=scan_png()
    print('PASS  8 RGBA PNGs, alpha, native palettes, geometry and 3x preview')
    for stem,expected in [('vfx_combat_impact',COMBAT),('vfx_world_magic',WORLD)]:
        verify_vfx(Atlas('vfx/'+stem,images),expected)
    print('PASS  12 animations / 68 distinct drawings within their strips, 68 atlas references, timing and loops')
    verify_ui(images)
    print('PASS  24 HUD tiles, 20 keycaps, 6 nine-slices and Godot Theme bindings')
    print(f'PASS  {rebuild_check()} generated files match manifest and in-memory rebuild byte for byte')
    if args.godot:
        godot_check(args.godot)
        print('PASS  Godot 4.4.x import and runtime resource probe')
    else:
        print('SKIP  optional Godot runtime probe (--godot)')


if __name__=='__main__':
    try:
        main()
    except (ValueError,OSError,KeyError,IndexError,TypeError,subprocess.TimeoutExpired) as error:
        sys.exit('FAIL  '+str(error))
