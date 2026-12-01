"""Small-grid glyphs, HUD cut-outs, physical key travel and panel carvings."""
from PIL import Image, ImageDraw, ImageFilter

INK='#15172e'
PAPER='#fff3d8'
AQUA='#9de8dc'
STEEL='#607d96'
FONT={
'A':'010/101/111/101/101','B':'110/101/110/101/110','C':'011/100/100/100/011',
'D':'110/101/101/101/110','E':'111/100/110/100/111','F':'111/100/110/100/100',
'G':'011/100/101/101/011','H':'101/101/111/101/101','I':'111/010/010/010/111',
'J':'001/001/001/101/010','K':'101/101/110/101/101','L':'100/100/100/100/111',
'M':'10001/11011/10101/10001/10001','N':'1001/1101/1011/1001/1001',
'O':'010/101/101/101/010','P':'110/101/110/100/100','Q':'0100/1010/1010/1010/0111',
'R':'110/101/110/101/101','S':'011/100/010/001/110','T':'111/010/010/010/010',
'U':'101/101/101/101/111','V':'101/101/101/101/010','W':'10101/10101/10101/01010/01010',
'X':'101/101/010/101/101','Y':'101/101/010/010/010','Z':'111/001/010/100/111',
'0':'111/101/101/101/111','1':'010/110/010/010/111','2':'110/001/010/100/111',
'3':'110/001/010/001/110','4':'101/101/111/001/001','5':'111/100/110/001/110',
'6':'011/100/111/101/111','7':'111/001/010/010/010','8':'111/101/111/101/111',
'9':'111/101/111/001/110',' ':'00/00/00/00/00','.':'0/0/0/0/1','-':'000/000/111/000/000',
'/':'001/001/010/100/100','+':'000/010/111/010/000'
}


def glyph_string(s, color=PAPER, gap=1):
    rows=[FONT[c].split('/') for c in s.upper()]
    width=sum(len(g[0])+gap for g in rows)-gap
    im=Image.new('RGBA',(width,5))
    d=ImageDraw.Draw(im)
    x=0
    for glyph in rows:
        for y,row in enumerate(glyph):
            for col,b in enumerate(row):
                if b=='1':
                    d.point((x+col,y),fill=color)
        x+=len(glyph[0])+gap
    return im


def mask_sprite(rows,palette):
    im=Image.new('RGBA',(16,16))
    d=ImageDraw.Draw(im)
    for y,row in enumerate(rows.strip().split()):
        for x,char in enumerate(row):
            if char!='.':
                d.point((x,y),fill=palette[int(char)])
    return im


HEART="""
................
................
...0000..0000...
..011110011110..
.01243111222210.
.01333222232210.
.01222222222210.
.01122222222210.
..011222222210..
...0112222210...
....01122210....
.....011210.....
......0110......
.......00.......
................
................
"""
CLAW="""
................
..........000...
........003310..
....00.0233210..
...0320233210...
..0321033210.00.
..032103210.0210
..02322310023210
...023222223210.
...01222222210..
....011222110...
..0001111100....
.022321100......
.0132100........
..0110..........
................
"""
PUFFER="""
................
......0..0......
...0.020020.0...
...0222222220...
..022333332220..
..0233333022210.
002332230432210.
.023222230222100
.02222222222210.
002233322233210.
..011333333210..
...0112222110...
...0201111020...
...0..0220..0...
.......00.......
................
"""
OCTOPUS="""
................
......0000......
....00232200....
...0233322220...
...0333222220...
..023222222210..
..022402240210..
..022002200210..
...0222222210...
..012222222210..
.02210210220120.
.03210210210130.
.03103310210310.
..00.030.03000..
......0...0.....
................
"""
ABILITY_FORMS={
    'shrimp':(CLAW,['#18314c','#287589','#42baba','#93f3df',PAPER]),
    'puffer':(PUFFER,['#35314c','#ae6548','#eda453','#fada86',PAPER]),
    'octopus':(OCTOPUS,['#382d56','#775183','#c282b2','#f2b8d0',PAPER]),
}
HEART_STATES=('full','half','empty','shield_full','shield_half','flash')


