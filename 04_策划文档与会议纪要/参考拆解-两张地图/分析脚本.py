#!/usr/bin/env python3
"""重新生成两张地图的拆解图与数据（不依赖游戏本体，只读归档数据）。

用法：
  python3 分析脚本.py
输入：
  99_历史归档与废弃原型/地图编辑器/sample/ooo-rmGameplay.whalemap.json   （Öoo 全量地图）
  04_策划文档与会议纪要/参考拆解-两张地图/aw_cells.json                    （Animal Well 16×16 房间分类）
输出：
  图1-Ooo全图轮廓.png / 图2-Ooo屏格密度.png / 图3-AnimalWell-16x16房间网格.png / stats.json
依赖：pillow, numpy
"""
import json, os
from collections import Counter, defaultdict
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
OOO = os.path.join(ROOT, '99_历史归档与废弃原型/地图编辑器/sample/ooo-rmGameplay.whalemap.json')
AW = os.path.join(HERE, 'aw_cells.json')
FONT = '/System/Library/Fonts/Hiragino Sans GB.ttc'

def font(sz):
    try: return ImageFont.truetype(FONT, sz)
    except Exception: return ImageFont.load_default()

def ooo_stats():
    p = json.load(open(OOO))
    W, H = p['meta']['cols']*20, p['meta']['rows']*15
    solid = np.zeros((H, W), dtype=np.uint8)
    wcells = defaultdict(Counter); per_area = Counter(); screen_area = Counter()
    for k, v in p['layers'][1]['cells'].items():
        if v == 2: continue
        x, y = map(int, k.split(','))
        if not (0 <= x < W and 0 <= y < H): continue
        solid[y, x] = 1
        a = (v-10) if v >= 10 else 0
        wcells[(x//20, y//15)][a] += 1
        per_area[a] += 1
    for s, c in wcells.items():
        if sum(c.values()) >= 20: screen_area[c.most_common(1)[0][0]] += 1
    # 墙厚 / 通道宽
    def dist(mask):
        D = np.full((H, W), 10**6, np.int32); ys, xs = np.where(mask)
        from collections import deque
        q = deque(); [ (D.__setitem__((y, x), 0), q.append((x, y))) for y, x in zip(ys, xs) ]
        while q:
            cx, cy = q.popleft()
            for dx, dy in ((1,0),(-1,0),(0,1),(0,-1)):
                nx, ny = cx+dx, cy+dy
                if 0 <= nx < W and 0 <= ny < H and D[ny, nx] > D[cy, cx]+1:
                    D[ny, nx] = D[cy, cx]+1; q.append((nx, ny))
        return D
    d_open = dist(solid == 0); d_wall = dist(solid == 1)
    thick = 2*d_open[solid == 1]; half = d_wall[solid == 0]
    stats = dict(
        world_tiles=[W, H], screens=[W//20, H//15],
        wall_cells=int(solid.sum()), open_cells=int((1-solid).sum()),
        open_ratio=round(float((1-solid).mean()), 3),
        screens_with_wall=int(sum(1 for s, c in wcells.items() if sum(c.values()) > 0)),
        screens_active=len([s for s, c in wcells.items() if sum(c.values()) >= 20]),
        wall_thickness_median=float(np.median(thick)),
        corridor_halfwidth_median=float(np.median(half[half > 0])),
        area_wall_cells={str(k): v for k, v in sorted(per_area.items())},
        area_screens={str(k): v for k, v in sorted(screen_area.items())},
        entities=Counter(e['type'] for e in p['entities']),
    )
    return p, solid, stats

def fig1(p, solid):
    W, H = p['meta']['cols']*20, p['meta']['rows']*15
    S = 2
    img = Image.new('RGB', (W*S, H*S), (9, 11, 16)); d = ImageDraw.Draw(img)
    pal = []
    for a in p['areas']:
        c = a['color'].lstrip('#')
        if len(c) == 3: c = ''.join(ch*2 for ch in c)
        r, g, b = int(c[0:2],16), int(c[2:4],16), int(c[4:6],16)
        pal.append((r//3+20, g//3+24, b//3+34))
    wall = p['layers'][1]['cells']; cent = Counter(); sx = Counter(); sy = Counter()
    for k, v in wall.items():
        if v == 2: continue
        x, y = map(int, k.split(','))
        ai = max(0, min(len(pal)-1, (v-10) if v >= 10 else 0))
        d.rectangle([x*S, y*S, x*S+S-1, y*S+S-1], fill=pal[ai])
        cent[ai] += 1; sx[ai] += x; sy[ai] += y
    for x in range(0, 33*20*S+1, 20*S): d.line([(x,0),(x,H*S)], fill=(255,255,255,18))
    for y in range(0, 34*15*S+1, 15*S): d.line([(0,y),(W*S,y)], fill=(255,255,255,18))
    f, fs = font(22), font(15)
    for ai, n in cent.most_common(13):
        if n < 300: continue
        d.text((sx[ai]/n*S-10, sy[ai]/n*S-10), str(ai+1), fill=(240,240,250), font=f, stroke_width=3, stroke_fill=(0,0,0))
    d.rectangle([0,0,W*S,54], fill=(9,11,16))
    d.text((16,12), 'Ooo · rmGameplay 全图轮廓（660×510 格 = 33×34 屏，1px=2 格）', fill=(235,240,250), font=f)
    d.text((16,40), '深色=岩壁（按区域着色），空白=可通行空间；白线=320×240 屏格', fill=(150,165,185), font=fs)
    d.rectangle([16,H*S-52,16+40*S,H*S-40], fill=(235,240,250))
    d.text((16+40*S+8,H*S-56), '1 屏 = 20×15 格 = 320×240 px', fill=(210,220,235), font=fs)
    img.save(os.path.join(HERE, '图1-Ooo全图轮廓.png'))

def fig2(p):
    wall = p['layers'][1]['cells']; grid = np.zeros((34,33))
    for k, v in wall.items():
        if v == 2: continue
        x, y = map(int, k.split(','))
        if y//15 < 34 and x//20 < 33: grid[y//15, x//20] += 1
    grid /= 300.0
    cell, pad = 14, 40
    f, fs = font(16), font(13)
    img = Image.new('RGB', (33*cell+pad*2, 34*cell+pad*2+30), (9,11,16)); d = ImageDraw.Draw(img)
    d.text((pad,10), 'Ooo 屏格墙体密度（33×34；越亮=该屏岩壁越多）', fill=(235,240,250), font=f)
    for yy in range(34):
        for xx in range(33):
            v = min(1.0, grid[yy,xx]*2.2)
            col = (int(20+235*v), int(30+200*v), int(45+150*v))
            x, y = pad+xx*cell, pad+30+yy*cell
            d.rectangle([x,y,x+cell-1,y+cell-1], fill=col)
    for xx in range(0,33,5): d.text((pad+xx*cell,pad+14), str(xx), fill=(130,145,165), font=fs)
    for yy in range(0,34,5): d.text((pad-26,pad+30+yy*cell), str(yy), fill=(130,145,165), font=fs)
    d.text((pad, 34*cell+pad+58), '1122 屏中 407 屏有墙；洞穴大致占 1/3 版面', fill=(160,175,195), font=fs)
    img.save(os.path.join(HERE, '图2-Ooo屏格密度.png'))

def fig3():
    cells = json.load(open(AW))
    colors = {'DogA':'#83639b','DogB':'#9979a9','Central':'#756cd6','Chameleon':'#4d959f',
              'SeahorseA':'#4d51f2','SeahorseB':'#715ef2','Start':'#3687bf','OstrichA':'#634df2',
              'OstrichB':'#874df2','Shortcut':'#2d2485'}
    def rgb(h): h=h.lstrip('#'); return tuple(int(h[i:i+2],16) for i in (0,2,4))
    cell, pad = 38, 70
    img = Image.new('RGB', (16*cell+pad*2, 16*cell+pad*2+70), (9,11,16)); d = ImageDraw.Draw(img)
    f, fs = font(22), font(14)
    d.text((pad,14), 'Animal Well · 16×16 房间网格（256 房，每房 1 屏 320×180）', fill=(235,240,250), font=f)
    d.text((pad,44), '颜色=地图分区；边框处通道首尾相接（Pac-Man 环绕）', fill=(150,165,185), font=fs)
    for c in cells:
        x, y = pad+c['gx']*cell, pad+40+c['gy']*cell
        base = rgb(colors.get(c['area'], '#2d2485'))
        k = 0.55+0.45*min(1, c.get('bright',60)/95)
        d.rectangle([x,y,x+cell-6,y+cell-6], fill=tuple(min(255,int(v*k)) for v in base), outline=(10,12,18))
        if c['area'] == 'Central': d.rectangle([x+3,y+3,x+cell-9,y+cell-9], outline=(240,230,180), width=2)
    d.text((pad, pad+40+16*cell+8), '↔ 左右相通   ↕ 上下相通（Wiki: passages wrap around）', fill=(200,190,150), font=fs)
    d.rectangle([pad, 16*cell+pad*2+18, pad+cell, 16*cell+pad*2+28], fill=(235,240,250))
    d.text((pad+cell+8, 16*cell+pad*2+12), '1 格 = 1 房 = 1 屏 = 320×180 px（16:9）', fill=(210,220,235), font=fs)
    img.save(os.path.join(HERE, '图3-AnimalWell-16x16房间网格.png'))

if __name__ == '__main__':
    p, solid, stats = ooo_stats()
    fig1(p, solid); fig2(p); fig3()
    json.dump(stats, open(os.path.join(HERE, 'stats.json'), 'w'), ensure_ascii=False, indent=1)
    print('done', stats['world_tiles'], stats['screens'])
