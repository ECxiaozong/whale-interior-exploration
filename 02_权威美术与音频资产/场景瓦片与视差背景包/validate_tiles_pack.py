"""Inspect delivered bytes, then import a clean temporary project with Godot 4.4.1."""
import argparse
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
from PIL import Image

ROOT = Path(__file__).resolve().parent
ACTS = ('act1_mouth','act2_stomach','act3_lung','act4_heart','act5_brain','act6_requiem')
NAMES = ('Hard Bone','Soft Flesh','Slick Hard','Mucus Soft')
BITS = ('top_side','top_right_corner','right_side','bottom_right_corner','bottom_side',
        'bottom_left_corner','left_side','top_left_corner')
FRAMES = {'fishbone':'up down left right','bone_crate':'idle','salt':'intact dissolving shards',
          'spring_plug':'seated pulled','bone_platform':'intact cracked collapse','orange':'idle glint',
          'candle':'unlit flame_1 flame_2 flame_3','teeth_gate':'upper lower','heavy_hatch':'locked loose',
          'rust_anchor':'locked loose','altar_white':'rest pulse','altar_blood':'rest pulse'}
PANORAMAS = ('fa_tier1_whale_tree', 'fa_tier2_poolrooms_canopy', 'fa_tier3_sky_crown')
SOFT_LAYERS = {'parallax/act1_mouth/bg_mid.png': 252, 'parallax/act1_mouth/bg_near.png': 245}
MATCHING_EDGES = {'parallax/act1_mouth/bg_mid.png', 'parallax/act4_heart/bg_near.png'}
# The last three slots have resource metadata but are excluded by the runtime index.
WALL_PADDING = {(7, 4), (8, 4), (9, 4)}
REPORT=ROOT/'输出报告.md'
def require(ok,msg):
    if not ok:raise ValueError(msg)
def tile(im,x,y):
    return im.crop((16*x,16*y,16*x+16,16*y+16))

def check_decor_slices(sheet, stem='extra_props_decor_sheet'):
    meta = json.loads((ROOT / f'props/{stem}.json').read_text(encoding='utf-8'))
    require(meta['tile_px'] == 16 and meta['sheet_size'] == list(sheet.size), 'decor sheet metadata')
    alpha = sheet.getchannel('A')
    remaining = alpha.copy()
    occupied = Image.new('1', sheet.size)
    for name, (x, y, w, h) in meta['sprites'].items():
        require(all(type(v) is int and v % 16 == 0 for v in (x, y, w, h)), name + ' grid')
        require(w > 0 and h > 0 and 0 <= x <= sheet.width-w and 0 <= y <= sheet.height-h, name + ' rect')
        box = (x, y, x+w, y+h)
        require(not occupied.crop(box).getbbox(), name + ' overlap')
        require(alpha.crop(box).getbbox(), name + ' blank')
        occupied.paste(1, box)
        remaining.paste(0, box)
    require(not remaining.getbbox(), '装饰图集含未登记的可见像素')
    return len(meta['sprites'])