def heart(state):
    pal=['#472740','#a03350','#e74f5c','#ff9390','#fff2c7']
    im=mask_sprite(HEART,pal)
    shell=['#615575','#343249','#28293e','#3c3d54','#737087']
    dark=mask_sprite(HEART,shell)
    if state=='empty':
        return dark
    if state in ('half','shield_half'):
        im.paste(dark.crop((8,0,16,16)),(8,0))
    if state.startswith('shield'):
        rim=im.getchannel('A').filter(ImageFilter.MaxFilter(3))
        shield=Image.new('RGBA',im.size,'#5bb6cf')
        shield.putalpha(rim)
        shield.alpha_composite(im)
        d=ImageDraw.Draw(shield)
        for x,y in [(1,4),(14,4),(7,14),(3,2),(12,2)]:
            d.point((x,y),fill='#e0ffef')
        return shield
    if state=='flash':
        return mask_sprite(HEART,['#ac7494','#ffada6','#fff3da','#ffffff','#ffffff'])
    return im


def ability(name,state):
    pattern,pal=ABILITY_FORMS[name]
    if state=='locked':
        return mask_sprite(pattern,['#656b82','#3a4255','#384152','#384152','#384152'])
    im=mask_sprite(pattern,pal)
    if state=='active':
        glow=Image.new('RGBA',im.size,pal[2])
        glow.putalpha(im.getchannel('A').filter(ImageFilter.MaxFilter(3)))
        glow.alpha_composite(mask_sprite(pattern,[pal[1],pal[2],pal[3],pal[4],INK]))
        d=ImageDraw.Draw(glow)
        d.line((12,1,14,1),fill=PAPER)
        d.line((13,0,13,2),fill=PAPER)
        im=glow
    return im


def trinket(name,i):
    im=Image.new('RGBA',(16,16))
    d=ImageDraw.Draw(im)
    if name=='orange':
        d.ellipse((2,4,13,14),fill='#d86c36',outline='#793d41')
        d.ellipse((3,5,12,12),fill='#f59a40')
        d.line([(5,6),(4,7),(4,8)],fill='#ffdb81')
        d.line([(8,5),(8,3),(10,2)],fill='#916447')
        d.polygon([(8,4),(9,2),(13,1),(12,3),(10,4)],fill='#82b170')
        d.point((10,11),fill='#d87630')
    else:
        d.polygon([(3,10),(7,4),(13,1),(12,8),(7,13),(3,14)],fill='#6b639f',outline='#3f3a65')
        d.polygon([(4,11),(8,5),(12,3),(9,8)],fill='#b8bddb')
        d.line([(4,12),(7,11),(9,8)],fill='#80cfce')
        d.line([(8,5),(8,7),(10,7)],fill='#70678f')
    if i:
        x,y=(4,5) if name=='orange' else (11,3)
        d.line((x-2,y,x+2,y),fill='#ffedb6')
        d.line((x,y-2,x,y+2),fill=PAPER)
    return im


