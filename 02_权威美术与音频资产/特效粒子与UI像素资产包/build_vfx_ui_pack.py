#!/usr/bin/env python3
"""Rebuild all runtime assets and the reference plate, relative to this script."""
import hashlib
import io
import json
from pathlib import Path
import sys

sys.dont_write_bytecode = True
from PIL import Image
from source import effects, interface, lettering, plate

ROOT=Path(__file__).resolve().parent
OVERVIEW='00_VFX与UI资产总览检视图.png'
SIDES=('left','top','right','bottom')


def sheet_info(name,im):
    return {'image':name+'.png','size':list(im.size),'origin':'top_left',
            'units':'pixels','filter':'nearest'}


def build_vfx(name,animations):
    sheet=Image.new('RGBA',(6*32,len(animations)*32))
    meta=sheet_info(name+'_sheet',sheet)
    meta.update(cell_size=[32,32],columns=6,rows=len(animations),animations={})
    texrefs=[]
    anim_blocks=[]
    for row,(draw,fps,durations,en,zh) in enumerate(animations):
        key=draw.__name__
        loop=key=='wind_streak'
        anchor=[16,22] if key=='mirror_ripple' else [16,26] if key.startswith('altar_') else [16,16]
        spec={'label':{'en':en,'zh_CN':zh},'row':row,'fps':fps,'loop':loop,'anchor_px':anchor,'frames':[]}
        if key=='wind_streak':
            spec.update(direction='up',right_rotation_degrees=90)
        if key=='shrimp_hard_hitstop':
            spec['contact_hold_ticks_60hz']=2
        refs=[]
        for i,duration in enumerate(durations):
            x,y=32*i,32*row
            sheet.paste(effects.frame(draw,i),(x,y))
            spec['frames'].append({'rect':[x,y,32,32],'duration':duration})
            ident=f'Atlas_{row}_{i}'
            texrefs.append(f'[sub_resource type="AtlasTexture" id="{ident}"]\natlas = ExtResource("sheet")\n'
                           f'region = Rect2({x}, {y}, 32, 32)\nfilter_clip = true')
            refs.append('{"duration": '+f'{duration:.1f}, "texture": SubResource("{ident}")'+'}')
        anim_blocks.append('{\n"frames": ['+', '.join(refs)+'],\n"loop": '+str(loop).lower()
                           +',\n"name": &"'+key+'",\n"speed": '+f'{fps:.1f}\n'+'}')
        meta['animations'][key]=spec
    tres=[f'[gd_resource type="SpriteFrames" load_steps={2+len(texrefs)} format=3]',
          f'[ext_resource type="Texture2D" path="{name}_sheet.png" id="sheet"]',*texrefs,
          '[resource]\nanimations = ['+', '.join(anim_blocks)+']']
    return sheet,meta,'\n\n'.join(tres)+'\n'


def build_hud():
    sheet=Image.new('RGBA',(6*16,4*16))
    meta=sheet_info('hud_icons_sheet',sheet)
    meta.update(cell_size=[16,16],columns=6,rows=4,default_locale='en',
                locales=['en','zh_CN'],health_slots=3,health_step=0.5,groups={})
    count=0
    def add(group,states,draw,copy_key=None):
        nonlocal count
        info={'frames':{}}
        if copy_key:
            info['copy_key']=copy_key
        for state in states:
            x,y=count%6*16,count//6*16
            sheet.paste(draw(state),(x,y))
            info['frames'][state]={'rect':[x,y,16,16]}
            count+=1
        meta['groups'][group]=info
    add('health',interface.HEART_STATES,interface.heart,'hud.health')
    for animal in interface.ABILITY_FORMS:
        add(animal,('locked','ready','active'),lambda state:interface.ability(animal,state),'ability.'+animal)
    for item in ('orange','memory'):
        add(item,('idle','glint'),lambda state:interface.trinket(item,state=='glint'))
    add('system',('en','zh','volume_on','volume_off','reset_r'),interface.system_icon)
    labels={
        'health':('Hearts','生命'),'shrimp':('Pistol shrimp','手枪虾'),
        'puffer':('Pufferfish','河豚'),'octopus':('Octopus','章鱼'),
        'orange':('Orange','橘子'),'memory':('Memory fragment','记忆碎片'),
    }
    for key,(en,zh) in labels.items():
        meta['groups'][key]['label']={'en':en,'zh_CN':zh}
    for key,en,zh in [('en','English','English'),('zh','简体中文','简体中文'),
                      ('volume_on','Sound on','声音开'),('volume_off','Sound off','声音关'),
                      ('reset_r','Reset room','重置本房')]:
        meta['groups']['system']['frames'][key]['label']={'en':en,'zh_CN':zh}
    return sheet,meta


