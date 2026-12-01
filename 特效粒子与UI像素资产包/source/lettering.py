"""Inscription alphabet. Paths are authored on a 24-unit cap-height grid."""
from PIL import Image, ImageDraw, ImageFilter
from .interface import PAPER

# Outlines follow the broad diagonal stroke, wedge serifs and open counters
# of a stone inscription. Each counter is punched out before the bevel pass.
LETTERS={
'W':(33,[
 [(0,0),(10,0),(7,2),(13,18),(16,10),(13,2),(11,0),(23,0),(20,2),(25,17),(30,2),(27,0),(34,0),(32,2),(25,24),(23,24),(17,13),(12,24),(10,24),(2,2)]],[]),
'H':(22,[
 [(0,0),(10,0),(8,2),(8,10),(16,10),(16,2),(13,0),(23,0),(21,2),(21,22),(23,24),(13,24),(16,22),(16,13),(8,13),(8,22),(10,24),(0,24),(3,22),(3,2)]],[]),
'A':(23,[
 [(10,0),(13,0),(22,22),(24,24),(14,24),(17,22),(15,17),(7,17),(5,22),(8,24),(0,24),(3,22)]],
 [[(8,14),(14,14),(11,6)]]),
'L':(19,[
 [(0,0),(11,0),(8,2),(8,21),(14,21),(19,16),(18,24),(0,24),(3,22),(3,2)]],[]),
'E':(19,[
 [(0,0),(18,0),(19,6),(15,3),(8,3),(8,10),(13,10),(16,7),(16,16),(13,13),(8,13),(8,21),(15,21),(20,17),(19,24),(0,24),(3,22),(3,2)]],[]),
'R':(22,[
 [(0,0),(14,0),(18,1),(20,4),(20,8),(18,11),(14,13),(18,18),(21,21),(23,22),(24,24),(18,24),(15,22),(9,14),(8,14),(8,22),(11,24),(0,24),(3,22),(3,2)]],
 [[(8,2),(12,2),(15,4),(16,6),(15,9),(12,11),(8,11)]]),
'Q':(24,[
 [(7,0),(16,0),(20,2),(23,6),(24,10),(24,15),(22,20),(18,23),(14,24),(8,24),(4,22),(1,18),(0,14),(0,9),(2,4)],
 [(11,17),(15,17),(22,24),(26,26),(29,26),(27,28),(22,28),(17,25)]],
 [[(9,2),(14,2),(17,4),(18,7),(19,13),(18,18),(16,21),(13,22),(10,21),(7,18),(6,13),(6,8),(7,4)]]),
'U':(23,[
 [(0,0),(11,0),(8,2),(8,16),(9,19),(12,21),(15,21),(18,19),(19,16),(19,2),(16,0),(24,0),(22,2),(22,16),(21,20),(18,23),(15,24),(9,24),(5,22),(3,19),(2,16),(2,2)]],[]),
'I':(10,[
 [(0,0),(10,0),(8,2),(8,22),(10,24),(0,24),(3,22),(3,2)]],[]),
'M':(28,[
 [(0,0),(8,0),(15,16),(22,0),(29,0),(27,2),(27,22),(30,24),(19,24),(22,22),(22,7),(15,24),(13,24),(5,7),(5,22),(8,24),(0,24),(3,22),(3,2)]],[]),
}


def inscription():
    mask=Image.new('L',(320,32))
    d=ImageDraw.Draw(mask)
    x=0
    for c in 'WHALE REQUIEM':
        if c==' ':
            x+=8
            continue
        w,shapes,holes=LETTERS[c]
        for shape in shapes:
            d.polygon([(x+px,py) for px,py in shape],fill=255)
        for hole in holes:
            d.polygon([(x+px,py) for px,py in hole],fill=0)
        x+=w+3
    return mask.crop(mask.getbbox())