def static_checks(results):
    sizes={'tilesets/wall_2x2_autotile_sheet.png':(320,160),'tilesets/fluid_water_acid_sheet.png':(80,32),
           'tilesets/cavern_arch_midground_sheet.png':(320,320),
           'props/props_sheet.png':(256,64),'props/extra_props_decor_sheet.png':(160,96),
           'props/organ_landmarks.png':(192,256),
           'source/organ_relief.png':(480,192),
           '00_瓦片与视差总览检视图.png':(1920,1080)}
    for act in ACTS:
        for depth in ('far','mid','near'): sizes[f'parallax/{act}/bg_{depth}.png']=(320,180)
    for n,sz in [('socket',(64,40)),('pupil',(16,16))]:
        sizes[f'parallax/act5_brain/abyss_eye_{n}.png']=sz
    temple_opaque = {
        'act5_temple/act5_lower_materials.png': (512, 64),
        'act5_temple/act5_upper_materials.png': (512, 64),
        'act5_temple/bg_memory_vault.png': (512, 288),
        'act5_temple/bg_a5_23_dual_realm.png': (512, 576),
        'act5_temple/bg_lower_cthulhu.png': (512, 144),
        'act5_temple/bg_upper_sanctuary.png': (512, 144),
        'act5_temple/tile_flesh_lower.png': (64, 64),
    }
    sizes.update(temple_opaque)
    sizes.update({'act5_temple/prop_sakura_tree.png': (64, 64),
                  'act5_temple/prop_spider_lily_tree.png': (64, 64),
                  'props/mural_shrimp_grant.png': (80, 48), 'props/shrine_shrimp.png': (48, 48)})
    panoramas = {f'parallax/frutiger_aero/{name}.png' for name in PANORAMAS}
    sizes.update(dict.fromkeys(sorted(panoramas), (512, 288)))
    actual={p.relative_to(ROOT).as_posix() for p in ROOT.rglob('*.png') if not any(
        part.startswith('.') for part in p.relative_to(ROOT).parts)}
    require(actual==set(sizes),f'PNG 清单差异 {actual.symmetric_difference(sizes)}')
    images={}
    for path,size in sizes.items():
        with Image.open(ROOT/path) as check:
            require(check.format=='PNG',path);check.verify()
        with Image.open(ROOT/path) as im:
            im.load()
            require(im.size==size and im.mode=='RGBA',f'{path} size/mode')
            images[path]=im.copy()
            alphas=im.getchannel('A').getextrema()
            if path in temple_opaque or path in panoramas or 'bg_far' in path or path.startswith(('00_','source/')):
                require(alphas==(255,255),path+' opaque')
            else:
                require(alphas==(0,SOFT_LAYERS.get(path,255)),path+' alpha')
                rgb=im.convert('RGB')
                hidden=im.getchannel('A').point(lambda a:255 if a==0 else 0)
                require(Image.composite(rgb,Image.new('RGB',im.size),hidden).getbbox() is None,path+' hidden RGB')
    results.append(f'{len(sizes)} 张 PNG 全部通过签名、完整解码、RGBA、尺寸和透明底检查。')
    landmarks = images['props/organ_landmarks.png']
    require(check_decor_slices(landmarks, 'organ_landmarks') == 12, '分幕建筑数量')
    require(not any(landmarks.getchannel('A').histogram()[1:255]), '分幕建筑须为硬透明')
    results.append('分幕建筑 12 个切片通过透明度、重叠和空白检查，镜宫回廊为单屏不透明远景。')
    decor_count = check_decor_slices(images['props/extra_props_decor_sheet.png'])
    results.append(f'装饰图集的 {decor_count} 个切片均按 16 px 网格对齐，互不重叠，覆盖全部可见像素。')
    for act in ACTS:
        for layer in ('far','mid','near'):
            path=f'parallax/{act}/bg_{layer}.png'
            im=images[path]
            require(len(im.getcolors(100000))>=4,act+' empty layer')
            if path in MATCHING_EDGES:
                require(im.crop((0,0,1,180)).tobytes()==im.crop((319,0,320,180)).tobytes(),path+' edge match')
            if layer!='far':
                hist=im.getchannel('A').histogram()
                require(.005 < (57600-hist[0])/57600 < .85,path+' matte coverage')
                if path not in SOFT_LAYERS:
                    require(sum(hist[1:255])==0,path+' matte alpha')
    results.append('六幕共 18 层。远层全不透明，中、近层保留透明窗口，口腔中、近层使用柔光透明度。另有 3 张 512 × 288 不透明世界树全景图。')
    meta=json.loads((ROOT/'props/props_sheet.json').read_text())
    sheet=images['props/props_sheet.png']
    require(meta['size']==list(sheet.size) and meta['image']=='props_sheet.png','props meta')
    occupied=set();require(set(meta['sprites'])==set(FRAMES),'prop inventory')
    count=0
    for name,states in FRAMES.items():
        frames=meta['sprites'][name]['frames'];sequence=[]
        require([f['state'] for f in frames]==states.split(),name+' states')
        size=32 if name in ('heavy_hatch','rust_anchor','altar_white','altar_blood') else 16
        for frame in frames:
            x,y,w,h=frame['rect']
            require(w==h==size and x%size==y%size==0 and 0<=x<=sheet.width-w and 0<=y<=sheet.height-h,name+' rect')
            cells={(i,j) for i in range(x,x+w,16) for j in range(y,y+h,16)}
            require(not occupied.intersection(cells),name+' overlap');occupied.update(cells)
            sub=sheet.crop((x,y,x+w,y+h));require(sub.getbbox() is not None,name+' blank')
            sequence.append(sub.tobytes());count+=1
        require(len(set(sequence))==len(sequence),name+' duplicate states')
    results.append(f'{len(meta["sprites"])} 组道具、{count} 个状态切片均在格内、互不重叠，各组状态像素可区分。')
    tres=(ROOT/'tilesets/wall_2x2_tileset.tres').read_text()
    require('[gd_resource type="TileSet"' in tres,'TileSet header')
    props=dict(re.findall(r'^([^\n=]+?) = (.+)$',tres,re.M))
    walltxt=tres.split('[sub_resource type="TileSetAtlasSource" id="Wall"]')[1].split('[sub_resource')[0]
    data=dict(re.findall(r'^([^\n=]+?) = (.+)$',walltxt,re.M))
    for i,(name,typ) in enumerate(zip(('can_shrimp_recoil','can_octo_cling','material_name'),(1,1,4))):
        require(props[f'custom_data_layer_{i}/name']==json.dumps(name) and props[f'custom_data_layer_{i}/type']==str(typ),name)
    # Build the expected masks independently from all 256 neighbourhoods.
    expected=set()
    for mask in range(256):
        peers={i for i in range(8) if mask&(1<<i)}
        expected.add(tuple(i for i in sorted(peers) if i%2==0 or {(i-1)%8,(i+1)%8}<=peers))
    wall=images['tilesets/wall_2x2_autotile_sheet.png']
    for m,name in enumerate(NAMES):
        masks=set();images_seen=set()
        require(props[f'physics_layer_{m}/collision_layer']==str(1<<m),'physics bit')
        for xx in range(10):
            for yy in range(5):
                x=xx+(m%2)*10;y=yy+(m//2)*5;k=f'{x}:{y}/0';im=tile(wall,x,y)
                require(data[k]=='0' and data[k+'/terrain_set']==str(m) and data[k+'/terrain']=='0',k)
                mask=tuple(i for i,b in enumerate(BITS) if data.get(f'{k}/terrains_peering_bit/{b}')=='0')
                if (xx, yy) not in WALL_PADDING:
                    masks.add(mask);images_seen.add(im.tobytes())
                for i,val in enumerate((str(m in (0,2)).lower(),str(m in (0,1)).lower(),json.dumps(name))):
                    require(data[f'{k}/custom_data_{i}']==val,k+' custom')
                require(data[f'{k}/physics_layer_{m}/polygon_0/points']=='PackedVector2Array(-8, -8, 8, -8, 8, 8, -8, 8)',k+' polygon')
                if (xx, yy) in WALL_PADDING:
                    continue
                for i in mask:
                    if i%2==0:
                        edge=[[(v,0),(15,v),(v,15),(0,v)][i//2] for v in range(2,14)]
                        require(all(im.getpixel(pt)[3]>0 for pt in edge),k+' transparent internal seam')
        require(masks==expected and len(images_seen)==47,name+' terrain coverage or duplicate art')
    require(props['tile_size']=='Vector2i(16, 16)','tile size')
    results.append('四种墙面共 200 格。每材质包含 47 种有效邻接形态和 3 个预留格。逐格核对了碰撞与属性，并检查了有效格的像素和连接边。')
    fluids=images['tilesets/fluid_water_acid_sheet.png']
    for a in range(2):
        sequence=[tile(fluids,x,a) for x in range(5)]
        require(len({im.tobytes() for im in sequence})==5,'fluid frames')
        require(all(im.getchannel('A').getextrema()[0]==0 for im in sequence[:4]),'surface alpha')
        require(sequence[-1].getchannel('A').getextrema()[0]>0,'fluid body holes')
        require(props[f'0:{a}/animation_columns']=='4' and props[f'0:{a}/animation_frames_count']=='4','fluid resource frames')
    results.append('清水与胃酸各有 4 个不同的表面帧和 1 个主体格。表面上方透明，主体格可铺满。')
    # Follow every external dependency from the shipped scenes, even before import.
    resources=[ROOT/'tilesets/wall_2x2_tileset.tres',*sorted(ROOT.rglob('*.tscn'))]
    for resource in resources:
        for dep in re.findall(r'\[ext_resource [^\]]*path="([^"]+)"',resource.read_text()):
            require(not Path(dep).is_absolute() and (resource.parent/dep).is_file(),str(resource)+' -> '+dep)
    for act in ACTS:
        scene=(ROOT/'parallax'/act/'parallax.tscn').read_text()
        require(scene.count('repeat_size = Vector2(320, 0)')==3 and 'texture_filter = 1' in scene,act+' scene')
    socket=images['parallax/act5_brain/abyss_eye_socket.png'].getchannel('A')
    pupil=images['parallax/act5_brain/abyss_eye_pupil.png'].getchannel('A')
    offsets={(round(8*r*math.cos(math.radians(a))),round(2*r*math.sin(math.radians(a))))
             for a in range(360) for r in (0,.25,.5,.75,1)}
    visible=[(x,y) for x in range(16) for y in range(16) if pupil.getpixel((x,y))]
    for dx,dy in offsets:
        require(all(socket.getpixel((24+dx+x,12+dy+y))==255 for x,y in visible),'pupil overhang')
    results.append(f'场景外部依赖均存在，六幕最近邻和重复间距正确。抽查 {len(offsets)} 个瞳孔偏移位置，均未越出眼窝。')
    return {path:list(size) for path,size in sizes.items() if path.startswith(('tilesets/','props/','parallax/','act5_temple/'))}

def rebuilt_files():
    with tempfile.TemporaryDirectory(dir=ROOT,prefix='.rebuild-') as temp:
        work=Path(temp)
        entry=work/'build_tiles_and_parallax.py'
        shutil.copyfile(ROOT/entry.name,entry)
        shutil.copytree(ROOT/'source',work/'source')
        proc=subprocess.run([sys.executable,'-B',str(entry)],cwd=work,capture_output=True,text=True,timeout=120)
        require(proc.returncode==0,'重建失败 '+proc.stderr)
        outputs=[f for f in work.rglob('*') if f.is_file() and f!=entry]
        for f in outputs:
            rel=f.relative_to(work)
            require(f.read_bytes()==(ROOT/rel).read_bytes(),f'重建字节差异 {rel}')
        return len(outputs)

def godot_test(textures,binary):
    exe=Path(binary).expanduser().resolve()
    require(exe.is_file(),'未找到 Godot 可执行文件 '+str(exe))
    with tempfile.TemporaryDirectory(dir=ROOT,prefix='.godot-qa-') as tmp:
        work=Path(tmp);project=work/'project';project.mkdir()
        for folder in ('tilesets','props','parallax','act5_temple'):
            shutil.copytree(ROOT/folder,project/'pack'/folder)
        scenes=sorted(p.relative_to(project/'pack').as_posix() for p in (project/'pack').rglob('*.tscn'))
        (project/'inventory.json').write_text(json.dumps(dict(textures=textures,scenes=scenes)))
        shutil.copyfile(ROOT/'qa/probe.gd',project/'probe.gd')
        (project/'project.godot').write_text('''config_version=5
[application]
config/name="WhalePackQA"
[debug]
file_logging/enable_file_logging=false
[rendering]
renderer/rendering_method="gl_compatibility"
textures/canvas_textures/default_texture_filter=0
''')
        # Isolate editor_data in an official self-contained editor copy.
        if exe.parent.name=='MacOS' and exe.parents[2].suffix=='.app':
            bundle=exe.parents[2]
            shutil.copytree(bundle,work/bundle.name,symlinks=True)
            local=work/bundle.name/exe.relative_to(bundle)
        else:
            local=work/exe.name;shutil.copy2(exe,local)
        (work/'_sc_').touch()
        env=os.environ.copy()
        # In 4.4, OS_MacOS uses "." for Godot data/cache if HOME is absent.
        env.pop('HOME',None)
        if sys.platform=='darwin':
            for folder in ('cache','feature_profiles'):
                (project/'Godot'/folder).mkdir(parents=True)
        env.update(TMPDIR=str(work),XDG_CONFIG_HOME=str(work),XDG_CACHE_HOME=str(work),XDG_DATA_HOME=str(work))
        def run(args):
            p=subprocess.run([str(local),'--headless',*args],cwd=project,env=env,stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,text=True,timeout=120)
            out=p.stdout
            if sys.platform=='darwin' and p.returncode==-6 and not out:
                out='SIGABRT。macOS 应用启动中止，未收到资源加载结果。'
            errors = re.findall(r'^.*(?:SCRIPT ERROR|ERROR):.*$',out,re.M)
            if p.returncode or errors:
                detail = '\n'.join(errors) if errors else out[-2500:]
                raise RuntimeError(f'Godot {" ".join(args)} 返回 {p.returncode}。'+(detail or '进程未输出引擎日志。'))
            return out
        run(['--path','.','--import'])
        ver=run(['--version']).strip()
        require(ver.startswith('4.4.1.'),'实际版本 '+ver)
        out=run(['--path','.','--script','res://probe.gd'])
        require('WHALE_QA_PASS' in out,'未收到引擎验收成功标记')
        return next(line for line in out.splitlines() if line.startswith('WHALE_QA_PASS'))

def main():
    default=Path.home()/'Applications/Godot-4.4.1.app/Contents/MacOS/Godot'
    parser=argparse.ArgumentParser()
    parser.add_argument('--godot',default=str(default if default.exists() else shutil.which('godot') or default))
    parser.add_argument('--static',action='store_true',help='只校验交付文件，跳过引擎导入')
    parser.add_argument('--rebuild',action='store_true',help='在独立目录重建并比较输出字节')
    args=parser.parse_args()
    results=[];ok=False
    try:
        tex=static_checks(results)
        if args.rebuild:
            results.append(f'独立目录重建比较 {rebuilt_files()} 个资源文件，逐字节一致。')
        if not args.static:
            results.append('Godot 4.4.1 headless 实机验收通过。'+godot_test(tex,args.godot))
        ok=True
    except (ValueError,OSError,RuntimeError,KeyError,subprocess.TimeoutExpired) as exc:
        results.append('未通过完整验收。'+str(exc))
    inventory=['tilesets/　墙面和流体图集、TileSet、最近邻 TileMapLayer 场景。',
               'props/　道具、分幕建筑图集与同名 JSON 切片清单。',
               'act5_temple/　双界神殿材质、装饰与单屏镜宫回廊。',
               'parallax/　六个器官目录，每幕三张背景和可实例化场景。大脑另含巨眼资源，frutiger_aero/ 收录三张世界树全景图。',
               '包根目录　1920 × 1080 总览图、README、生成器和验证器。source/ 保存六幕明度底纹，qa/ 保存引擎探针。']
    def bullets(items):return '\n'.join('- '+s for s in items)
    REPORT.write_text('# 《鲸魂曲》场景包输出报告\n\n## 交付清单\n\n'+bullets(inventory)+
                      '\n\n## 本次质检\n\n'+bullets(results)+'\n')
    print('\n'.join(results))
    return 0 if ok else 1
if __name__=='__main__':sys.exit(main())