def build_keys():
    widths=[24 if key in interface.WIDE else 16 for key in interface.KEYS]
    sheet=Image.new('RGBA',(sum(widths),32))
    meta=sheet_info('keycaps_sheet',sheet)
    meta.update(cell_sizes=[[16,16],[24,16]],grid_unit=[8,16],keys={})
    actions={'W':'controls.climb','S':'controls.climb','A':'controls.move','D':'controls.move',
             'SPACE':'controls.jump','LMB':'controls.fire','E':'controls.inflate',
             'SHIFT':'controls.cling','R':'controls.reset'}
    x=0
    for key,w in zip(interface.KEYS,widths):
        info={'size':[w,16],'frames':{}}
        if key in actions:
            info['copy_key']=actions[key]
        for i,state in enumerate(('normal','pressed')):
            sheet.paste(interface.keycap(key,bool(i)),(x,16*i))
            info['frames'][state]={'rect':[x,16*i,w,16]}
        meta['keys'][key]=info
        x+=w
    return sheet,meta


def build_panels():
    sheet=Image.new('RGBA',(3*24,2*24))
    meta=sheet_info('ui_panels_ninepatch',sheet)
    meta.update(cell_size=[24,24],columns=3,rows=2,styles={})
    styles=[]
    bindings=['AltarPanel/base_type = &"PanelContainer"','MirrorPanel/base_type = &"PanelContainer"']
    targets=(['Panel/styles/panel','PanelContainer/styles/panel'],['AltarPanel/styles/panel'],
             ['MirrorPanel/styles/panel'],['Button/styles/normal'],['Button/styles/hover'],['Button/styles/pressed'])
    for i,(name,items) in enumerate(zip(interface.PANELS,targets)):
        x,y=i%3*24,i//3*24
        sheet.paste(interface.panel(name),(x,y))
        meta['styles'][name]={'rect':[x,y,24,24],'patch_margin':dict.fromkeys(SIDES,8),'theme_items':items}
        props=[f'[sub_resource type="StyleBoxTexture" id="{name}"]','texture = ExtResource("sheet")',
               f'region_rect = Rect2({x}, {y}, 24, 24)']
        for side in SIDES:
            props.extend([f'texture_margin_{side} = 8.0',f'content_margin_{side} = 8.0'])
        styles.append('\n'.join(props))
        bindings.extend(f'{item} = SubResource("{name}")' for item in items)
    tres=['[gd_resource type="Theme" load_steps=8 format=3]',
          '[ext_resource type="Texture2D" path="ui_panels_ninepatch.png" id="sheet"]',*styles,
          '[resource]\n'+'\n'.join(bindings)]
    return sheet,meta,'\n\n'.join(tres)+'\n'


def products():
    """Compute the complete generated tree as bytes without touching disk."""
    result={}
    def png(path,im):
        buf=io.BytesIO()
        im.save(buf,format='PNG',compress_level=9,optimize=False)
        result[path]=buf.getvalue()
    def atlas(directory,name,sheet,meta,tres=None,tres_name=None):
        png(directory+'/'+meta['image'],sheet)
        result[f'{directory}/{name}.json']=(json.dumps(meta,ensure_ascii=False,indent=2)+'\n').encode()
        if tres is not None:
            result[f'{directory}/{tres_name or name}.tres']=tres.encode()
    combat,cm,ct=build_vfx('vfx_combat_impact',effects.COMBAT)
    world,wm,wt=build_vfx('vfx_world_magic',effects.WORLD)
    atlas('vfx','vfx_combat_impact',combat,cm,ct)
    atlas('vfx','vfx_world_magic',world,wm,wt)
    hud,hm=build_hud()
    keys,km=build_keys()
    panels,pm,pt=build_panels()
    atlas('ui','hud_icons',hud,hm)
    atlas('ui','keycaps',keys,km)
    atlas('ui','ui_panels',panels,pm,pt,'whale_ui_theme')
    title=lettering.logo()
    png('ui/whale_requiem_title_logo.png',title)
    png(OVERVIEW,plate.review((combat,world,hud,keys,panels),(cm,wm,hm,km,pm),title))
    return result


def checksum_file(result):
    return ''.join(f'{hashlib.sha256(result[k]).hexdigest()}  {k}\n' for k in sorted(result)).encode()


def main():
    built=products()
    built['SHA256SUMS']=checksum_file(built)
    for name,data in built.items():
        path=ROOT/name
        path.parent.mkdir(exist_ok=True)
        path.write_bytes(data)
    print(f'Rebuilt {len(built)-1} files and SHA256SUMS in {ROOT}')


if __name__=='__main__':
    main()