def crest(d):
    # A miniature baleen whale banks upward, exposing the keel of its jaw.
    shadow='#244955'
    teal='#4a9096'
    pearl='#d9ded0'
    back=[(131,17),(137,14),(147,11),(160,10),(168,11),(171,8),(174,7),
          (174,11),(181,12),(186,10),(189,6),(189,3),(192,4),(194,7),
          (199,4),(204,4),(201,8),(196,10),(192,10),(188,15),(181,17),
          (170,19),(163,23),(154,25),(156,21),(147,22),(138,22),(132,20)]
    d.polygon(back, fill=shadow, outline='#142a3a')
    d.line(back[:5],fill='#9fcfc3')
    d.polygon([(132,18),(141,15),(152,13),(164,12),(177,14),(187,11),
               (181,15),(169,17),(157,18),(144,21),(136,20)],fill=teal)
    d.line([(132,18),(140,18),(148,17),(155,15)],fill=pearl)
    for x in range(137,150,3):
        d.line((x,19,x+2,20),fill='#aec4ba')
    d.line([(156,16),(158,16),(159,15)],fill='#152436')
    d.point((157,15),fill=PAPER)
    d.line([(164,18),(161,21),(156,23)],fill='#76ada7')
    d.line([(190,4),(193,8),(198,6),(202,5)],fill=teal)
    for x,y in [(125,13),(119,18),(127,22),(204,13),(209,10)]:
        d.point((x,y),fill='#73a5a8')
    for side in (-1,1):
        def m(u,v):
            return (160+side*u,v)
        d.line([m(41,20),m(49,20),m(55,17),m(65,17),m(70,19),m(90,19)],fill='#436a73')
        d.line([m(52,22),m(64,22),m(69,21),m(80,21)],fill='#315565')
        d.polygon([m(91,19),m(94,17),m(97,19),m(94,20)],fill='#a0b5ae')


def logo():
    im=Image.new('RGBA',(320,96))
    crest(ImageDraw.Draw(im))
    mask=inscription()
    # Leave a physical pixel of dark keyline between the bone and its teal reflection.
    x,y=(320-mask.width)//2,33
    large=Image.new('L',im.size)
    large.paste(mask,(x,y))
    offset=Image.new('L',im.size)
    offset.paste(mask,(x+1,y+3))
    im.paste('#122135',mask=offset.filter(ImageFilter.MaxFilter(5)))
    im.paste('#559f9f',mask=offset.filter(ImageFilter.MaxFilter(3)))
    im.paste('#2b616e',mask=offset)
    im.paste('#283749',mask=large.filter(ImageFilter.MaxFilter(3)))
    d=ImageDraw.Draw(im)
    for py in range(mask.height):
        for px in range(mask.width):
            if not mask.getpixel((px,py)):
                continue
            top=py==0 or not mask.getpixel((px,py-1))
            bottom=py==mask.height-1 or not mask.getpixel((px,py+1))
            col='#fffae7' if top else '#ada9a7' if bottom else (
                '#f4e7c9' if py<10 else '#e7dac1' if py<19 else '#cfc8b9')
            d.point((x+px,y+py),fill=col)
    # Carved notches, constrained to the actual ink of the glyph.
    for px,py in [(17,9),(52,17),(80,11),(120,2),(167,7),(205,17),(244,6),(272,11)]:
        for dx,dy in [(0,0),(1,0),(2,1)]:
            if px+dx<mask.width and mask.getpixel((px+dx,py+dy)):
                d.point((x+px+dx,y+py+dy),fill='#b8ae9f')
    for side in (-1,1):
        def m(u,v):
            return (160+side*u,v)
        d.line([m(38,78),m(91,78)],fill='#75aaa7')
        d.line([m(41,80),m(55,80)],fill='#375866')
        d.polygon([m(92,78),m(96,76),m(100,78),m(96,80)],fill='#d5c1a0')
        d.point(m(104,78),fill='#93b7b0')
    for index,rows in enumerate(HAN):
        for gy,row in enumerate(rows):
            for gx in range(16):
                if row & (1<<(15-gx)):
                    d.point((130+index*22+gx,70+gy+1),fill='#244458')
                    d.point((130+index*22+gx,70+gy),fill='#dfd6bb')
    return im


# Frozen 16 px monochrome subtitle glyphs, ordered 鲸、魂、曲.
HAN = [
    [0x1020, 0x1030, 0x3c30, 0x25fe, 0x6800, 0x7efe, 0x6a86, 0x7e86, 0x6afe, 0x6a10, 0x7e94, 0x94, 0x296, 0x7f92, 0x7132, 0x70],
    [0x60, 0x40, 0x7ffe, 0x326, 0x326, 0x7ffe, 0x3326, 0x3366, 0x2ffe, 0x2460, 0x666c, 0x7eba, 0x41be, 0x323, 0xe3e, 0x0],
    [0x40, 0x660, 0x660, 0x640, 0x7ffe, 0x6646, 0x6646, 0x6646, 0x7ffe, 0x6646, 0x6646, 0x6646, 0x6646, 0x6646, 0x7ffe, 0x6006],
]
