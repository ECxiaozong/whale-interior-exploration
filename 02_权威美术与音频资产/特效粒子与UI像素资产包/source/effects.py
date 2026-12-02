"""Native 32 px key drawings. A tick is a drawing index, independent of playback FPS."""
from PIL import Image, ImageDraw

ICE = ['#224064', '#256b9a', '#3fb8c9', '#93efe6', '#f3fff1']
BONE = ['#37354f', '#635575', '#a595a2', '#d0c3b8', '#fff1d5']
PLUM = ['#3c284b', '#61355e', '#985777', '#c27a95', '#efa8b1']
RED = ['#551e43', '#9e284e', '#e64758', '#ff9290', '#fff0d7']
ACID = ['#234549', '#347458', '#64aa5c', '#b2d964', '#eeffac']
SEA = ['#243a75', '#346cad', '#559fe9', '#9adef9', '#effffb']
GOLD = ['#7b3a46', '#b35c3e', '#f49545', '#ffd274', '#fff4cd']
VIOLET = ['#442959', '#83294f', '#af3a6a', '#a06fc4', '#df9deb']
MOON = ['#494c83', '#687ac4', '#a2acf0', '#cdd8ff', '#fffae7']


def glint(d, x, y, arm, pal):
    """Faceted four-point spark with unequal primary and secondary axes."""
    if arm < 2:
        d.point((x, y), fill=pal[3])
        return
    d.polygon([(x, y-arm), (x+1, y-1), (x+arm-1, y), (x+1, y+1),
               (x, y+arm), (x-1, y+1), (x-arm+1, y), (x-1, y-1)], fill=pal[2])
    d.line((x, y-arm+1, x, y+arm-1), fill=pal[3])
    d.line((x-1, y, x+1, y), fill=pal[4])


def ring(d, x, y, rx, ry, pal, broken=False):
    box = (x-rx, y-ry, x+rx, y+ry)
    if broken:
        for start, end, tone in [(16, 80, 2), (100, 155, 1), (189, 241, 3), (266, 323, 2)]:
            d.arc(box, start, end, fill=pal[tone])
    else:
        d.ellipse(box, outline=pal[1])
        d.arc(box, 186, 306, fill=pal[3])
        d.arc(box, 12, 82, fill=pal[2])


def shrimp_hard_hitstop(d, i):
    r = [5, 8, 11, 13, 14, 15][i]
    ring(d, 15, 15, r, max(3, r-2), ICE, i >= 3)
    if i < 3:
        # An asymmetric, split-second pressure flare: broad fins taper to a point.
        reach=[11,10,7][i]
        star=[(15,15-reach),(17,12),(23,8),(19,14),(15+reach,15),
              (18,17),(21,23),(16,19),(14,15+reach),(13,18),
              (6,22),(11,16),(15-reach,14),(12,13),(10,8),(14,12)]
        d.polygon(star,fill=ICE[2])
        d.line([(8,20),(14,16),(18,13),(22,9)],fill=ICE[3])
        d.polygon([(14,10),(16,14),(21,15),(16,17),(14,20),(13,16),(10,14),(14,14)],fill=ICE[4])
    else:
        glint(d,15,15,4-i if i<5 else 1,ICE)
    # Directional splinters separate from the pressure front.
    for dx, dy in [(-9,-7),(8,-9),(12,5),(-8,9)]:
        x, y = 15+dx*(i+3)//6, 15+dy*(i+3)//6
        d.line((x, y, x+int(dx/6), y+int(dy/6)), fill=ICE[4 if i<3 else 2])


