"""Recompute the inspection plate and metrics from the three delivered source sheets."""
import argparse
import hashlib
from itertools import combinations
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
PLATE = '00_2x2材质三大色盲与灰度可读性检视图.png'
WALL = 'wall_2x2_autotile_sheet.png'
FLUID = 'fluid_water_acid_sheet.png'
HIPPO = 'hippo_base_sheet.png'
FILES = [WALL, FLUID, HIPPO]
BG = (23, 34, 46)
WEIGHTS = np.array([0.2126, 0.7152, 0.0722])
MODES = ['Normal', 'Protanopia', 'Deuteranopia', 'Tritanopia', 'Grayscale']
LABELS = ['正常视觉', '红色盲', '绿色盲', '蓝色盲', '灰度']
NAMES = ['硬骨壁', '软肉壁', '光滑硬壁', '黏液软壁', '海水', '胃酸']
MATRICES = {
    'Protanopia': [[.152286, 1.052583, -.204868], [.114503, .786281, .099216], [-.003882, -.048116, 1.051998]],
    'Deuteranopia': [[.367322, .860646, -.227968], [.280085, .672501, .047413], [-.011820, .042940, .968881]],
    'Tritanopia': [[1.255528, -.076749, -.178779], [-.078411, .930809, .147602], [.004733, .691367, .303900]],
}


def decode(rgb):
    s = np.asarray(rgb, dtype=float) / 255
    return np.where(s <= .04045, s / 12.92, ((s + .055) / 1.055) ** 2.4)


def encode(linear):
    v = np.clip(linear, 0, 1)
    return np.where(v <= .0031308, v * 12.92, 1.055 * v ** (1 / 2.4) - .055)


def simulate(rgb, mode):
    v = decode(rgb)
    if mode == 'Grayscale':
        return np.repeat((v @ WEIGHTS)[..., None], 3, axis=-1)
    return np.clip(v @ np.transpose(MATRICES[mode]), 0, 1) if mode in MATRICES else v


def samples(paths):
    walls, liquid, actor = [Image.open(p).convert('RGBA') for p in paths]
    if [im.size for im in (walls, liquid, actor)] != [(320, 160), (80, 32), (192, 192)]:
        raise ValueError('Unexpected source sheet geometry')
    chips, scenes = [], []
    for x, y in [(0, 0), (160, 0), (0, 80), (160, 80)]:
        tile = walls.crop((x, y, x + 48, y + 48))
        chip = Image.new('RGBA', tile.size, BG)
        chip.alpha_composite(tile)
        chips.append(chip.convert('RGB'))
        scenes.append(chips[-1])
    for y in (0, 16):
        surface = liquid.crop((0, y, 16, y + 16))
        body = liquid.crop((64, y, 80, y + 16))
        chip = Image.new('RGBA', (48, 48), BG)
        scene = Image.new('RGBA', (64, 48), BG)
        scene.alpha_composite(actor.crop((0, 0, 32, 32)), (16, 0))
        for x in range(0, 64, 16):
            for j in range(3):
                tile = surface if j == 0 else body
                if x < 48:
                    chip.alpha_composite(tile, (x, j * 16))
                scene.alpha_composite(tile, (x, 20 + j * 16))
        chips.append(chip.convert('RGB'))
        scenes.append(scene.convert('RGB'))
    return chips, scenes


def features(linear):
    y = linear @ WEIGHTS
    h = np.mean(abs(np.diff(y, axis=1)))
    v = np.mean(abs(np.diff(y, axis=0)))
    d1 = np.mean(abs(y[1:, 1:] - y[:-1, :-1])) / np.sqrt(2)
    d2 = np.mean(abs(y[1:, :-1] - y[:-1, 1:])) / np.sqrt(2)
    rgb = encode(linear).mean(axis=(0, 1))
    return y.mean(), np.array([h, v, d1, d2]), rgb - rgb.mean()


def metrics(chips):
    results = {}
    for mode in MODES:
        values = [features(simulate(im, mode)) for im in chips]
        for a, b in combinations(range(len(chips)), 2):
            ya, ga, ca = values[a]
            yb, gb, cb = values[b]
            results[mode, a, b] = ((max(ya, yb) + .05) / (min(ya, yb) + .05),
                                    np.linalg.norm(ga - gb), np.linalg.norm(ca - cb))
    return results


def font_path(override):
    candidates = [override, '/System/Library/Fonts/Hiragino Sans GB.ttc',
                  'C:/Windows/Fonts/msyh.ttc', '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc']
    for path in candidates:
        if path and Path(path).exists():
            return str(path)
    raise ValueError('Supply a Chinese font with --font PATH')


