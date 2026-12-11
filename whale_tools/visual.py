"""生成离线诊断图，和游戏内无字画面隔离。"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

from .reach import COLORS

LEFT, TOP = 38, 72


def font(size):
    for name in ("DejaVuSansMono.ttf", "/System/Library/Fonts/Menlo.ttc", "C:/Windows/Fonts/consola.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def plot(board, title, legend, dest, layers):
    scale = 28 if board.w <= 32 else 20
    width = max(920, LEFT+scale*board.w+24)
    base = TOP+scale*board.h
    img = Image.new("RGB", (width, base+64), "#091422")
    d = ImageDraw.Draw(img)
    d.text((LEFT, 13), f"{board.room.rid}   /   {title}", font=font(18), fill="#f0f5fa")
    d.text((LEFT, 39), "ENTRY  " + board.spawn, font=font(13), fill="#9db7ce")
    for x in range(0,board.w,4):
        d.text((LEFT+x*scale+3,TOP-16), str(x), font=font(11), fill="#97afca")
    for y in range(0,board.h,2):
        d.text((10,TOP+y*scale+5), str(y), font=font(11), fill="#97afca")
    materials = {1:"#344b61", 2:"#996349", 3:"#764668", 4:"#446363", 6:"#bca179", 7:"#6a8499"}
    for y in range(board.h):
        for x in range(board.w):
            left, top = LEFT+x*scale, TOP+y*scale
            rect = (left,top,left+scale-2,top+scale-2)
            kind = board.kind(x,y)
            flow = board.flow[y*board.w+x]
            fill = materials.get(kind, "#102436")
            if flow in (1,6):
                fill = "#15466b"
            if kind == -2:
                fill = "#742d42" if flow == 2 else "#a23350"
            d.rectangle(rect, fill)
            if kind in (5,8):
                d.rectangle((left,top,left+scale-2,top+3), "#ffe1ae")
            if flow in (3,4,5):
                d.text((left+4,top+3), "^<>"[flow-3], font=font(12), fill="#88dada")
            if layers is not None and kind in (0,5,8,2):
                key = layers.get((x,y))
                if key or kind != 2:
                    inset = 3 if key else scale//2-2
                    d.rounded_rectangle((left+inset,top+inset,left+scale-inset-2,top+scale-inset-2),
                                        3, fill=COLORS[key or "unknown"])
    for item in board.objects:
        if item["kind"] == "ExitDoor":
            b = item["body_px"]
            x, y = LEFT+b["x"]*scale/16, TOP+b["y"]*scale/16
            d.rectangle((x,y,x+b["width"]*scale/16-1,y+b["height"]*scale/16-1), outline="#fff5bc", width=2)
    x = LEFT
    for label, color in legend.items():
        d.rectangle((x,base+23,x+11,base+34), color)
        d.text((x+18,base+20), label, font=font(13), fill="#d7e5ef")
        x += 38+len(label)*8
    dest = Path(dest).resolve()
    dest.parent.mkdir(exist_ok=True,parents=True)
    return img, d, scale, dest


def draw_map(board, colors, routes, out):
    labels = {"Base":"base","Shrimp":"shrimp","Puffer":"puffer","Octopus":"octopus",
              "Combined":"combo","Not found":"unknown"}
    legend = {key: COLORS[val] for key, val in labels.items()}
    image, draw, s, path = plot(board, "STATIC   /   candidate routes", legend,
                                out / (board.room.rid + "-reach.png"), colors)
    def center(pos):
        return (LEFT+(pos[0]+.5)*s, TOP+(pos[1]+.5)*s)
    for key, route in routes.items():
        if not route:
            continue
        line = [center(node["at"]) for node in route]
        if len(line) > 1:
            draw.line(line, "#071522", 5)
            draw.line(line, "#fff8e3", 2)
        x,y = line[-1]
        draw.text((x,y), key, fill="white", font=font(12), anchor="mm", stroke_width=2, stroke_fill="#071522")
    x,y = center(board.start)
    draw.ellipse((x-6,y-6,x+6,y+6),fill="#071522", outline="white",width=2)
    image.save(path)
    return path


def draw_trace(board, samples, out):
    legend = {"Start":"#64f1b3","End":"#ffac6a","Ground":"#8faacc","Air":"#ffe8ab","Shot":"#ff6692"}
    img, d, s, path = plot(board, f"GODOT   /   {len(samples)} physics samples", legend,
                            out / (board.room.rid+"-trace.png"), None)
    previous = None
    for row in samples:
        x, y = LEFT+row["x"]*s/16, TOP+row["y"]*s/16
        if previous:
            a,b,last = previous
            if (row["frame"] == last["frame"]+1 and row.get("gravity") == last.get("gravity")
                    and row["entry"] == last["entry"] and abs(x-a)+abs(y-b) < 2*s):
                d.line((a,b,x,y),legend["Ground" if row["floor"] else "Air"],3)
                if row["shots"] != last["shots"]:
                    d.ellipse((x-4,y-4,x+4,y+4), fill=legend["Shot"])
        previous = x,y,row
    for row, marker in ((samples[0],"Start"), (samples[-1],"End")):
        x, y = LEFT+row["x"]*s/16, TOP+row["y"]*s/16
        d.ellipse((x-6,y-6,x+6,y+6),fill=legend[marker],outline="#091422",width=2)
    img.save(path)
    return path