def system_icon(name):
    im=Image.new('RGBA',(16,16))
    d=ImageDraw.Draw(im)
    if name in ('en','zh','reset_r'):
        d.polygon([(1,4),(3,2),(12,2),(14,4),(14,11),(12,13),(2,13),(1,12)],
                  fill='#23364d',outline='#739cae')
        if name=='zh':
            d.rectangle((4,5,11,9),outline=PAPER)
            d.line((7,3,7,11),fill=PAPER)
        else:
            word=glyph_string('EN' if name=='en' else 'R')
            im.alpha_composite(word,((16-word.width)//2,5))
    else:
        d.polygon([(1,6),(4,6),(8,2),(8,13),(4,10),(1,10)],fill='#b1ccda',outline='#60788d')
        if name=='volume_on':
            for x in (10,12):
                d.line([(x,6-(x-10)),(x+1,7-(x-10)),(x+1,9+(x-10)),(x,10+(x-10))],fill=AQUA)
        else:
            d.line((10,5,14,10),fill='#f79a95')
            d.line((14,5,10,10),fill='#f79a95')
    return im


KEYS=('W','A','S','D','SPACE','LMB','E','SHIFT','R','ESC')
WIDE={'SPACE','SHIFT','ESC'}


def keycap(key,down):
    w=24 if key in WIDE else 16
    im=Image.new('RGBA',(w,16))
    d=ImageDraw.Draw(im)
    y=3 if down else 1
    if key=='LMB':
        d.rounded_rectangle((3,y,12,14),radius=4,fill='#27425c',outline='#92acbe')
        d.polygon([(4,y+5),(4,y+3),(6,y+1),(7,y+1),(7,y+5)],fill=PAPER if down else AQUA)
        d.line((8,y+1,8,y+6),fill=INK)
        d.line((4,y+6,11,y+6),fill=INK)
        d.point((8,y+3),fill=STEEL)
        return im
    d.rounded_rectangle((0,y,w-1,14),radius=2,fill='#27334b',outline='#547187')
    d.rounded_rectangle((1,y,w-2,y+9),radius=2,fill='#365567' if down else '#2a4256',
                        outline=AQUA if down else '#9dbbc3')
    if not down:
        d.line((3,12,w-4,12),fill='#435873')
    label=glyph_string(key)
    im.alpha_composite(label,((w-label.width)//2,y+3))
    return im


PANELS={
 'bone_panel':('#202b40','#46516a','#8e91a0','#d5c6b2','#f4ead0'),
 'altar_panel':('#2b2738','#5d4050','#ac7454','#e6b56d','#fff1be'),
 'mirror_panel':('#211e35','#4a3056','#744766','#a275ab','#e7a3bf'),
 'normal':('#26374b','#364862','#667b89','#96a9ac','#d0d8ca'),
 'hover':('#28505b','#385968','#589293','#a3d8c6','#e4f4d1'),
 'pressed':('#1c2838','#2b394b','#4b626f','#759393','#b9cccc'),
}


def panel(name):
    im=Image.new('RGBA',(24,24))
    d=ImageDraw.Draw(im)
    fill,shade,mid,light,tip=PANELS[name]
    button=name in ('normal','hover','pressed')
    d.polygon([(3,0),(20,0),(23,3),(23,20),(20,23),(3,23),(0,20),(0,3)],fill=shade)
    d.rectangle((2,2,21,21),fill=fill,outline=mid)
    d.line((7,1,16,1),fill=light)
    d.line((7,22,16,22),fill=mid)
    if button:
        d.line((4,4,19,4),fill=shade if name=='pressed' else mid)
        d.line((4,20,19,20),fill=shade)
        for x in (2,21):
            d.point((x,3 if name=='pressed' else 2),fill=tip)
        return im
    # Corners are carved independently; the central eight pixels are flat.
    for sx in (1,-1):
        for sy in (1,-1):
            def p(x,y):
                return (x if sx==1 else 23-x, y if sy==1 else 23-y)
            if name=='bone_panel':
                d.polygon([p(0,5),p(4,1),p(7,1),p(6,3),p(4,3),p(2,6)],fill=light)
                d.line([p(1,5),p(4,2),p(6,2)],fill=tip)
                d.point(p(4,5),fill=mid)
            elif name=='altar_panel':
                d.polygon([p(1,4),p(4,1),p(7,4),p(4,7)],fill=mid)
                d.polygon([p(2,4),p(4,2),p(5,4),p(4,5)],fill=light)
                d.point(p(4,3),fill=tip)
            else:
                d.line([p(0,7),p(3,4),p(3,2),p(7,0)],fill=light)
                d.line([p(3,6),p(5,5),p(6,3)],fill=mid)
                d.point(p(5,4),fill=tip)
    return im