def plate(scenes, results, font):
    canvas = Image.new('RGB', (1920, 1080), '#111b25')
    draw = ImageDraw.Draw(canvas)
    fonts = {size: ImageFont.truetype(font, size) for size in (17, 19, 22, 25, 38)}
    def label(x, y, s, size=22, fg='#e4ede8'):
        draw.text((x, y), s, font=fonts[size], fill=fg)
    label(52, 34, '鲸魂曲  /  材质可读性检视', 38)
    label(1190, 52, 'MACHADO   1.0     /     LINEAR sRGB     /     3× NEAREST', 19, '#a3c2ba')
    xs = [340, 585, 830, 1075, 1325, 1595]
    english = ['Hard bone', 'Soft flesh', 'Slick hard', 'Mucus soft', 'Seawater', 'Gastric acid']
    for x, name, en in zip(xs, NAMES, english):
        label(x, 109, name, 25)
        label(x, 145, en, 17, '#9db5b3')
    for row, mode in enumerate(MODES):
        top = 180 + 161 * row
        draw.line((52, top - 6, 1868, top - 6), fill='#344952')
        label(52, top + 29, LABELS[row], 25)
        label(52, top + 70, mode, 19, '#a3c2ba')
        for x, im in zip(xs, scenes):
            raster = Image.fromarray(np.uint8(np.rint(encode(simulate(im, mode)) * 255)))
            canvas.paste(raster.resize((im.width * 3, im.height * 3), Image.Resampling.NEAREST), (x, top + 1))
    label(52, 1005, '左四列为原图连续 3×3 格。右两列为同一河马、同一背景上的液面首帧。', 22)
    key = min((k for k in results if k[0] in MODES[1:4] and k[2] < 4), key=lambda k: results[k][0])
    label(1010, 1005, f'最低墙面对比   {key[0]}   ·   {NAMES[key[1]]} / {NAMES[key[2]]}   {results[key][0]:.3f}∶1', 22, '#f2d396')
    return canvas


def report(paths, results):
    lines = ['# 鲸魂曲 · 色盲与灰度审计', '',
             '以仓库三张原图的原生像素取样。下表按材质区域平均明度比较；局部描边、角色与背景的像素级对比会不同。', '',
             '| 原始文件 | SHA-256 |', '|---|---|']
    for p in paths:
        lines.append(f'| {p.name} | `{hashlib.sha256(p.read_bytes()).hexdigest()}` |')
    lines += ['', '## 取样与量纲', '',
              '四墙按硬骨、软肉、光滑硬壁、黏液软壁顺序，从 (0,0)、(160,0)、(0,80)、(160,80) 各取 48×48 px 连续九宫格，含边缘和中心。液体各取首帧表面与第 5 格主体，横铺 3 格，纵向 1 行表面加 2 行主体。透明像素按 Pillow 的 sRGB alpha 合成铺在 #17222E 上。检视图右侧加入待机 (0,0,32,32) 河马；定量液体样本剔除角色，保持同底对照。', '',
              '先解码 sRGB 到线性 RGB，再左乘 Machado 等人严重度 1.0 矩阵并裁至 [0,1]。显示时才编码回 sRGB。灰度使用线性 Y。三类模拟和原色各一行，底部第五行单列灰度对照。[Machado 等人模型及原始矩阵](https://www.inf.ufrgs.br/~oliveira/pubs_files/CVD_Simulation/CVD_Simulation.html)', '',
              '每格数据依次为 **对比度 / ΔG / ΔC**。以 Y = 0.2126R + 0.7152G + 0.0722B 求区域均值，按 (亮 + .05)/(暗 + .05) 算比值。ΔG 是原生像素水平、垂直、两对角方向的平均绝对明度差组成的向量之间的欧氏距离；对角差除以 √2。ΔC 是平均显示 RGB 减去自身通道均值后，两组残差的欧氏距离。ΔC 越小，平均颜色中可用于区分的色度线索越少。[WCAG 相对明度](https://www.w3.org/WAI/WCAG22/Understanding/relative-luminance.html)', '',
              '| 样本对 | ' + ' | '.join(MODES) + ' |', '|---|' + '---:|' * 5]
    for a, b in combinations(range(6), 2):
        cells = ['%.3f / %.4f / %.3f' % results[m, a, b] for m in MODES]
        lines.append(f'| {NAMES[a]} × {NAMES[b]} | ' + ' | '.join(cells) + ' |')
    lines += ['', '## 哪些地方需要第二条线索', '']
    for m in MODES[1:4]:
        keys = [(m, a, b) for a, b in combinations(range(4), 2)]
        for metric, label in [(0, '明度最接近'), (2, '平均色度最接近')]:
            k = min(keys, key=lambda k: results[k][metric])
            ratio, g, c = results[k]
            lines.append(f'- {m} {label}的是{NAMES[k[1]]}与{NAMES[k[2]]}。对比度 {ratio:.3f}∶1，ΔG {g:.4f}，ΔC {c:.3f}。')
    lines += ['', '高对比叠加按硬骨斜切、软肉点阵、光滑硬壁竖槽、黏液软壁折线分型；黑白双缘让纹样同时跨越暗部和亮部。轮廓与纹向在没有色相时仍可判读。ΔG 是整块统计量，相似梯度也可能来自完全不同的排列；这些数据不能替代玩家观察。', '',
              '液面对比另见「海水 × 胃酸」行。截图可查看同一角色在两种液面前的可见部分。墙面 Shader 只服务墙体；危险液体还可在宿主加入酸池警示符号或固定形状的岸边标记。', '',
              '审核范围为静态原图、统一底色与液体首帧。WCAG 比值在此用作比较指标；游戏材质均值没有对应的文字合格线。检视图保留未加辅助纹样的原始结果。']
    return '\n'.join(lines) + '\n'


def build(paths, output, font=None):
    chips, scenes = samples(paths)
    results = metrics(chips)
    plate(scenes, results, font_path(font)).save(output / PLATE)
    (output / 'colorblind_audit_report.md').write_text(report(paths, results), encoding='utf-8')


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--repo', type=Path, help='Read the original repository sheets directly')
    cli.add_argument('--font', help='CJK font path')
    args = cli.parse_args()
    if args.repo:
        paths = [args.repo / '场景瓦片与视差背景包/tilesets' / name for name in FILES[:2]]
        paths.append(args.repo / '美术精灵动画帧包' / HIPPO)
    else:
        paths = [HERE / 'source' / name for name in FILES]
    build(paths, HERE, args.font)
