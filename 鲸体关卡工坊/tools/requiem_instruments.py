"""Carvings, pipe organs and ballast holds recovered from the wreck."""
from random import Random

# The bitmap is a carving stencil used only while authoring. The game receives
# the two orthogonal sets of run lengths, so alternate valid fills also count.
STENCILS = {
'lamp': """
...##...
..####..
...##...
...##...
..####..
.#....#.
.#.##.#.
.#.##.#.
..####..
.######.
""",
'orange': """
......##....
.....##.###.
....##.###..
...######...
..##....##..
.##......##.
.##.....###.
.##......##.
..##....##..
...######...
""",
'fish': """
.........##.....
.......####.....
.....######....#
...###....##..##
..##.##....#####
.##..##.....####
##..........####
.##.........####
..###......#####
....####..##..##
.......####....#
........###.....
.........##.....
""",
'anchor': """
......####......
.....##..##.....
.....##..##.....
......####......
.......##.......
....########....
.......##.......
.......##.......
.##....##....##.
####...##...####
.###...##...###.
..###..##..###..
...##########...
.....######.....
.......##.......
""",
'crown': """
......###......
......###......
.#.....#.....#.
###...###...###
.###.#####.###.
.#############.
..####.#.####..
..###..#..###..
..###########..
...#########...
...##.....##...
..###########..
""",
'whale': """
..............###....
.............##.##...
............##...##..
....####...##....##..
..##########.....####
.###........#...###.#
###..##......######..
##...##.......###....
##............##.....
###..........###.....
.####......####......
...##########........
......##.####........
.....###..###........
....###....##........
""",
'shell': """
.......######.....
.....##########...
...###........##..
..##....#####..##.
.##...###...##..##
.##..##..##..##.##
##..##..####.##.##
##..##..##.#.##.##
##..##....##.##.##
.##..#######.##.##
..##..######.##.##
...###......###.##
.....#########..##
.......######..##.
...........#####..
""",
'moon': """
........#####......
.....######........
....#####..........
...####............
..####.............
.####.........#....
.###.........###...
####........#####..
####.........###...
####..........#....
.###...............
.####..............
..####..........##.
...#####......###..
....############...
......########.....
""",
'boat': """
........##........
........###.......
......#.####......
.....##.#####.....
....###.######....
...####.#######...
..#####.########..
.######.#########.
........##........
##################
.###############..
..#############...
....#########.....
..##...##...##....
.####.####.####...
""",
}

def runs(line):
    return [len(run) for run in line.split('.') if run]

def carving(key,title):
    bitmap=STENCILS[key].strip().splitlines()
    assert len(set(map(len,bitmap)))==1,key
    return dict(kind='carving',title=title,rows=[runs(row) for row in bitmap],
                cols=[runs(''.join(column)) for column in zip(*bitmap)])

def organ(title, outline, seed):
    """One acyclic branching lung inside this silhouette, then turn each joint."""
    rng=Random(seed)
    w=max(map(len,outline)); h=len(outline)
    cells={i*w+j for i,row in enumerate(outline) for j,c in enumerate(row) if c=='#'}
    pipes=[0]*(w*h); reached={min(cells)}
    while reached != cells:
        edges=[(s,n,b) for s in sorted(reached) for b,(dx,dy) in enumerate(((0,-1),(1,0),(0,1),(-1,0)))
            if 0<=s%w+dx<w and (n:=s+dy*w+dx) in cells-reached]
        s,n,b=rng.choice(edges); pipes[s]|=1<<b; pipes[n]|=1<<((b+2)%4); reached.add(n)
    root=max(cells,key=lambda s: ((pipes[s].bit_count()),-abs(s-w*h//2)))
    for i in cells:
        k=rng.randrange(4); pipes[i]=((pipes[i]<<k)|(pipes[i]>>(4-k)))&15
    return dict(kind='organ',title=title,width=w,height=h,pipes=pipes,root=root)

def hold(title, layout, seed, turns):
    """Reverse-pull legal pushes to design a solvable placement in this hold."""
    rng=Random(seed); w=len(layout[0]); assert all(len(row)==w for row in layout)
    floor={i*w+j for i,row in enumerate(layout) for j,c in enumerate(row) if c!='#'}
    targets=sorted(i*w+j for i,row in enumerate(layout) for j,c in enumerate(row) if c=='o')
    best=(0,None,None)
    for trial in range(35):
        boxes=set(targets); player=min(floor-boxes); seen=set()
        for _ in range(turns):
            reach={player}; queue=[player]
            for s in queue:
                for d in [-w,1,w,-1]:
                    n=s+d
                    if n in floor-boxes-reach: reach.add(n); queue.append(n)
            moves=[]
            for box in sorted(boxes):
                for d in (-w,1,w,-1):
                    if box+d in reach and box+d*2 in floor-boxes:
                        nb=(boxes-{box})|{box+d}
                        if (tuple(sorted(nb)),box+d*2) not in seen: moves.append((nb,box+2*d))
            if not moves: break
            boxes,player=rng.choice(moves); seen.add((tuple(sorted(boxes)),player))
            distance=sum(min(abs(b%w-t%w)+abs(b//w-t//w) for t in targets) for b in boxes)
            score=distance+len(seen)*.02
            if score>best[0]:best=(score,sorted(boxes),player)
    return dict(kind='hold',title=title,layout=[row.replace('o','.') for row in layout],
                targets=targets,boxes=best[1],player=best[2])

simple=['########','#......#','#..#...#','#.o..o.#','#......#','########']
keel=['#########','#..o....#','#..#..#.#','#..#....#','#....o..#','#.o..#..#','#########']
quay=['##########','#.o#.....#','#..#.#...#','#....o.#.#','##.#...#.#','#o....o..#','##########']
bilge=['##########','#..o...o.#','#.#..#...#','#...#..#.#','#....o...#','#..#..o..#','##########']
fork=['..##...','..##...','#######','#######','..###..','...##..']
heart=['.###.###.','#########','#########','.#######.','..#####..','...###...','....#....']
lungs=['..##..##..','.###..###.','####..####','##########','####..####','####..####','.###..###.','..##..##..']
ribs=['#########','#..###..#','#########','.##.##.##','#########','#.##.##.#','#########']
SONGS = {
'votive':carving('lamp','举灯人的队列'), 'wicks':organ('灯油回路',['####','####','####','####'],11),
'brine':hold('压舱盐仓',simple,6,36), 'sluice':hold('错层分洪',keel,13,90),
'inbreath':organ('支气管风琴',fork,40), 'cistern':carving('anchor','测深人的铅锤'),
'reed':organ('两叶一息',lungs,65), 'systole':organ('心肌传导',heart,19),
'socket':hold('旧船肋间',quay,82,170), 'rafters':carving('boat','倒悬的送祭船'),
'afterimage':carving('whale','镜背的鲸'), 'countercurrent':organ('回流的肋笛',ribs,99),
'orchard':carving('orange','果核里的春天'), 'knuckle':hold('换齿的小船坞',simple,39,52),
'lantern':organ('三盏不灭的灯',ribs,7), 'gill':carving('fish','不属于鲸的鳃'),
'plumb':hold('双槽船闸',bilge,21,155), 'mooring':hold('漂移的泊位',quay,24,120),
'coil':carving('shell','耳蜗里留下的声音'), 'regalia':carving('crown','空着的神座'),
'observatory':carving('moon','最后的月相'),
}
