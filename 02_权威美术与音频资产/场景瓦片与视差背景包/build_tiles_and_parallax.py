"""Whale Requiem. Native-resolution pixel artwork; Python 3 + Pillow."""
import json
import math
import random
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent
NEAREST = Image.Resampling.NEAREST
ACTS = ('act1_mouth', 'act2_stomach', 'act3_lung', 'act4_heart', 'act5_brain', 'act6_requiem')
MATERIALS = ('Hard Bone', 'Soft Flesh', 'Slick Hard', 'Mucus Soft')
# Clockwise from north; corner bits only survive when both incident sides join.
BITS = ('top_side','top_right_corner','right_side','bottom_right_corner',
        'bottom_side','bottom_left_corner','left_side','top_left_corner')
OFFSETS = ((0,-1),(1,-1),(1,0),(1,1),(0,1),(-1,1),(-1,0),(-1,-1))
def canonical(mask):
    for k in (1,3,5,7):
        if not (mask & (1 << (k-1)) and mask & (1 << ((k+1)%8))):
            mask &= ~(1 << k)
    return mask

# First nine tiles form a solid three-by-three stamp when copied as a unit.
def neighbors(cells,x,y):
    return canonical(sum(1<<k for k,(dx,dy) in enumerate(OFFSETS) if (x+dx,y+dy) in cells))