def shrimp_soft_muffle(d, i):
    # Lobes collapse inward to the contact at the right.
    x = 17+i
    for ox, oy, radius in [(-4,-4,5),(-5,4,5),(1,0,6)]:
        r = max(1, radius-i)
        cx, cy = x+ox+i//2, 16+oy-i//2
        box = (cx-r, cy-r, cx+r, cy+r)
        d.ellipse(box, fill=PLUM[0], outline=PLUM[1])
        d.arc(box, 193, 295, fill=PLUM[3 if i<2 else 2])
    if i < 3:
        d.arc((8+i,11,22+i,22),105,248,fill=PLUM[2])
        d.line([(13+i,15),(13+i,13),(16+i,12),(19+i,13),
                (20+i,16),(18+i,18),(16+i,18),(15+i,16),(17+i,15)],fill=PLUM[3-i//2])
    for j in range(3):
        d.point((6+i+j*2, 12+((j*7+i)%11)-i), fill=PLUM[2])


def rock_shatter(d, i):
    # Each shard follows an individual ballistic arc and tumbles.
    for j,(dx,dy,size) in enumerate([(-11,-5,4),(-5,-11,3),(3,-12,3),(10,-8,4),(12,1,2),(-9,4,2),(3,3,3)]):
        x = 15+dx*(i+1)//6
        y = 15+dy*(i+1)//4+i*i//3
        r = max(1, size-i//3)
        lean = 1 if (i//2+j)%2 else -1
        pts=[(x-r,y+1),(x-r+1,y-r),(x+lean,y-r-1),(x+r,y),(x+lean,y+r)]
        d.polygon(pts, fill=BONE[2], outline=BONE[0])
        d.line(pts[1:3], fill=BONE[4])
        d.point((x,y),fill=BONE[3])
    if i in (1,2):
        glint(d,15,15,3,BONE)


def hippo_hurt_flash(d, i):
    r = [5,8,11,13,15][i]
    ring(d,15,16,r,r-2,RED,i>1)
    if i<2:
        jag=[(12,4),(17,12),(22,7),(20,15),(28,17),(19,18),
             (20,24),(15,20),(9,25),(11,18),(4,15),(12,14)]
        d.polygon(jag,fill=RED[2])
        d.polygon([(13,9),(16,14),(19,12),(17,16),(22,17),
                   (16,18),(12,21),(13,17),(9,15),(14,15)],fill=RED[4])
    if i<3:
        ring(d,15,16,r-2,r-3,[RED[0],RED[2],RED[3],RED[4],RED[4]])
    for j,(x,y) in enumerate([(11-i*2,14-i),(19+i,17+i),(16+i,11-i)]):
        glint(d,x,y,max(1,5-abs(i-j)),RED)


def acid_splash_bubble(d,i):
    # Meniscus, gas blisters and a ruptured crown.
    r=[4,7,9,10,12,14][i]
    ring(d,15,24,r,max(1,r//4),ACID,i>=4)
    for j,(x,y,peak) in enumerate([(10,19,4),(17,15,5),(23,20,3)]):
        phase=i-(j%2)
        if phase<0:
            continue
        cy=y-max(0,phase)*2
        if phase<3:
            rad=max(2,peak-2+phase)
            box=(x-rad,cy-rad,x+rad,cy+rad)
            d.ellipse(box,fill=ACID[0],outline=ACID[2])
            d.arc(box,190,268,fill=ACID[4])
            d.point((x+1,cy+rad-1),fill=ACID[1])
        else:
            rad=peak+phase-2
            d.arc((x-rad,cy-rad,x+rad,cy+rad),195,251,fill=ACID[2])
            d.point((x+rad,cy+1),fill=ACID[3])
            d.point((x-rad,cy+3),fill=ACID[1])


def water_breach_spray(d,i):
    r=[3,6,9,11,13,14][i]
    ring(d,15,24,r,max(1,r//4),SEA,i>2)
    for side in (-1,1):
        def coords(points):
            return [(15+side*x, y) for x,y in points]
        reach = [4,7,10,12,13,14][i]
        crest = [17,11,7,9,13,18][i] + (2 if side<0 else 0)
        if i<4:
            shape=coords([(1,24),(reach-3,crest+6),(reach,crest),(reach-1,crest+7),(reach-3,crest+11),(5,24)])
            d.polygon(shape,fill=SEA[2])
            d.line(shape[:3],fill=SEA[4])
            d.line(shape[3:5],fill=SEA[1])
        x=15+side*reach
        d.line((x,crest-4,x+side,crest-6),fill=SEA[3])
        d.point((x-side*3,crest-5),fill=SEA[4])
    if i in (1,2,3):
        d.line((15,21-i,16,13-i*2),fill=SEA[3])


def orange_heal_sparkle(d,i):
    # A rising helix of citrus-coloured motes.
    for j,(x,y) in enumerate([(10,24),(20,22),(15,15),(24,28),(7,17)]):
        px=x+[0,1,2,1,0,-1][(i+j)%6]
        py=y-3*i
        if py>1:
            glint(d,px,py,[1,2,4,3,2,1][(i+j)%6],GOLD)
            if i<4:
                d.point((px,py+5),fill=GOLD[1])


def altar_white_cleanse(d,i):
    pal=['#494e71','#747fa2','#afbed0','#dce6e4','#fff9db']
    base=26
    ring(d,15,base,[4,7,10,12,13,14][i],2+i//2,pal,i>3)
    if i<=3:
        # Staggered translucent-looking facets use opaque palette steps.
        peak=[18,12,5,9][i]
        d.polygon([(11,base-1),(13,peak+3),(15,peak),(16,base-1)],fill=pal[1])
        d.polygon([(14,base-1),(16,peak+4),(18,peak+1),(17,base-1)],fill=pal[2])
        d.line((15,peak+6,15,base-1),fill=pal[4])
    for j,(x,height) in enumerate([(9,12),(13,20),(17,24),(21,15)]):
        top=base-max(2,height-abs(2-i)*4)-j%2
        bottom=base-max(0,i-2)*5
        if top<=bottom:
            d.line((x,top,x,bottom),fill=pal[1+j%2])
            d.line((x+1,top+2,x+1,max(top+2,bottom-2)),fill=pal[3])
        glint(d,x,top-1,[1,2,3,2,2,1][(i+j)%6],pal)


def altar_purple_corrupt(d,i):
    # The slit opens in a torn halo, then sinks back under the altar.
    w=[3,6,9,10,7,3][i]
    h=[1,3,5,6,3,1][i]
    ring(d,15,22, min(15,5+i*2), 2+i//2,VIOLET,True)
    eye=[(15-w,15),(15-w//2,15-h),(16,14-h),(15+w,15),(18,15+h),(13,16+h)]
    d.polygon(eye,fill=VIOLET[0],outline=VIOLET[2])
    d.line(eye[:3],fill=VIOLET[3])
    d.line((15,15-h+1,15,15+h-1),fill=VIOLET[4])
    for j,(x,y) in enumerate([(6,16),(22,11),(10,9),(25,21)]):
        offset=(j+i)%3
        d.line([(x,y-i),(x+offset,y-i-3),(x+offset,y-i-4)],fill=VIOLET[1+j%3])


def mirror_ripple(d,i):
    r=[3,5,8,10,12,15][i]
    ring(d,15,22,r,max(1,r//3),MOON,i>3)
    if i in (2,3,4):
        ring(d,15,22,r-4,2,ICE,True)
    for j,(x,y) in enumerate([(14-i,18),(17+i*2,20),(13-i*2,23)]):
        glint(d,x,y-(i+j)%3,[1,3,2,1,2,1][(i+j)%6],MOON)


def wind_streak(d,i):
    # Periodic 32-pixel translation; wrap each pixel, including tapered tips.
    for j,(x,y,length) in enumerate([(4,3,9),(9,20,14),(14,4,6),(18,14,17),(24,26,11),(28,8,5)]):
        for k in range(length):
            py=(y+k-i*8)%32
            px=x+(1 if k>=length-2 and j%2 else 0)
            d.point((px,py),fill=ICE[3 if k==0 else 2 if k<length//2 else 1])


def k17_anchor_spark(d,i):
    ring(d,15,20,min(15,3+3*i),2+i//2,ICE,i>=3)
    if i<3:
        ring(d,15,18,4+i*2,5+i*2,ICE,True)
    for j,(dx,dy) in enumerate([(-11,-11),(-6,-16),(3,-14),(12,-9),(12,4),(-9,6)]):
        x=15+dx*(i+1)//6
        y=19+dy*(i+1)//6
        tail=(x-int(dx/4),y-int(dy/4))
        d.line([tail,(x,y)],fill=GOLD[2] if j%2 else ICE[2])
        glint(d,x,y,[1,3,4,3,2,1][i],GOLD if j%2 else ICE)


# FPS and frame duration multipliers are art timing. Only wind repeats.
COMBAT = [
    (shrimp_hard_hitstop,60,[2,2,3,3,4,4],'Hard recoil','硬骨反冲'),
    (shrimp_soft_muffle,15,[1,1,1,1,1],'Soft absorption','软肉吸能'),
    (rock_shatter,18,[1,1,1,1,1,1],'Bone fracture','脆骨碎裂'),
    (hippo_hurt_flash,18,[1,1,1,1,1],'Hurt flash','受击闪环'),
]
WORLD = [
    (acid_splash_bubble,12,[1]*6,'Acid blisters','胃酸毒泡'),
    (water_breach_spray,18,[1]*6,'Surface breach','破水飞溅'),
    (orange_heal_sparkle,12,[1]*6,'Citrus restore','橘子回血'),
    (altar_white_cleanse,10,[1]*6,'Altar light','白光祭坛'),
    (altar_purple_corrupt,10,[1]*6,'Altar corruption','腐化祭坛'),
    (mirror_ripple,12,[1]*6,'Mirror bridge','镜桥涟漪'),
    (wind_streak,16,[1]*4,'Air current','风道气流'),
    (k17_anchor_spark,18,[1]*6,'Anchor release','巨锚掀拔'),
]


def frame(draw_func, index):
    im=Image.new('RGBA',(32,32))
    draw_func(ImageDraw.Draw(im),index)
    return im
