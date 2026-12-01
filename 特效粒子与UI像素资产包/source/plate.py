"""The review plate samples the exported atlases, including region-based nine-slice."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
from .interface import glyph_string

BG='#070b1e'
WHITE='#f1eadb'
DIM='#96a8b9'
MINT='#9fd4c8'
LINE='#344357'
GOLD='#dec399'
NEAREST=Image.Resampling.NEAREST


def label(im,xy,text,size,color=WHITE):
    # Pillow's embedded face keeps the plate independent of OS font discovery.
    font=ImageFont.load_default(size=size)
    mask=Image.new('L',(max(1,int(font.getlength(text))+4),size*2))
    ImageDraw.Draw(mask).text((1,0),text,font=font,fill=255,anchor='lt')
    im.paste(color,xy,mask.point(lambda p: 255 if p>=96 else 0))


def micro(im,xy,text,color=MINT,scale=2):
    glyph=glyph_string(text,color)
    im.alpha_composite(glyph.resize((glyph.width*scale,5*scale),NEAREST),xy)


def cut(sheet,rect):
    x,y,w,h=rect
    return sheet.crop((x,y,x+w,y+h))


def stamp(dst,src,x,y,scale=1):
    if scale!=1:
        src=src.resize((src.width*scale,src.height*scale),NEAREST)
    dst.alpha_composite(src,(x,y))


def nine(source,w,h):
    """Match Godot AXIS_STRETCH_MODE_STRETCH, holding each 8 px corner."""
    out=Image.new('RGBA',(w,h))
    for sy,ey,dy,by in zip((0,8,16),(8,16,24),(0,8,h-8),(8,h-8,h)):
        for sx,ex,dx,bx in zip((0,8,16),(8,16,24),(0,8,w-8),(8,w-8,w)):
            tile=source.crop((sx,sy,ex,ey)).resize((bx-dx,by-dy),NEAREST)
            out.paste(tile,(dx,dy))
    return out


def review(sheets,data,title):
    combat,world,hud,keys,panels=sheets
    combat_meta,world_meta,icons,key_meta,skin=data
    def icon(kind,state):
        return cut(hud,icons['groups'][kind]['frames'][state]['rect'])
    def panel(name,w,h):
        return nine(cut(panels,skin['styles'][name]['rect']),w,h)
    im=Image.new('RGBA',(1920,1080),BG)
    d=ImageDraw.Draw(im)
    micro(im,(40,24),'WHALE REQUIEM   /   ART REFERENCE',MINT)
    label(im,(37,48),'Effects & interface',52)
    label(im,(1420,31),'Gameplay effects  /  Interface atlas',22,DIM)
    micro(im,(1422,67),'NATIVE PIXELS   /   GODOT 4.4',GOLD)
    d.line((40,110,1880,110),fill=LINE,width=2)
    micro(im,(40,133),'MOUTH   /   TITLE + HUD',GOLD)
    micro(im,(762,133),'320 X 180   /   3X',DIM)
    scene=Image.open(Path(__file__).with_name('mouth_stage.png')).convert('RGBA')
    scene.alpha_composite(panel('bone_panel',60,23),(4,4))
    for i,state in enumerate(('full','full','half')):
        scene.alpha_composite(icon('health',state),(10+16*i,8))
    scene.alpha_composite(panel('bone_panel',36,23),(280,4))
    scene.alpha_composite(icon('orange','idle'),(284,7))
    micro(scene,(303,12),'2',WHITE,1)
    scene.alpha_composite(title,(0,42))
    scene.alpha_composite(panel('bone_panel',61,23),(255,153))
    for i,state in enumerate(('ready','ready','locked')):
        scene.alpha_composite(icon(('shrimp','puffer','octopus')[i],state),(261+16*i,157))
    stamp(im,scene,40,159,3)
    d.rectangle((39,158,1000,699),outline='#536577')
    label(im,(40,711),'Mouth chamber',20)
    label(im,(232,713),'2.5 / 3 hearts     /     Shrimp and pufferfish ready',16,DIM)
    d.line((40,748,1000,748),fill=LINE)
    # All 24 HUD drawings and both key states are visible at 2x.
    for x,title_text,detail in [(40,'HUD atlas','16 PX'),(376,'Input caps','UP / DOWN'),(683,'Nine-slice','8 PX MARGINS')]:
        label(im,(x,766),title_text,28)
        micro(im,(x,804),detail,DIM)
    for row,(caption,items) in enumerate([
        ('VITALS',[icon('health',s) for s in icons['groups']['health']['frames']]),
        ('SPIRITS',[icon(g,s) for g in ('shrimp','puffer','octopus') for s in ('locked','ready','active')]),
        ('PICKUPS',[icon(g,s) for g in ('orange','memory') for s in ('idle','glint')]),
        ('SYSTEM',[icon('system',s) for s in icons['groups']['system']['frames']])]):
        y=833+row*46
        micro(im,(40,y),caption,DIM,2)
        for j,pic in enumerate(items):
            stamp(im,pic,40+34*j,y+11,2)
    for group in range(2):
        for row,state in enumerate(('normal','pressed')):
            x=376
            y=832+group*88+row*36
            for key in list(key_meta['keys'])[5*group:5*group+5]:
                pic=cut(keys,key_meta['keys'][key]['frames'][state]['rect'])
                stamp(im,pic,x,y,2)
                x+=pic.width*2+6
    for n,(style,caption) in enumerate([('bone_panel','Controls'),('altar_panel','Progress saved'),('mirror_panel','Altar')]):
        box=panel(style,150,24)
        micro(box,(10,10),caption,WHITE,1)
        stamp(im,box,683,829+n*48,2)
    for j,(style,txt) in enumerate([('normal','Start'),('hover','Start'),('pressed','Start')]):
        box=panel(style,47,21)
        micro(box,(14,8+(j==2)),txt,WHITE,1)
        stamp(im,box,683+102*j,980,2)
    # Continuous frame strips. Column centers are identical in both tables.
    d.line((1021,131,1021,1020),fill=LINE)
    col_x=1340
    def strip_header(y,text):
        micro(im,(1048,y),text,GOLD)
        for j in range(6):
            micro(im,(col_x+j*87+21,y),f'{j+1:02}',DIM)
        d.line((1048,y+20,1880,y+20),fill=LINE)
    def strips(sheet,meta,start):
        for r,(name,spec) in enumerate(meta['animations'].items()):
            y=start+r*66
            if r%2==0:
                d.rectangle((1048,y,1880,y+64),fill='#10162a')
            label(im,(1060,y+10),spec['label']['en'],23)
            timing=f"{spec['fps']} FPS  /  {'LOOP' if spec['loop'] else str(len(spec['frames']))+' FRAMES'}"
            micro(im,(1062,y+42),timing,DIM,2)
            for j,item in enumerate(spec['frames']):
                stamp(im,cut(sheet,item['rect']),col_x+87*j,y,2)
    strip_header(133,'COMBAT IMPACTS')
    strips(combat,combat_meta,160)
    strip_header(448,'WORLD EFFECTS')
    strips(world,world_meta,476)
    d.line((40,1037,1880,1037),fill=LINE,width=2)
    micro(im,(40,1052),'WHALE REQUIEM',MINT)
    micro(im,(279,1052),'VFX + UI',DIM)
    micro(im,(1533,1052),'12 SEQUENCES   /   68 FRAMES',DIM)
    return im