square = {(x,y) for x in range(3) for y in range(3)}
nine = [neighbors(square,x,y) for y in range(3) for x in range(3)]
shapes = nine + [0] + sorted(set(map(canonical,range(256))) - set(nine) - {0})
def atlas_xy(m,i):
    # First 3x3 cells of a 10x5 material panel are the visual nine-patch.
    places = [(x,y) for y in range(3) for x in range(3)]
    places += [(x,y) for y in range(5) for x in range(10) if (x,y) not in places]
    x,y=places[i]
    return x+10*(m%2),y+5*(m//2)

def rgb(h): return tuple(bytes.fromhex(h.lstrip('#')))
def colors(s): return [rgb(h) for h in s.split()]
def blank(size=(16,16)): return Image.new('RGBA',size)
def save(im, path):
    path=ROOT/path
    path.parent.mkdir(parents=True,exist_ok=True)
    im.save(path, optimize=False, compress_level=9)

WALL_PAL = [colors(s) for s in (
    '262a40 455264 677982 8e9c9c bac3b6 deDEC9 f5ebcd',
    '240f29 44162f 6b203d 90314b b5495d d46771 f09589',
    '182b4c 2d4771 506b96 7497bd 9fbfda cde4eb f4fbef',
    '21132d 442344 593252 394749 506c52 7d9d60 b5d187')]
def wall_field(m,variation=0):
    p=WALL_PAL[m]
    im=Image.new('RGBA',(16,16),p[[4,2,3,2][m]])
    d=ImageDraw.Draw(im)
    # Plot motifs on a torus so the grain runs across joined cell boundaries.
    for dx in (-16,0,16):
        for dy in (-16,0,16):
            def poly(pts,c): d.polygon([(x+dx,y+dy) for x,y in pts],p[c])
            def line(pts,c,w=1): d.line([(x+dx,y+dy) for x,y in pts],p[c],w)
            if m==0:
                poly([(1,4),(3,1),(7,0),(8,2),(6,5),(3,7),(1,6)],3)
                poly([(2,4),(4,2),(7,2),(5,5),(3,5)],1)
                line([(2,7),(4,7),(7,5)],5)
                poly([(9,11),(11,8),(14,9),(13,11),(11,13),(9,13)],2)
                line([(9,13),(11,14),(14,12)],5)
                line([(7,8),(6,10),(4,10),(3,12),(1,12)],3)
                line([(14,2),(13,4)],5)
            elif m==1:
                for y in (1,8):
                    poly([(-2,y+8),(1,y+4),(5,y+3),(9,y+3),(14,y),(18,y-1),(14,y+3),(9,y+6),(3,y+6)],1)
                    line([(-2,y+5),(3,y+2),(7,y+2),(11,y+1),(15,y-2)],3,2)
                    line([(2,y+2),(5,y+1),(8,y+1)],4)
                line([(12,9),(14,7)],5)
            elif m==2:
                poly([(-2,11),(5,8),(16,0),(19,1),(11,7),(3,12)],4)
                line([(-1,13),(5,10),(13,4)],5)
                line([(1,12),(5,10),(9,7)],6)
                poly([(1,4),(4,1),(10,-1),(6,2)],2)
                line([(10,14),(15,11)],2)
            else:
                poly([(-1,0),(4,1),(9,-1),(15,0),(18,3),(12,4),(11,6),(10,11),(8,13),(7,11),(8,6),(5,5),(4,8),(2,9),(2,5),(-1,4)],3)
                line([(-1,1),(3,2),(7,1),(11,1),(14,2),(16,2)],4,2)
                line([(9,5),(8,10)],5)
                line([(2,3),(4,3)],6)
                line([(13,12),(15,11)],1)
    if variation:
        # Alter only the central patch; the joining edge always stays identical.
        d.line([(6,10),(7,8),(10,7)],p[(variation+1)%5+1])
        if variation>1: d.line([(5,5),(7,4),(9,4)],p[variation+1])
    return im

def wall(m,mask,var=0):
    im=wall_field(m,var)
    pal=WALL_PAL[m]
    px=im.load()
    for y in range(16):
        for x in range(16):
            distances=(y,15-x,15-y,x)
            active=[(distances[s],s) for s in range(4) if not mask & (1<<(2*s))]
            # A clipped inside corner has its own lit lip, even with all sides present.
            for s in range(4):
                t=(s+1)%4
                if mask&(1<<(2*s)) and mask&(1<<(2*t)) and not mask&(1<<(2*s+1)):
                    active.append((distances[s]+distances[t]-1,s))
                if not mask&(1<<(2*s)) and not mask&(1<<(2*t)):
                    active.append((distances[s]+distances[t]-2,s))
            if not active: continue
            depth,side=min(active)
            if depth<0: px[x,y]=(0,0,0,0)
            elif depth==0: px[x,y]=pal[1 if side in (0,3) else 0]+(255,)
            elif depth==1: px[x,y]=pal[(5 if side in (0,3) else 2)]+(255,)
            elif depth==2 and side==0 and x%7<3: px[x,y]=pal[6]+(255,)
            elif m==3 and depth==2 and side in (1,2): px[x,y]=pal[4]+(212,)
    return im

def fluid(acid,frame,body=False):
    p=colors('173838 325338 538439 78b63b a5de46 dcfc71' if acid else
             '122b4e 19436a 245b83 347ea0 68b7ce b9e6e5')
    im=blank()
    d=ImageDraw.Draw(im)
    for x in range(16):
        crest=4+round((0.8 if acid else 1.45)*math.sin((x+4*frame)*math.tau/16))
        for y in range(16):
            if body or y>=crest:
                c=1 if (x+2*y)%16 in (0,1,2) and y%8 in (2,3) else 0
                if not body:
                    h=y-crest
                    if h==0: c=5 if (x+4*frame)%16<6 else 4
                    elif h<3: c=3
                    elif h<5: c=2
                im.putpixel((x,y),p[c]+((225 if acid else 194) if c<3 else 255,))
    if acid and not body:
        x=3+frame
        if frame==0: d.line((x,5,x+2,5),p[4])
        elif frame in (1,2):
            y=4-frame
            d.ellipse((x,y-1,x+3,y+2),fill=p[2],outline=p[4])
            d.point((x+1,y-1),p[5])
        else:
            d.point([(x-1,1),(x+3,0),(x+5,2)],p[5])
    return im

def make_tiles():
    sheet=blank((320,160))
    for m in range(4):
        for i,mask in enumerate(shapes+[255]*3):
            x,y=atlas_xy(m,i)
            sheet.paste(wall(m,mask,max(0,i-46)),(16*x,16*y))
    save(sheet,'tilesets/wall_2x2_autotile_sheet.png')
    f=blank((80,32))
    for a in range(2):
        for i in range(5): f.paste(fluid(a,i%4,i==4),(16*i,16*a))
    save(f,'tilesets/fluid_water_acid_sheet.png')
    # Relative external resources keep the pack relocatable.
    lines=['[gd_resource type="TileSet" load_steps=5 format=3]','',
           '[ext_resource type="Texture2D" path="wall_2x2_autotile_sheet.png" id="1_w"]',
           '[ext_resource type="Texture2D" path="fluid_water_acid_sheet.png" id="2_f"]','',
           '[sub_resource type="TileSetAtlasSource" id="Wall"]','texture = ExtResource("1_w")',
           'texture_region_size = Vector2i(16, 16)']
    for m,name in enumerate(MATERIALS):
        for i,mask in enumerate(shapes+[255]*3):
            x,y=atlas_xy(m,i)
            k=f'{x}:{y}/0'
            lines += [f'{k} = 0',f'{k}/terrain_set = {m}',f'{k}/terrain = 0',
                      f'{k}/physics_layer_{m}/polygon_0/points = PackedVector2Array(-8, -8, 8, -8, 8, 8, -8, 8)',
                      f'{k}/custom_data_0 = {str(m in (0,2)).lower()}',
                      f'{k}/custom_data_1 = {str(m in (0,1)).lower()}',f'{k}/custom_data_2 = "{name}"']
            for j,b in enumerate(BITS):
                if mask&(1<<j): lines.append(f'{k}/terrains_peering_bit/{b} = 0')
    lines+=['','[sub_resource type="TileSetAtlasSource" id="Fluid"]','texture = ExtResource("2_f")',
            'texture_region_size = Vector2i(16, 16)']
    for y,name in enumerate(('Water','Acid')):
        k=f'0:{y}'
        lines += [f'{k}/0 = 0',f'{k}/animation_columns = 4',f'{k}/animation_frames_count = 4',
                  f'{k}/animation_speed = {6 if y==0 else 5}.0', f'{k}/0/custom_data_2 = "{name}"',
                  f'4:{y}/0 = 0',f'4:{y}/0/custom_data_2 = "{name}"']
    lines += ['','[resource]','tile_size = Vector2i(16, 16)']
    for m,n in enumerate(MATERIALS):
        vals=', '.join(f'{c/255:.4f}' for c in WALL_PAL[m][4])
        lines += [f'physics_layer_{m}/collision_layer = {1<<m}',f'physics_layer_{m}/collision_mask = 0',
                  f'terrain_set_{m}/mode = 0',f'terrain_set_{m}/terrain_0/name = "{n}"',
                  f'terrain_set_{m}/terrain_0/color = Color({vals}, 1)']
    for i,(n,t) in enumerate((('can_shrimp_recoil',1),('can_octo_cling',1),('material_name',4))):
        lines += [f'custom_data_layer_{i}/name = "{n}"',f'custom_data_layer_{i}/type = {t}']
    lines += ['sources/0 = SubResource("Wall")','sources/1 = SubResource("Fluid")']
    (ROOT/'tilesets/wall_2x2_tileset.tres').write_text('\n'.join(lines)+'\n')
    return sheet,f

BONE=colors('252638 444256 686372 91858a bba69e d9c4ad f2dfbd fff0ce')
METAL=colors('151e32 283148 41475a 576274 778b95 a3afa8 683e41 9b5945 c27d50 e6ba7c')
def sprite(name,f,size):
    im=blank((size,size))
    d=ImageDraw.Draw(im)
    P,L,R,E=d.polygon,d.line,d.rectangle,d.ellipse
    b,t=BONE,METAL
    if name=='fishbone':
        # A vertebral base with three curved, pointed ribs. Pivot on cell centre.
        P([(0,14),(2,11),(12,11),(15,13),(14,15),(1,15)],b[0])
        L([(1,13),(13,13)],b[4],2)
        for x,h in [(2,6),(6,1),(11,4)]:
            P([(x,12),(x+1,8),(x+3,h),(x+3,h+4),(x+3,11),(x+2,13)],b[2])
            L([(x+1,11),(x+2,7),(x+3,h)],b[6])
            R((x,12,x+2,14),b[4]); d.point((x,12),b[7])
        return im.transpose([Image.Transpose.FLIP_LEFT_RIGHT,Image.Transpose.FLIP_TOP_BOTTOM,
                             Image.Transpose.ROTATE_90,Image.Transpose.ROTATE_270][f]) if f else im
    if name=='bone_crate':
        R((0,1,15,15),b[0]); R((1,2,14,14),b[2]); R((3,3,12,12),b[1])
        for x in (4,8,11): L((x,4,x,11),b[2])
        for pts in [[(2,3),(12,13)],[(12,3),(3,12)]]:
            L(pts,b[3],3); L(pts,b[5],1)
        for y in (1,12):
            R((1,y,14,y+2),b[4]); L((2,y,13,y),b[6])
            d.point([(2,y+1),(13,y+1)],b[2])
        for x in (1,13): L((x,4,x,11),b[5])
    if name=='salt':
        p=colors('26304d 536183 8691af b2c4d2 d7e4e1 fbf7e6')
        if f<2:
            P([(1,4),(10,1),(14,3),(14,12),(6,15),(1,12)],p[0])
            P([(2,5),(6,7),(6,14),(2,11)],p[2])
            P([(7,7),(13,4),(13,11),(7,14)],p[1])
            P([(2,4),(9,2),(13,3),(6,6)],p[4])
            L([(2,4),(6,6),(13,3)],p[5]); L([(7,7),(8,9),(7,12)],p[3])
            d.point([(10,7),(11,11),(3,8),(5,12)],p[4])
            if f:
                P([(9,1),(15,1),(15,7),(13,8),(12,5),(9,5)],(0,0,0,0))
                L([(9,5),(7,8),(8,10),(5,13)],p[0]); d.point([(11,1),(14,5),(1,14)],p[4])
        else:
            for x,y,s in [(1,10,3),(6,12,3),(10,8,2),(13,13,1),(4,7,1),(11,3,1)]:
                P([(x,y),(x+s,y-1),(x+s,y+1),(x+1,y+2)],p[2]);d.point((x+1,y),p[5])
    if name=='spring_plug':
        # Chitin barb, elastic rings and a fixed collar with a visible open bore.
        E((1,9,14,15),fill=t[0],outline=t[2]); E((2,9,13,13),fill=t[1],outline=t[4])
        E((5,10,10,12),fill=b[0])
        dy=-3 if f else 0
        def path(pts):return [(x,y+dy) for x,y in pts]
        P(path([(4,11),(5,7),(7,5),(12,3),(14,4),(10,5),(10,7),(8,6),(7,11)]),b[2])
        L(path([(5,10),(6,7),(8,5),(12,3)]),b[6])
        for x,y in ((4,9),(3,11)):L(path([(x,y),(x+4,y+1)]),b[4],2)
    if name=='bone_platform':
        p=b
        if f<2:
            P([(0,4),(15,4),(15,9),(12,10),(11,12),(7,10),(3,11),(0,8)],p[1])
            P([(0,4),(15,4),(15,7),(11,8),(5,7),(3,9),(0,7)],p[4])
            L([(0,4),(7,4),(9,5),(15,4)],p[6])
            L([(2,6),(5,5)],p[3]);L([(11,8),(13,7)],p[3])
            if f: L([(9,4),(7,6),(9,7),(6,10)],p[0]);L([(2,4),(4,6),(3,8)],p[1])
        else:
            for x,y,w in ((0,6,4),(6,10,3),(11,7,4),(3,13,2),(13,13,1)):
                P([(x,y),(x+w,y-1),(x+w-1,y+2),(x+1,y+3)],p[2]);L((x,y,x+w-1,y-1),p[5])
    if name=='orange':
        p=colors('462638 8d422f be4928 e56321 fa8d25 fbb740 ffe897 466c47 7f974a')
        E((2,4,13,14),p[0]);E((2,4,13,13),p[2]);E((3,4,12,12),p[3])
        E((3,5,10,10),p[4]);L([(4,8),(5,6),(7,6)],p[5])
        d.point([(10,10),(8,12),(11,8)],p[2]);L([(7,4),(8,2)],p[0])
        P([(8,3),(9,1),(12,1),(14,3),(11,3)],p[7]);L((9,1,12,1),p[8])
        if f:
            L((1,4,3,4),p[6]);L((2,3,2,5),p[6]);d.point((12,11),p[5])
    if name=='candle':
        E((1,11,14,15),b[0]);E((2,11,13,14),t[3]);L([(3,12),(8,13),(12,12)],t[5])
        wax=colors('41304f 715578 ad8e9d cbb4ad efe2c4' if f==0 else '56404a 927265 c1a083 e5c79c f8e7b6')
        R((5,7,10,12),wax[1]);R((5,7,8,11),wax[2]);L([(5,7),(9,7),(9,9)],wax[4])
        L((6,9,6,11),wax[3]); d.point((8,6),t[0])
        if f:
            x=7+(f==2)
            P([(6,6),(6,4),(x+1,1+(f==3)),(x+2,0+(f!=1)),(10,4),(9,6),(8,7)],rgb('e78843'))
            L([(7,5),(x+1,3),(8,6)],rgb('ffe59b'))
    if name=='teeth_gate':
        P([(0,0),(15,0),(15,4),(12,5),(3,4),(0,5)],rgb('5e3347'))
        L([(0,3),(4,2),(9,4),(15,3)],rgb('aa5965'),2)
        for x,w,h in ((0,6,10),(6,6,14),(12,4,9)):
            P([(x,3),(x+w-1,3),(x+w-2,h-3),(x+2,h),(x,h-4)],b[2])
            P([(x,3),(x+w-2,4),(x+2,h-1),(x+1,h-3)],b[5])
            L([(x+1,4),(x+1,6)],b[7])
        if f: im=im.transpose(Image.Transpose.ROTATE_180)
    if name=='heavy_hatch':
        P([(1,8),(5,3),(26,3),(30,7),(30,28),(1,28)],t[0])
        R((2,7,29,27),t[2]);R((4,8,27,25),t[0])
        dy=-2*f
        def h(pts):return [(x,y+dy) for x,y in pts]
        P(h([(3,9),(6,5),(25,5),(28,8),(27,24),(4,25)]),t[3])
        P(h([(5,10),(8,7),(24,7),(26,9),(25,22),(6,23)]),t[1])
        for x in (7,23):
            R((x-2,4+dy,x+2,8+dy),t[0]);L((x-1,4+dy,x+2,4+dy),t[5])
            for y in (10,20):d.point((x,y+dy),t[7])
        for i in range(24):
            r=random.Random(119+i);x=r.randrange(5,26);y=r.randrange(10,24)+dy
            d.point((x,y),t[6+i%2])
        E((11,11+dy,20,20+dy),outline=t[0],width=3)
        E((12,11+dy,19,18+dy),outline=t[4],width=2)
        R((14,10+dy,17,13+dy),t[2]);L((14,10+dy,17,10+dy),t[5])
        for x in (6,22):R((x,25,x+3,27),t[1 if f else 6])
        if f:L([(3,26),(12,25),(23,25)],t[0],2)
    if name=='rust_anchor':
        dx=f;dy=-2*f
        def a(pts):return [(x+dx,y+dy) for x,y in pts]
        P(a([(14,8),(17,8),(18,22),(21,22),(26,18),(24,18),(29,13),(30,20),(28,19),(26,24),(17,29),(15,31),(13,28),(6,25),(3,20),(1,20),(2,13),(8,18),(5,18),(9,22),(14,23)]),t[0])
        P(a([(15,8),(17,8),(17,24),(21,23),(27,18),(26,17),(28,15),(28,20),(26,22),(22,25),(16,28),(15,30),(13,27),(7,24),(3,19),(3,15),(6,18),(5,19),(9,23),(15,25)]),t[6])
        L(a([(15,10),(15,24)]),t[4],2);L(a([(4,17),(7,22),(14,26)]),t[8])
        L(a([(17,25),(22,23),(27,18)]),t[7],2)
        E((12+dx,2+dy,19+dx,9+dy),outline=t[7],width=2)
        L(a([(13,4),(15,3),(17,3)]),t[5])
        L(a([(8,10),(23,9)]),t[2],3);L(a([(9,9),(21,8)]),t[8])
        for i in range(4):
            x=9+i*3;y=22+(i%2)
            E((x+dx,y+dy,x+3+dx,y+3+dy),outline=t[4])
        if f:
            im=im.rotate(10,resample=NEAREST,center=(16,16))
            d=ImageDraw.Draw(im)
            d.point([(1,27),(27,28),(6,29)],b[4])
        else:
            for j in range(3):
                d.ellipse((3+j*2,18+j,6+j*2,21+j),outline=t[3])
    if name.startswith('altar'):
        corrupt=name.endswith('blood')
        p=colors('24162f 452039 6a3049 984054 bd5467 9457ad ce82dd f5b6d9' if corrupt else
                 '253041 3d4c61 5d707c 829395 aab8ae c9cebb e4e4c9 fff4d7')
        # Halo, a whale idol with flippers on a stepped oval plinth.
        d.arc((5,1,26,21),190,350,fill=p[4],width=1)
        for x,y in [(4,10),(6,4),(12,1),(20,1),(27,5),(28,11)]:
            d.point((x,y),p[6] if f else p[3])
        P([(2,26),(6,23),(25,23),(29,26),(29,29),(25,31),(6,31),(2,29)],p[0])
        E((3,24,28,30),p[2]);E((3,23,28,28),p[4]);E((6,21,25,26),p[1]);E((6,20,25,24),p[5])
        P([(5,23),(8,18),(9,11),(12,7),(17,5),(22,8),(24,12),(23,18),(27,22),(23,23),(19,22),(14,24),(9,22)],p[0])
        P([(7,22),(10,17),(11,10),(14,7),(18,7),(22,10),(23,15),(21,18),(24,21),(21,22),(18,20),(14,22),(11,20)],p[3])
        P([(11,12),(13,9),(17,7),(20,9),(21,13),(18,16),(14,16),(11,15)],p[5])
        L([(10,17),(12,16),(13,18),(12,20)],p[4]);L([(21,17),(20,19),(23,21)],p[4])
        if corrupt:
            P([(11,13),(15,10),(17,9),(17,11),(22,12),(19,14),(16,16),(13,15)],p[1])
            E((14,11,19,15),p[6]);L((17,11,16,15),p[0]);d.point((15,12),p[7])
            L([(17,8),(15,10),(17,11)],p[0]);L([(13,16),(15,18),(13,20)],p[1])
            for x,y in ((10,23),(15,24),(21,23)):
                R((x,y,x+2,y+2),b[4]);d.point((x+1,y+1),p[0])
        else:
            for x in (12,18):L([(x,12),(x+1,13),(x+3,12)],p[1])
            L([(15,15),(17,15)],p[3])
        if f:
            for x,y in ((3,15),(27,12),(8,3)):d.point((x,y),p[7])
            L([(12,26),(19,26)],p[7])
    return im

PROPS=[
 ('fishbone','鱼骨尖刺',16,('up','down','left','right')),
 ('bone_crate','硬骨箱',16,('idle',)),('salt','溶盐块',16,('intact','dissolving','shards')),
 ('spring_plug','弹性堵口塞',16,('seated','pulled')),('bone_platform','脆裂骨平台',16,('intact','cracked','collapse')),
 ('orange','小橘子',16,('idle','glint')),('candle','烛台',16,('unlit','flame_1','flame_2','flame_3')),
 ('teeth_gate','鲸齿闸门',16,('upper','lower')),('heavy_hatch','重型活板门',32,('locked','loose')),
 ('rust_anchor','生锈船锚',32,('locked','loose')),('altar_white','白光祭坛',32,('rest','pulse')),
 ('altar_blood','血蚀祭坛',32,('rest','pulse'))]
def make_props():
    sheet=blank((256,64))
    groups={}; art={}
    x=y=0
    for name,label,size,states in PROPS:
        if size==32 and y!=32: x,y=0,32
        if x+len(states)*size>256:x,y=0,y+16
        frames=[]
        for i,state in enumerate(states):
            im=sprite(name,i,size)
            sheet.paste(im,(x,y));art[name,state]=im
            frames.append(dict(state=state,rect=[x,y,size,size]))
            x+=size
        groups[name]=dict(label=label,pivot=[size//2,size//2],frames=frames)
    save(sheet,'props/props_sheet.png')
    (ROOT/'props/props_sheet.json').write_text(json.dumps(dict(image='props_sheet.png',size=list(sheet.size),
        grid=16,coordinate_system='top_left_px',rect_format='x,y,width,height',sprites=groups),
        indent=2,ensure_ascii=False)+'\n')
    return art

# A loop has 319 unique samples + its closing sample. Vector motifs wrap before
# rasterization, including details that extend past the edges of the canvas.
PERIOD=319
class Plane:
    def __init__(self,bg=None):
        self.im=Image.new('RGBA',(PERIOD,180),bg or (0,0,0,0))
        self.d=ImageDraw.Draw(self.im)
    def draw(self,points,ink,width=0):
        pts=[(round(x),round(y)) for x,y in points]
        left,right=min(x for x,y in pts),max(x for x,y in pts)
        for k in range(math.ceil(-right/PERIOD),math.floor((PERIOD-1-left)/PERIOD)+1):
            shifted=[(x+k*PERIOD,y) for x,y in pts]
            if width:self.d.line(shifted,ink,width)
            else:self.d.polygon(shifted,ink)
    def line(self,pts,c,w=1):self.draw(pts,c,w)
    def ell(self,x,y,rx,ry,c):
        for k in range(math.ceil((-x-rx)/PERIOD),math.floor((PERIOD-1-x+rx)/PERIOD)+1):
            cx=x+k*PERIOD
            self.d.ellipse((round(cx-rx),round(y-ry),round(cx+rx),round(y+ry)),fill=c)
    def finish(self):
        out=blank((320,180));out.paste(self.im,(0,0));out.paste(self.im.crop((0,0,1,180)),(319,0))
        return out

def bez(a,b,c,d,n=48):
    return [tuple((1-t)**3*a[j]+3*(1-t)**2*t*b[j]+3*(1-t)*t*t*c[j]+t**3*d[j] for j in (0,1))
            for t in (i/n for i in range(n+1))]
def band(g,ctrl,thick,p,seed=0,taper=True):
    """Cut a tapered ribbon into five stepped planes of colour."""
    pts=bez(*ctrl)
    normals=[]
    for i,(x,y) in enumerate(pts):
        before=pts[max(0,i-1)];after=pts[min(48,i+1)]
        vx,vy=after[0]-before[0],after[1]-before[1];length=math.hypot(vx,vy) or 1
        normals.append((-vy/length,vx/length))
    def edge(k):
        out=[]
        for i,((x,y),(nx,ny)) in enumerate(zip(pts,normals)):
            t=i/48
            breadth=thick*((0.22+0.78*math.sin(math.pi*t)**0.66) if taper else 1)
            breadth*=1+0.08*math.sin(11*t+seed)
            out.append((x+nx*k*breadth,y+ny*k*breadth))
        return out
    g.draw(edge(-1)+edge(1)[::-1],p[0])
    g.draw(edge(-.93)+edge(.64)[::-1],p[1])
    g.draw(edge(-.80)+edge(-.24)[::-1],p[2])
    hi=edge(-.67);g.line(hi[7:19],p[3]);g.line(hi[22:29],p[3])

def tide(x,a=0):
    t=math.tau*x/PERIOD
    return math.sin(t+a)+.49*math.sin(3*t-a)+.21*math.sin(7*t+a)

def shoreline(g,level,amp,p,seed,ceiling=False):
    """Layered strata with broken contour hatching."""
    edge=[(x,level+amp*tide(x,seed)) for x in range(PERIOD+1)]
    end=-1 if ceiling else 181
    g.draw([(0,end)]+edge+[(PERIOD,end)],p[0])
    sign=-1 if ceiling else 1
    for i in range(2):
        ridge=[(x,y+(3+i*5+2*math.sin(x*math.tau*4/PERIOD+seed))*sign) for x,y in edge]
        g.draw(ridge+[(PERIOD,end),(0,end)],p[i+1])
    rng=random.Random(seed)
    for _ in range(65):
        x=rng.randrange(PERIOD);length=rng.randrange(2,13);offset=sign*rng.randrange(1,14)
        g.line([(j,level+amp*tide(j,seed)+offset) for j in range(x,x+length)],p[rng.randrange(3)])

def motes(g,seed,num,p,yr=(13,155)):
    r=random.Random(seed)
    for _ in range(num):
        x=r.randrange(319);y=r.randrange(*yr);c=r.choice(p)
        g.line([(x,y),(x+(r.random()<.22),y)],c)
def relief_source():
    """Collect small value studies from the supplied plate. Runtime is standalone."""
    path=ROOT/'source/organ_relief.png'
    if path.exists():
        with Image.open(path) as im:return im.convert('L')
    ref=ROOT.parent/'美术参考资产包/04_六大器官场景氛围色板与背景元素表.png'
    boxes=((36,24,206,91),(3,0,175,77),(106,4,239,83),(0,0,74,107),
           (5,2,292,45),(185,10,293,87))
    out=Image.new('L',(480,192))
    with Image.open(ref) as plate:
        for i,box in enumerate(boxes):
            x=(48,666,1284)[i%3];y=(226,648)[i//3]
            patch=plate.crop((x+box[0]*2,y+box[1]*2,x+box[2]*2,y+box[3]*2)).convert('L')
            patch=patch.resize((174,96),Image.Resampling.BOX)
            hist=sorted(patch.tobytes())
            low,high=hist[len(hist)//24],hist[len(hist)*23//24]
            patch=patch.point(lambda v:max(0,min(255,round(255*(v-low)/max(1,high-low)))))
            # Fourteen source texels of overlap make a cyclic value field.
            for j in range(14):
                for k in range(96):
                    a=patch.getpixel((j,k));b=patch.getpixel((160+j,k))
                    patch.putpixel((j,k),round(a*j/14+b*(1-j/14)))
            out.paste(patch.crop((0,0,160,96)),((i%3)*160,(i//3)*96))
    save(out.convert('RGBA'),'source/organ_relief.png')
    return out

def mix(a,b,t):return tuple(round(x*(1-t)+y*t) for x,y in zip(a,b))
def relief_value(act,x,y):
    yy=min(95,max(0,int(y*96/180)))
    return RELIEF.getpixel((act%3*160+int(x*160/PERIOD)%160,act//3*96+yy))/255

def tunnel(g,cx,cy,p,act):
    # Anatomy is engraved into the light field using organ-specific value studies.
    # The multicolour bands vary with the anatomical folds rather than forming rings.
    for y in range(180):
        for x in range(PERIOD):
            angle=(x-cx)*math.tau/PERIOD
            radius=math.hypot(math.sin(angle/2)*101,(y-cy)*.74)
            v=relief_value(act,x,y)
            warp=4*math.cos(2*angle+y/21)+3*math.sin(5*angle-y/13)
            k=max(0,min(5.99,(radius+warp)/24+(.45-v)*3.7))
            frac=round((k%1)*3)/3
            c=mix(p[int(k)],p[int(k)+1],frac)
            if v>.71:c=mix(c,p[0],(v-.71)*1.12)
            g.im.putpixel((x,y),c+(255,))

def tooth(g,x,y,w,h,p,bend=0):
    g.draw([(x,y),(x+w,y),(x+w*.84,y+h*.4),(x+w*.61+bend,y+h*.76),(x+w*.36+bend,y+h),(x+w*.22,y+h*.62)],p[0])
    g.draw([(x+1,y),(x+w*.77,y),(x+w*.64,y+h*.47),(x+w*.36+bend,y+h*.91),(x+w*.31,y+h*.58)],p[1])
    g.line([(x+w*.23,y+1),(x+w*.31,y+h*.3),(x+w*.37,y+h*.45)],p[2])

def ship(g,x,y,s,p):
    def pts(points):return [(x+a*s,y+b*s) for a,b in points]
    g.draw(pts([(-44,-8),(-31,-3),(-8,1),(22,-1),(42,-15),(33,1),(18,9),(-16,13),(-34,7)]),p[0])
    for n in (0,3,6):
        g.line(pts([(-37,-4+n),(-16,4+n),(11,3+n),(29,-3+n)]),p[1])
    for a,h in ((-19,26),(4,47),(22,22)):
        g.line(pts([(a,2),(a-7,-h)]),p[0],2)
        g.line(pts([(a-14,-h+6),(a+5,-h+3)]),p[1])
        g.line(pts([(a-7,-h),(a-21,-1)]),p[0])
    g.draw(pts([(-2,-40),(7,-35),(11,-19),(5,-22),(6,-16),(1,-22)]),p[1])
    g.line(pts([(0,-40),(6,-36)]),p[2])
    for i in range(5):g.ell(x+(-17+8*i)*s,y+3*s,s,s,p[2])

def whale(g,x,y,s,p,bones=True):
    """Side profile of a baleen whale, with a forked jaw and articulated spine."""
    def pts(points):return [(x+a*s,y+b*s) for a,b in points]
    if not bones:
        g.draw(pts([(-55,4),(-69,-4),(-81,-14),(-68,-11),(-59,-7),(-60,-19),(-52,-12),(-49,-2),
                    (-28,-10),(-3,-16),(23,-15),(39,-10),(56,-1),(55,3),(30,7),(7,10),
                    (0,22),(-4,23),(-2,10),(-28,10)]),p[1])
        g.line(pts([(20,4),(37,4),(54,1)]),p[0]);g.ell(x+27*s,y-4*s,1,1,p[2]);return
    g.line(pts([(-70,-10),(-55,-3),(-34,-7),(-13,-12),(10,-10)]),p[1],max(1,round(4*s)))
    for i in range(12):
        a=-56+i*5;b=-4-6*math.sin((i/12)*1.6)
        g.line(pts([(a,b-2),(a+1,b+1),(a-2,b+4)]),p[2],max(1,round(s)))
        if i>2:
            g.line(bez(*pts([(a,b+2),(a-9,b+10),(a-10,b+21),(a-3,b+20-i*.22)])),p[1],max(1,round(2*s)))
    g.draw(pts([(-1,-10),(2,-19),(12,-23),(23,-22),(29,-17),(37,-14),(51,-7),(58,0),(39,-4),(21,-8),(13,-4),(6,0),(4,5),(-2,2)]),p[1])
    g.draw(pts([(3,-16),(12,-21),(24,-18),(39,-12),(49,-6),(32,-11),(18,-13),(10,-8)]),p[2])
    g.draw(pts([(8,-14),(13,-17),(18,-15),(17,-10),(11,-8),(7,-10)]),p[0])
    g.line(pts([(3,1),(14,9),(32,11),(51,8),(58,5)]),p[1],max(1,round(3*s)))
    for i in range(10):
        a=17+i*3.6;b=-7+i*.6
        g.draw(pts([(a,b),(a+2.4,b+1),(a+.5,b+4.4)]),p[2])
    g.line(pts([(-52,-3),(-61,-14),(-71,-19)]),p[1],max(1,round(2*s)))

def branch(g,x,y,length,ang,depth,r,p):
    ex=x+math.cos(ang)*length;ey=y+math.sin(ang)*length
    bend=r.uniform(-.25,.25)*length
    pts=bez((x,y),(x+(ex-x)*.38+bend,y+(ey-y)*.3),
             (ex-(ex-x)*.22,ey-(ey-y)*.32), (ex,ey),16)
    g.line(pts,p[0],max(1,depth+1));g.line(pts,p[min(1,len(p)-1)],max(1,depth-1))
    if depth:
        for turn in (-1,1):
            branch(g,ex,ey,length*r.uniform(.56,.78),ang+turn*r.uniform(.31,.76),depth-1,r,p)
    elif len(p)>2:g.ell(ex,ey,1,1,p[2])

def bridge(g,y,reflection=False):
    p=colors('55304d 983b53 c85b67 ec9290' if reflection else '423964 655887 9d89b2 d1bcd0')
    direction=1
    def by(x):return y+direction*(7*math.cos(math.tau*(x-165)/319))
    # Cut the central span above the mirror; the lower span is continuous.
    for x in range(0,319):
        if not reflection and 133<x<183:continue
        yy=by(x)
        g.line([(x,yy-2),(x,yy+3)],p[1]);g.line([(x,yy-2),(x,yy-1)],p[3])
        if x%9==0:g.line([(x,yy),(x-1,yy+2)],p[0])
        if x%16 in (1,2):g.line([(x,yy-3),(x,yy-7)],p[2])
        if x%16 in range(2,15):g.line([(x,yy-6),(x,yy-6)],p[2])
    for x in (18,65,111,205,253,301):
        yy=by(x)
        g.draw([(x-10,yy+2),(x+10,yy+2),(x+5,yy+6),(x+3,yy+17),(x-3,yy+17),(x-4,yy+7)],p[0])
        g.line([(x-7,yy+3),(x-3,yy+6),(x-2,yy+14)],p[2])

def mouth(f,m,n):
    tunnel(f,57,96,colors('507d9a 39698d 275275 1f415f 193550 122940 0e2034'),0)
    # Left-hand tooth gap throws a stepped shaft into the deep water.
    for k,c in [(0,'326489'),(1,'427b9a'),(2,'578fa8')]:
        f.draw([(15+k*3,0),(24+k,0),(88-k*9,146),(51+k*4,142)],rgb(c))
    p=colors('193247 304a5e 496375 69818a')
    for i,(x,w,h) in enumerate([(5,82,137),(82,56,99),(134,40,81),(175,28,62)]):
        band(f,[(x-12,-12),(x+w,14),(x+w,79),(x+16,h)],4-i*.63,p,i)
        band(f,[(x+2,h+2),(x+23,h-8),(x+31,h-12),(x+w*.7,88)],2,p,i)
    shoreline(f,141,7,colors('335675 274662 1b344e'),2)
    motes(f,12,85,colors('47748e 507e99 759ca9'),(30,140))
    # Folded palate and a short dark curtain of individual baleen lamellae.
    q=colors('101d32 1a2c46 29425f 395770')
    for i in range(4):
        band(m,[(-38,-8+7*i),(35,22+i*9),(109,-36+i*7),(177,-12+i*5)],4+i*.45,q,i,False)
    for j in range(40):
        x=164+j*3;tip=24+14*math.sin(j*.093)+5*math.sin(j*.69)
        m.draw([(x,3),(x+4,3),(x+1,tip-4),(x-2,tip)],q[1 if j%4 else 2])
    shoreline(m,9,5,colors('435b68 293c54 17283f'),4,True)
    for x,w,h in ((7,15,27),(28,11,20),(64,18,30),(88,10,16),(291,14,27)):
        tooth(m,x,2,w,h,colors('364458 849394 b8b9a8'),1)
    motes(m,27,38,colors('5a8294 6b93a2 365971'),(40,138))
    p=colors('15253d 304158 546477')
    for x,w,h in ((-5,17,25),(15,12,19),(45,8,12),(138,13,24),(263,18,33),(287,12,19)):
        tooth(n,x,165+6*tide(x,3),w,-h,p,3)
    shoreline(n,164,7,colors('27384b 18263a 0d1728'),3)
    for x in (26,156,243):
        branch(n,x,175,10,-1.3,2,random.Random(x),colors('192b40 304052'))

def stomach(f,m,n):
    tunnel(f,231,101,colors('64613d 584735 643344 63263a 522139 401c32 311929'),1)
    p=colors('401b33 6a283e 8b3d4d a65159')
    for i,(x,y) in enumerate([(34,20),(94,4),(169,-10),(284,-7)]):
        band(f,[(x-35,-18),(x+22,y+56),(x+40,y+64),(x+78,y+28)],9,p,i)
    water=colors('394e34 516934 708c38 96b54a bcd767')
    f.draw([(0,118),(319,118),(319,180),(0,180)],water[1])
    r=random.Random(182)
    for i in range(235):
        y=r.randrange(118,180);x=r.randrange(319);w=r.randrange(2,10+(y-118)//5)
        f.line([(x,y),(x+w,y)],water[r.choice((0,1,2,2,3))])
    # Gleaming lens-shaped tide pools form a broken perspective plane.
    for i,(x,y,w) in enumerate(((216,121,45),(175,125,49),(116,133,34),(72,143,42),(267,148,31))):
        f.draw(bez((x-w,y),(x-w*.5,y-2),(x+w*.3,y-3),(x+w,y-1))+
               bez((x+w,y-1),(x+w*.35,y),(x-w*.45,y+4),(x-w,y)),water[2])
        f.line(bez((x-w*.74,y),(x-w*.2,y-1),(x+2,y-2),(x+w*.4,y-2)),rgb('9dc24b'))
        f.line([(x-3,y+1),(x+6,y+1)],rgb('b7d967'))
    for x,y in ((67,114),(218,118),(259,114)):
        for a in (1,4,8):f.line(bez((x-a*2,y),(x-a,y+a*.4),(x+a,y+a*.4),(x+a*2,y)),water[3])
    q=colors('37172b 69253c 943b50 b55662')
    for i,(x,y,extent) in enumerate([(-36,19,65),(29,1,85),(112,-10,65),(204,-4,94)]):
        band(m,[(x-21,-24),(x+8,y+63),(x+extent*.6,y+60),(x+extent+6,y-14)],8,q,i)
        band(m,[(x-17,-21),(x+3,y+45),(x+extent*.7,y+57),(x+extent+2,y-6)],2.5,q,i+1)
        for j in (0,1,2):
            px=x+12+j*13;py=y+30+(j%2)*8
            m.draw([(px,py-2),(px+3,py-3),(px+2,py+8),(px,py+16-j*3)],q[1])
    # Thin acid vapour is a discontinuous, olive-green stratum above the pool.
    mist=colors('576747 70804a 94a45a')
    for i in range(9):
        x=i*38+3
        m.line(bez((x,116+i%3),(x+23,110),(x-7,106),(x+16,101-(i%3)*3)),mist[i%2])
        m.line([(x+11,121),(x+24,121)],mist[2])
    ship(n,206,154,1.0,colors('201c2c 49323b 766051'))
    shoreline(n,164,9,colors('55313b 352435 211927'),6)
    for x in (19,86,277):
        n.line(bez((x,168),(x+2,150),(x+15,145),(x+11,133)),rgb('332636'),3)

def lung(f,m,n):
    tunnel(f,233,84,colors('81aaa6 698e94 537981 425f76 3b506c 303e59 272e48'),2)
    p=colors('394960 566575 74878b 899897')
    for i in range(5):
        rx,ry=19+i*15,14+i*12
        ctrl=[(232+rx*.6,84-ry),(232-rx*1.45,84-ry),(232-rx*1.32,84+ry),(232+rx*.5,84+ry)]
        band(f,ctrl,2.1+i*.35,p,i)
    # A smaller closed lid foreshadows the live fifth-act eye.
    f.line([(223,83),(229,80),(237,80),(243,83),(235,86),(230,86),(223,83)],p[0])
    f.ell(234,83,2,2,p[2])
    p=colors('3b3c53 736c77 a5a19a c8c4ad')
    for i,(x,w,h) in enumerate([(-9,51,172),(41,44,146),(84,35,122),(121,29,103)]):
        band(m,[(x+w,-17+6*i),(x-13,25),(x-23,91),(x+w*.6,h+13)],8-i*.9,p,i,False)
        for j in range(4):
            xx=x+3+(j-2)**2*2;yy=42+j*16
            m.line([(xx,yy),(xx+2,yy-2)],p[1])
    for i in range(15):
        x=12+(i*47)%316;y=116+(i*23)%45
        ctrl=[(x,y),(x-8,y-13),(x+29,y-18),(x+32,y-39-i%7)]
        pts=bez(*ctrl)
        m.line(pts[4:34],rgb('71999b'));m.line(pts[36:42],rgb('a1bcb1'))
    # Pitted bronchial sponges at the foot of the airway.
    shoreline(n,160,12,colors('625069 493b59 282b43'),1)
    for i in range(62):
        r=random.Random(300+i);x=r.randrange(319)
        y=round(160+12*tide(x,1))+r.randrange(3,22);s=r.randrange(2,5)
        n.ell(x,y,s+1,s,rgb('55465e'));n.ell(x,y,s,s-1,rgb('27283f'))
        n.line([(x-1,y+s),(x+1,y+s)],rgb('79637b'))

def heart(f,m,n):
    tunnel(f,173,81,colors('8a4146 82363f 732a3c 632337 512035 401b2e 35182a'),3)
    # A weathered sacrificial frieze cut directly into the chamber.
    mural=colors('582838 985255 ba7270')
    whale(f,174,60,.63,mural)
    for i in range(8):
        x=98+i*17; y=90
        f.ell(x+2,y-6,2,2,mural[1])
        f.line([(x+1,y-3),(x-2,y+2),(x-5,y+5),(x,y+5)],mural[1],2)
        f.line([(x+1,y-2),(x+4,y),(x+8,y-5)],mural[1])
    for j in range(18):
        a=math.pi*(1.08+j*.048);x=176+54*math.cos(a);y=62+34*math.sin(a)
        f.line([(x,y),(x+math.cos(a)*8,y+math.sin(a)*6)],mural[1])
    p=colors('37162a 682336 96354a ba5760')
    for i in range(3):
        band(m,[(-25,150+i*11),(50,91+i*16),(39,30+i*8),(118,-8+i*4)],8-i,p,i)
    for ctrl in [[(268,-13),(237,30),(218,47),(276,98)],[(302,-13),(269,34),(285,63),(273,96)]]:
        band(m,ctrl,6,p,2,False)
    # Lobed ventricular mass with a descending apex.
    m.draw([(246,53),(256,46),(267,49),(275,57),(282,55),(291,62),(294,76),(290,92),(279,108),
            (270,127),(263,116),(254,107),(241,90),(237,72),(239,60)],p[0])
    m.draw([(243,59),(253,51),(264,54),(273,65),(282,59),(290,66),(291,79),(283,98),(271,117),
            (265,107),(252,96),(242,80)],p[1])
    band(m,[(247,59),(246,75),(254,90),(269,102)],4,p,7)
    for k in range(3):
        branch(m,270,62,15+k,.9+.37*k,2,random.Random(810+k),colors('532033 a34350 c2696a'))
    for x,y in [(41,119),(69,65),(265,17),(305,116)]:
        branch(m,x,y,16,-.72,3,random.Random(x),colors('502536 8b3d47'))
    band(n,[(-31,176),(66,153),(71,133),(159,153)],5,colors('341726 552137 793747 98505a'))
    shoreline(n,164,8,colors('6a2a3b 451d2e 2c1828'),8)

def brain(f,m,n):
    hi=colors('e1c1e1 c7a5cf b391c7 937bae 726598 605785 494773')
    lo=colors('7f3a52 773549 683042 5b293e 49243a 3c2034 2b1b2e')
    for y in range(180):
        for x in range(PERIOD):
            dx=math.sin((x-167)*math.pi/PERIOD)*109
            r=math.hypot(dx,(y-(53 if y<104 else 145))*.7)
            r+=3*math.sin(x*math.tau*3/PERIOD+y/11)
            idx=min(6,int(max(0,r/21+(.42-relief_value(4,x,y))*3)))
            f.im.putpixel((x,y),(hi if y<104 else lo)[idx]+(255,))
    for x,y,l in [(13,86,23),(76,73,17),(239,79,20),(290,93,27)]:
        branch(f,x,y,l,-1.55,4,random.Random(x),colors('8775a5 c6afd4 e7d1e6'))
    motes(f,21,85,colors('d8c4db aa99c0 ebd6e6'),(5,80))
    for x,y in ((41,28),(119,17),(211,34),(266,19)):
        f.line([(x-2,y),(x+2,y)],hi[0]);f.line([(x,y-2),(x,y+2)],hi[0])
    whale(m,66,54,.47,colors('594d71 8a789b c1a8be'),False)
    for i in range(5):
        x=32+12*i;m.ell(x,65,1,1,rgb('9d8aae'));m.line([(x,66),(x-2,69),(x+1,70),(x+4,67)],rgb('9d8aae'))
    bridge(m,80)
    reflected=Plane()
    bridge(reflected,80,True)
    # Reflect each scanline about y=104, with a one-pixel water disturbance.
    for y in range(64,102):
        yy=208-y
        ripple=1 if yy%9 in (0,1) else 0
        row=reflected.im.crop((0,y,PERIOD,y+1))
        m.im.alpha_composite(row,(ripple,yy))
        if ripple:m.im.alpha_composite(row.crop((PERIOD-1,0,PERIOD,1)),(0,yy))
    for x in (13,65,212,281):
        branch(m,x,174,13,-1.49,3,random.Random(x),colors('742c47 aa4458 d67177'))
    r=random.Random(915)
    m.line([(0,104),(319,104)],rgb('6d6187'))
    for i in range(130):
        x=r.randrange(319); y=r.randrange(101,112);w=r.randrange(2,19)
        m.line([(x,y),(x+w,y)],r.choice(colors('857da4 c6afd0 4b3d62 8b475d')))
    shoreline(n,171,4,colors('78344c 47263a 291c31'),3)
    for x in (5,27,261,294):
        branch(n,x,180,17,-1.5,3,random.Random(x+1),colors('3c2033 633249 9c4760'))

def requiem(f,m,n):
    tunnel(f,248,96,colors('d9cccb a29aad 777b9c 5b6186 54466e 403457 302844'),5)
    f.draw([(243,100),(244,83),(248,75),(253,85),(252,97),(255,99)],rgb('e0d7cf'))
    p=colors('363151 50435d 76657b a68a92')
    for i,(x,sc) in enumerate(((290,.7),(311,1.0),(32,1.4))):
        band(f,[(x+4,-10),(x+32*sc,49),(x-7*sc,99),(x-52*sc,142)],4*sc,p,i)
    shoreline(f,139,8,colors('65576f 514460 403655'),3)
    # The skull has a mineral-blue rim on the exit side and a red alarm afterimage.
    whale(m,104,65,1.03,colors('35233f 7d354c b55b64'))
    whale(m,107,63,1.03,colors('2d2944 79819d b3b9c5'))
    # Fractured perspective causeway leading back toward the original tooth gap.
    for j,(x,y,w) in enumerate(((53,147,40),(108,139,36),(155,131,29),(191,123,24),(223,116,20),(244,109,12))):
        m.draw([(x,y),(x+w-5,y-4),(x+w,y-2),(x+8,y+3),(x+3,y+12)],rgb('494058'))
        m.draw([(x,y),(x+w-6,y-5),(x+w,y-3),(x+8,y+2)],rgb('938697'))
        m.line([(x+3,y-1),(x+w-7,y-5)],rgb('b9a4aa'))
        m.line([(x+w*.51,y-3),(x+w*.43,y),(x+w*.56,y+1)],rgb('655468'))
    for i,(x,y,w,h) in enumerate(((15,30,8,15),(57,117,8,12),(187,64,6,11),(209,132,8,13),(267,33,6,13),(287,111,10,14))):
        m.draw([(x,y),(x+w,y+2),(x+w-2,y+h),(x+2,y+h-3)],rgb('70516c'))
        m.line([(x,y),(x+w-2,y+2),(x+w-4,y+6)],rgb('bc858a'))
        m.line([(x+3,y-8),(x+5,y-4)],rgb('645773'))
    p=colors('171c33 38304a 674056 9b5464')
    for x in (-18,23,198,282):
        band(n,[(x,186),(x+26,152),(x+12,156),(x+36,135)],4,p,x)
    shoreline(n,163,10,colors('644256 392c46 1f2037'),7)
    # Red and blue edge lighting stays local so the next interactable reads clearly.
    for x in (7,63,143,245):
        n.line([(x,163+10*tide(x,7)),(x+6,163+10*tide(x+6,7))],rgb('994b61'))

def eye_parts():
    so=blank((64,40));pup=blank((16,16));d=ImageDraw.Draw(so)
    p=colors('211d32 3c2c47 583d56 78536a 997789 b9a6aa d6c6bc')
    for i in range(3):
        upper=bez((2+i*3,21),(12,0+i*4),(44,-5+i*6),(61-i*2,19))
        lower=bez((61-i*2,19),(53,33-i*3),(20,45-i*4),(2+i*3,21))
        d.polygon(upper+lower,p[1+i]);d.line(upper[8:34],p[4],2)
    a=bez((7,20),(22,6),(43,7),(57,19));b=bez((57,19),(45,32),(21,32),(7,20))
    d.polygon(a+b,p[1]);d.polygon(bez((9,20),(23,9),(42,9),(55,19))+bez((55,19),(40,29),(24,30),(9,20)),p[5])
    d.line(b[5:35],p[4]);d.line(a[7:30],p[6])
    for x,y in ((11,20),(17,17),(47,18),(45,24)):
        d.line([(x,y),(x+2,y),(x+3,y+1)],p[4])
    d=ImageDraw.Draw(pup)
    d.ellipse((1,0,14,15),fill=p[0]);d.ellipse((2,1,13,14),fill=rgb('66507a'))
    d.ellipse((4,2,11,13),fill=rgb('9495ac'));d.polygon([(8,2),(10,7),(9,12),(7,14),(6,8)],fill=p[0])
    d.point([(4,4),(5,4),(4,5)],rgb('f2dcca'))
    cropped=pup.crop((1,0,15,16)).resize((11,12),NEAREST)
    pup=blank((16,16));pup.paste(cropped,(2,2))
    return so,pup
def make_scenes():
    global RELIEF
    RELIEF=relief_source()
    scenes=[]
    for i,paint in enumerate((mouth,stomach,lung,heart,brain,requiem)):
        f,m,n=Plane(),Plane(),Plane()
        paint(f,m,n)
        stack=[g.finish() for g in (f,m,n)]
        for layer,im in zip(('far','mid','near'),stack):
            save(im,f'parallax/{ACTS[i]}/bg_{layer}.png')
        scenes.append(stack)
    eye=eye_parts()
    for key,im in zip(('socket','pupil'),eye):
        save(im,f'parallax/{ACTS[4]}/abyss_eye_{key}.png')
    return scenes,eye

EYE_SCRIPT='''extends Node2D
## Assign the player in the inspector or at runtime. Both nodes share a viewport.
@export var target: Node2D
@onready var pupil: Sprite2D = $Pupil

func _process(_delta: float) -> void:
    if not is_instance_valid(target):
        pupil.position = Vector2.ZERO
        return
    var on_screen := target.get_global_transform_with_canvas().origin
    var toward := get_global_transform_with_canvas().affine_inverse() * on_screen
    pupil.position = (toward.limit_length(64.0) / 64.0 * Vector2(8.0, 2.0)).round()
'''
def make_godot_scenes():
    brain_dir=ROOT/'parallax'/ACTS[4]
    (brain_dir/'abyss_eye.gd').write_text(EYE_SCRIPT)
    (brain_dir/'abyss_eye.tscn').write_text('''[gd_scene load_steps=4 format=3]
[ext_resource type="Script" path="abyss_eye.gd" id="1"]
[ext_resource type="Texture2D" path="abyss_eye_socket.png" id="2"]
[ext_resource type="Texture2D" path="abyss_eye_pupil.png" id="3"]
[node name="AbyssEye" type="Node2D"]
texture_filter = 1
script = ExtResource("1")
[node name="Socket" type="Sprite2D" parent="."]
texture = ExtResource("2")
[node name="Pupil" type="Sprite2D" parent="."]
texture = ExtResource("3")
''')
    for act,folder in enumerate(ACTS):
        eye=act==4
        lines=[f'[gd_scene load_steps={5 if eye else 4} format=3]']
        for z in ('far','mid','near'):
            lines.append(f'[ext_resource type="Texture2D" path="bg_{z}.png" id="{z}"]')
        if eye:lines.append('[ext_resource type="PackedScene" path="abyss_eye.tscn" id="eye"]')
        lines+=['[node name="WhaleInterior" type="Node2D"]','texture_filter = 1']
        for i,z in enumerate(('far','mid','near')):
            node=z.title()
            lines += [f'[node name="{node}" type="Parallax2D" parent="."]',
                      f'z_index = {-30+i}',f'scroll_scale = Vector2({(.14,.36,.70)[i]}, 0)',
                      'repeat_size = Vector2(320, 0)','repeat_times = 3',
                      f'[node name="Plate" type="Sprite2D" parent="{node}"]',
                      f'texture = ExtResource("{z}")','centered = false']
            if eye and z=='near':
                lines+=['[node name="Gaze" type="Parallax2D" parent="."]',
                        'z_index = -27','scroll_scale = Vector2(0.70, 0)',
                        '[node name="AbyssEye" parent="Gaze" instance=ExtResource("eye")]',
                        'position = Vector2(164, 48)']
        (ROOT/'parallax'/folder/'parallax.tscn').write_text('\n'.join(lines)+'\n')
    (ROOT/'tilesets/wall_layer.tscn').write_text('''[gd_scene load_steps=2 format=3]
[ext_resource type="TileSet" path="wall_2x2_tileset.tres" id="tiles"]
[node name="WallLayer" type="TileMapLayer"]
texture_filter = 1
tile_set = ExtResource("tiles")
''')

OVERVIEW='00_瓦片与视差总览检视图.png'
def typeset():
    base=Path('/System/Library/Fonts')
    return {k:str(path) for k,path in {
        'cn':base/'STHeiti Light.ttc','bold':base/'STHeiti Medium.ttc',
        'song':base/'Supplemental/Songti.ttc','serif':base/'Supplemental/Baskerville.ttc',
        'mono':base/'Menlo.ttc'}.items()}

def hero_sample():
    # Native 16px overview-only adaptation of the approved idle sprite.
    rows=('.........A......','....ABC.BDBA....','....BDDBBBBA....','....ABDDDDDBAA..',
          '....ABDBBBDEEBB.','....ABDFBBEEFEF.','....ABDFFEEEEEEA','...BBCDGDEEEEEEA',
          '..BDCCCDDEEEEECA','.BDDDDDBBHHHHBB.','AEDCDDDDBBBBBC..','ABBDDBDDBIIBA...',
          '.ABBDDDBDDBBB...','...BFFBBFBEEB...','...AAA.AAAAAA...')
    im=blank();pal=colors('4779f3 0d1020 527ee0 97b8f4 b5cbf5 fff9ed ff9eb5 759be9 f32f40')
    for y,row in enumerate(rows):
        for x,c in enumerate(row):
            if c!='.': im.putpixel((x,y+1),pal[ord(c)-65]+(255,))
    return im

def crop_tile(sheet,x,y):
    return sheet.crop((x*16,y*16,x*16+16,y*16+16))
def room(sheet,scenes,props,m):
    w,h=11,3
    cells={(x,2) for x in range(w)}|{(0,0),(0,1),(1,0),(1,1),(2,0),(8,1),(9,1),(10,0),(10,1)}
    im=scenes[[0,3,2,1][m]][0].crop((36,52,36+16*w,52+16*h))
    im=Image.blend(im,Image.new('RGBA',im.size,(7,11,30,255)),.48)
    for x,y in sorted(cells):
        mask=neighbors(cells,x,y);idx=shapes.index(mask)
        tile=crop_tile(sheet,*atlas_xy(m,idx));im.alpha_composite(tile,(x*16,y*16))
    im.alpha_composite(hero_sample(),(49,16))
    n,s=(('bone_crate','idle'),('candle','flame_1'),('salt','intact'),('orange','idle'))[m]
    im.alpha_composite(props[n,s],(105,16))
    return im

def make_overview(walls,fluids,art,scenes,eye):
    im=Image.new('RGBA',(1920,1080),'#070b1e');d=ImageDraw.Draw(im)
    fonts=typeset();cache={}
    def txt(x,y,string,sz=18,col='#eee7d5',face='cn'):
        key=(face,sz)
        if key not in cache:cache[key]=ImageFont.truetype(fonts[face],sz)
        d.text((x,y),string,font=cache[key],fill=col,anchor='lt')
    def rule(x,y,ex,col='#354054'):d.line((x,y,ex,y),col)
    def paste(asset,x,y,k=1):
        if k!=1:asset=asset.resize((asset.width*k,asset.height*k),NEAREST)
        im.alpha_composite(asset,(x,y))
    pale='#e4e3da';muted='#a2adbf';aqua='#8dcbbb';gold='#d8b786'
    txt(48,26,'W H A L E   R E Q U I E M',15,aqua,'mono')
    txt(46,53,'鲸魂曲',57,pale,'song')
    d.line((232,58,232,104),'#424d60')
    txt(255,57,'场景瓦片与器官视差图谱',38,pale,'song')
    txt(258,106,'ENVIRONMENT ATLAS   /   PIXEL ART & TERRAIN SYSTEMS',13,muted,'mono')
    txt(1522,43,'16 PX    /    GODOT 4.4',21,pale,'mono')
    txt(1522,82,'TERRAIN   ·   PARALLAX   ·   PROPS',14,aqua,'mono')
    rule(48,136,1872)
    txt(48,155,'六幕器官场景',24,pale,'bold');txt(232,162,'THREE-PLANE COMPOSITES',13,aqua,'mono')
    txt(1118,155,'墙面材质矩阵',24,pale,'bold');txt(1304,162,'TERRAIN CONNECT  /  2 × 2',13,gold,'mono')
    d.line((1084,152,1084,664),'#354054')
    names=('口腔起点','胃囊酸海','肺气道风管','心脏脉冲走廊','大脑镜像','倒放归途')
    en=('MOUTH','STOMACH','LUNG','HEART','BRAIN','REQUIEM')
    swatches=('0b1525 0f2f53 2d589e 95cbdf d1c9be','25111f 752a40 97907c 75a733 a4f139',
              '222239 3a486e 8cb4ac c2b3af d4c9bb','26101e 60192e a02b40 bf5a66 de6e75',
              '281220 8b2236 e74356 824de3 e9c6f2','121429 3b2a51 7a379b b19aa7 c2afba')
    for i,stack in enumerate(scenes):
        x=48+344*(i%3);y=194+238*(i//3)
        composite=stack[0].copy()
        for layer in stack[1:]:composite.alpha_composite(layer)
        if i==4:
            composite.alpha_composite(eye[0],(132,28));composite.alpha_composite(eye[1],(158,40))
        paste(composite,x,y)
        txt(x,y+192,f'0{i+1}',17,aqua,'mono');txt(x+35,y+189,names[i],22,pale,'song')
        txt(x+320-len(en[i])*8,y+194,en[i],13,muted,'mono')
        for j,c in enumerate(colors(swatches[i])):d.rectangle((x+j*64,y+222,x+j*64+62,y+224),c)
    for m,n in enumerate(('硬骨壁','软肉壁','光滑硬壁','粘液软壁')):
        x=(1118,1514)[m%2];y=195+(m//2)*151
        paste(room(walls,scenes,art,m),x,y,2)
        txt(x,y+104,n,21,pale,'bold')
        txt(x+113,y+108,('虾反冲  /  章鱼吸附','虾吸能  /  章鱼吸附','虾反冲  /  章鱼打滑','虾吸能  /  章鱼打滑')[m],16,muted)
    rule(1118,491,1872)
    txt(1118,507,'流体循环',22,pale,'bold');txt(1245,512,'4 FRAMES + BODY',13,aqua,'mono')
    txt(1530,507,'追踪巨眼',22,pale,'bold');txt(1651,512,'SOCKET + PUPIL',13,gold,'mono')
    for a in range(2):
        y=550+51*a
        txt(1118,y+8,('海水','胃酸')[a],17,muted)
        for i in range(5):
            x=1182+i*54+(18 if i==4 else 0)
            d.rectangle((x,y,x+32,y+32),'#152137')
            paste(crop_tile(fluids,i,a),x,y,2)
    paste(eye[0],1530,552,2);paste(eye[1],1680,576,2)
    both=eye[0].copy();both.alpha_composite(eye[1],(29,12));paste(both,1736,552,2)
    for x,label in ((1554,'眼窝'),(1674,'瞳孔'),(1756,'视线偏移')):
        txt(x,638,label,15,muted)
    rule(48,681,1872)
    txt(48,701,'机关与交互道具',24,pale,'bold');txt(256,708,'SPRITE STATES',13,gold,'mono')
    txt(1484,705,'16 × 16  /  32 × 32    RGBA',15,muted,'mono')
    captions=('上 · 下 · 左 · 右','可推拉','完整 → 溶解 → 碎裂','塞住 / 拔出','完整 → 裂纹 → 崩碎','微光呼吸',
              '未燃 / 燃烧三帧','上齿 / 下齿','K17  锁紧 / 松动','K17  锁紧 / 松动','静息 / 白光','静息 / 血光')
    for j,(name,label,size,states) in enumerate(PROPS):
        x=48+308*(j%6);y=750+136*(j//6)
        rule(x,y,x+274)
        txt(x,y+9,label,19,pale,'bold')
        txt(x,y+105,captions[j],15,muted)
        for i,state in enumerate(states):
            scale=3 if size==16 else 2
            paste(art[name,state],x+i*(size*scale+13),y+37+(64-size*scale)//2,scale)
    rule(48,1036,1872)
    txt(48,1050,'WHALE REQUIEM   /   ENVIRONMENT ART',13,aqua,'mono')
    txt(1560,1050,'NATIVE GRID    ·    320 × 180',13,muted,'mono')
    save(im,OVERVIEW)

def main():
    w,f=make_tiles()
    props=make_props()
    scenes,eye=make_scenes()
    make_godot_scenes()
    make_overview(w,f,props,scenes,eye)
    print('Built 200 wall tiles, 10 fluid cells, 29 prop frames, 18 parallax layers and eye components.')
if __name__=='__main__':main()
