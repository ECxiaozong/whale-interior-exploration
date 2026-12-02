# 《鲸魂曲》叙事壁画与宣发资产包

[总览画册](00_壁画与宣发总览画册.png) · [六幕无字分镜绘本](六幕高光像素分镜绘本.pdf) · [PNG 复检脚本](validate_murals_store.py)

## 游戏内壁画

六张均为 1280 × 720、8-bit RGB、sRGB PNG。骨石边框属于贴图内容。壁画中的事件是先辈留下的记录，绘本的主镜头跟随小河马当下的经历。

| 幕 | 贴图 | 看图线索 |
|---|---|---|
| 1 · 口腔 | [mural_01_swallowed_harmony.png](murals/mural_01_swallowed_harmony.png) | 远海灯塔照着鱼群，海流把小生灵带过齿尖。 |
| 2 · 胃囊 | [mural_02_shrimp_sacrifice.png](murals/mural_02_shrimp_sacrifice.png) | 虾钳的金色冲击波直指碎闸，骨台上留下虾壳。 |
| 3 · 肺气道 | [mural_03_puffer_ascent.png](murals/mural_03_puffer_ascent.png) | 河豚托起同伴，水流外干裂的气室留下圆刺空壳。 |
| 4 · 心脏 | [mural_04_octopus_anchor.png](murals/mural_04_octopus_anchor.png) | 触腕锁住锈锚，受护的小鱼越过通道，骨台上的八腕垂下。 |
| 5 · 大脑 | [mural_05_mirror_truth.png](murals/mural_05_mirror_truth.png) | 沿水平中线纵向对照三灵与遗骨，下方的鲸眼已经睁开。 |
| 6 · 归途 | [mural_06_requiem_liberation.png](murals/mural_06_requiem_liberation.png) | 三灵牵住鲸魂，小河马穿过断齿，朝海面日出跃去。 |

在 Godot 中可作为背景层的 Sprite2D 或 TextureRect 使用。像素级展示可选 Nearest 采样，TextureRect 保持长宽比。

## 六幕高光分镜绘本

六页横向无字 PDF，每幕一页。先读上方全景，再从左至右读下方特写。前五页的特写把当下的相遇与石刻的记忆交织在一起，最后一页用一幅横向静物留下虾壳、河豚刺骨与章鱼遗骸。绘本和总览包含结局剧透，适合团队审片或有剧透标识的展评。

## 商店与分享

| 文件 | 像素 | 版面 |
|---|---:|---|
| [steam_library_hero_3840x1240.png](store_capsules/steam_library_hero_3840x1240.png) | 3840 × 1240 | Steam 库详情页。纯画面，左侧深蓝海域可供客户端叠加 Logo。 |
| [steam_header_capsule_920x430.png](store_capsules/steam_header_capsule_920x430.png) | 920 × 430 | Steam 商店头部。左侧双行英文标题，右侧主角仰望鲸骨。 |
| [steam_main_capsule_1232x706.png](store_capsules/steam_main_capsule_1232x706.png) | 1232 × 706 | Steam 主胶囊。沿用定稿海报原画，独立放大英文标题。 |
| [itch_cover_630x500.png](store_capsules/itch_cover_630x500.png) | 630 × 500 | itch.io 项目封面。紧凑竖向构图，底部单行英文标题。 |
| [social_og_card_1200x630.png](store_capsules/social_og_card_1200x630.png) | 1200 × 630 | 分享预览。英文标题下排入指定文案 `Cute hippo. Haunted whale. No words.`。 |

五张均为不透明 8-bit RGB PNG，嵌入 sRGB 配置。Steam 两张商店胶囊仅呈现游戏标题与画面。itch.io 推荐按 315:250 比例提供较大封面，630 × 500 是其官方示例。OG 卡按本项目约定制作。独立游戏节使用各场次对应的提交栏位。 [Steamworks 图形资产规格](https://partner.steamgames.com/doc/store/assets) · [itch.io 项目页指南](https://itch.io/docs/creators/getting-started)

## 复检

在安装了 Pillow 的 Python 3 环境中，从本目录执行 `python3 validate_murals_store.py`。也可传入另一份资产包目录。脚本严格匹配 12 个 PNG 路径，逐项检查 IHDR 位深及颜色类型、尺寸、文件大小、结束块、PNG 校验和、完整解码、可见画面对比度及重复画面。任何一项失败均返回非零状态。1 KiB 至 32 MiB 为本交付包的体积检查区间。PDF 单独以 `pdfinfo` 核对页数，并以 `pdftoppm` 渲染六页复核。

## 美术来源与制作

剧情依照《鲸魂曲_最新画板全案上下文》六幕定稿与《04_Itch_Steam_英文宣传页与开发者简报》。内置 image_gen 以定稿图 15（主角）、22（镜像及追逐）和 06（英文主视觉）为参照，生成六幅浮雕、绘本六个主镜头与遗骨尾镜，以及商店所用的三种新构图。英文标题字形直接提取自 06 号海报。Python 完成分区裁剪、镜线校准、像素重采样、字标合成、色彩配置和排版。

<details><summary>生成提示词记录（共同指令与各镜头补充）</summary>

### 浮雕共用指令

Create ONE standalone 16:9 horizontal texture, flat orthographic full bleed ancient cetacean funerary frieze for Whale Requiem. The three supplied images are reference only: #1 is the locked hippo silhouette (red neckerchief, square crescent eye, round muzzle), #2 sets creature cast and tragic world, #3 defines deep indigo palette. Interpret all motifs as chiseled low-relief in a single continuous coastal slate/bone slab with cool gray teal stone, ink dark-blue recess, dusty ultraviolet shade and very sparse oxidized gold inlay. High-end hand-placed PIXEL ART, chunky pixel clusters, cut stepped contours, big readable narrative silhouettes; compelling negative space, slight patina, restrained chips, gorgeous animal design, quiet dark backdrop, fine side-lit relief that could hang on a wall ingame. Slight edge erosion, subtle border of ancient parallel incisions, avoid ornament competing with the action. Central story fully inset all sides, edge-to-edge texture. No text, no letters, no numbers, no runes, no modern signage or captions.

- **Act 1**　A vast ancient whale swims from the left, enormous jaws open to RIGHT; tiny innocent animals following the current accidentally cross the threshold into the mouth. At far upper right a small solitary lighthouse on distant rock marks the way home. Gold currents connect mouth and lantern. Majestic melancholy. Bold ocean-wave carving.
- **Act 2**　Ancient pistol shrimp with ONE ENORMOUS asymmetrical snapping claw in left center discharges its last concentric shock ring across a chasm of bubbling acid, shattering a gate stone into flying wedges, letting tiny fish through. A small spent shrimp husk lies collapsed on the low bone altar below. Give the fractured gate, ring, giant claw clear visual contact. No hippo.
- **Act 3**　An inflated round spiny pufferfish lifts a cluster of small companions on its back up a vertical spiraling current from deep water to a high breach, companions pass through the opening. Lower right, a matching collapsed spiny puffer shell lies trapped alone in a dry air chamber cracked like a drained lake. Continuous narrative carving; distinguish moving water from dry cracked stone.
- **Act 4**　One great octopus knots its tapering eight arms tightly around an immense weathered fluked ship anchor and chain, bracing it across a narrow artery arch, protecting the small animals on its far side. A great whale heart pulses behind. One side of octopus gradually erodes into a pale, silent many-armed skeletal imprint on the stone. Dramatic iconic diagonal anchor.
- **Act 5**　Precisely composed heraldic mirror with horizontal water seam EXACTLY halfway down. Three distinct smiling spirit figures at x=25%,50%,75% above the seam: long pistol shrimp with one snapping claw, round spiny puffer, eight-arm octopus. Directly beneath each one at EXACT reflected position: upside-down dry skeleton of its same species, legible silhouette. Architectural arches mirror vertically; add one huge narrow open whale eye in deep background below between bones, golden pupil. No additional animals. Top half tender and bottom ominous.
- **Act 6**　A huge open-mouthed spectral whale skeleton charges from the left. Three smaller spirits physically cling to and restrain its skull, recognizable clawed shrimp, spiny round puffer and coiling octopus. At far right little round hippo in triangle scarf springs through clearly shattered whale teeth toward a distinct carved rising sun at the surface. Dawn disk and broken teeth make a luminous exit beyond the skull. Keep hippo large enough to read.

### 浮雕定向修订

- **Act 1**　Refine this carved stone game mural, keeping the stone color, pixel texture, eroded rim, lighthouse and whale's skull. Correct the story direction clearly. The creatures are being drawn INTO the gaping mouth from outside. They must be facing and travelling to the LEFT toward the throat. Put a file of tiny innocent shrimp, little fish, and a small round puffer, traveling from the RIGHT edge toward the LEFT dark throat, with at least two still outside the gaping jaws and one having just crossed the rightmost tips of the teeth. Remove the little jumping hippo from the mouth center or make it a very tiny quadruped facing LEFT, scaled like a tiny traveler. Two or three clusters of bubbles trailing on their RIGHT. Whale jaws point towards the right, their tips appear in the middle of the composition; keep lighthouse on far upper right so open sea AND throat both read. Single flat pixelated low relief, muted stone tones, horizontal 16:9 full-bleed, silent and ancient, absolutely no writing.
- **Act 4**　Edit this horizontal 16:9 wordless game mural. Preserve this handsome octopus, massive rusted fluked anchor, dramatic diagonal chain, stone heart, colors and incised border. Show the price paid, the silent husk. Replace the small hippo on the left bridge with an unmistakable distinct shrunken bone-colored EIGHT-ARM OCTOPUS REMNANT lying abandoned on a small bare bone plinth below the bridge; the remnant's empty sockets and all arms droop inertly over the plinth. Move small lives saved to higher far-left arch, they are tiny fish. Make remains pale enough to read at small size; second temporal vignette on lower left occupies around one quarter width. Main living octopus physically wraps the rusty anchor with tentacles to keep it locked in place. Rich dark blue-teal stone with restrained bone-colored top lighting matching whole image. Sharp hand-placed pixels. Do not add any text, symbols or captions.

### 分镜共用指令

Create one cinematic horizontal 16:9 full-bleed unlettered pixel-art keyframe from the wordless game Whale Requiem. #1 is mandatory exact hippo design: tiny squat rounded light periwinkle hippo with one oversized black eye white crescent, broad cream-blue muzzle, pink inner ears, electric blue rim, red triangular scarf, short four legs, no fingers, no clothing. #2 is target art direction and character scale. #3 colors and pixel clustering. Side scrolling 2D scenic stage, gorgeous crisp deliberate sprite pixels and broad clean dark shadow shapes, intricate organic architecture, deep navy, lapis, atmospheric lavender and one warm light per scene. Illustrate one decisive action, asymmetric full composition with clear local contrast, no typography or frame whatsoever. Keep primary forms away from outer edges.

- **Act 1**　Inside the whale mouth looking back towards the left. A narrow vertical seam of apricot daylight between two immense closing teeth silhouettes the tiny blue hippo standing still, staring at daylight. Warm coral fleshy tongue underfoot, huge dark indigo palate looming above, only a few suspended ripples. Scale disparity and quiet wonder.
- **Act 2**　Stomach shrine beside a violet acid pool. Tiny blue hippo and a translucent turquoise pistol shrimp meet eye to eye. The shrimp's single huge bright claw opens, a circle of light connects it to hippo. Immediately beneath the spirit a dry shrimp shell lies on a bone altar. Kneeling silhouettes cut into the background. Intimate solemn medium shot.
- **Act 3**　Lung chamber. A live round golden pufferfish spirit sends the hippo drifting up among gigantic looping rib arches in a twisting updraft, scarf streaming downwards. A small round spiny skeletal puffer shell stays on the low landing. High aerial light cut in the upper left, still dark watching whale eye beyond the ribs, tiny bubbles drawing vertical movement.
- **Act 4**　Heart corridor, blood-red vaulted artery cathedral framing red heart in background. Violet octopus spirit with translucent looping arms catches the ceiling, helping a tiny hippo hang upside down over pale sharp fish bones; one arm connects physically with the hero. At base of passage rests a faded small octopus silhouette. Pulse bands, muted plum ambient light and ruby reflection.
- **Act 5**　Act V. A strictly horizontal mirror boundary across exact center of a field of still water. Exactly ONE tiny hippo stands on the arch of a bridge in a lush pale pink and blue brain dream garden above. An upside-down mirror hippo beneath. In the inverted world the arch has become ivory ribs of a dead whale, candles around a deep red altar and one huge eye. Centered lucid architectural symmetry. Indigo framing, soft tender dream above, terrifying crimson sepulchre below.
- **Act 6**　Act VI finale: tiny hippo leaps LEFT out through shattered whale teeth into golden sunrise on an open sea, red triangle scarf streaming back. Giant spectral blue whale skeleton jaw and illuminated skull surges from the RIGHT in a crimson collapsing mouth-cavern; exactly three small brave spirits hold onto its skull and stop it: violet octopus arms curl its jaw, golden puffer blocks, turquoise shrimp single huge claw emits a flare. Exterior sky and sea on left, interior ribbed cavern on right, marked separation. Capture the moment its feet pass through last teeth. Hero is the only creature escaping.
- **尾镜**　One standalone ultra-wide pixel art silent epilogue still life for Whale Requiem. In a dark abandoned altar niche deep in a whale, precisely three dried ancient remains lie side by side on a single long bone shelf, left a bleached curled pistol shrimp exoskeleton with one giant claw, center a round hollow spiny pufferfish skeleton, right a small octopus husk with eight curled dessicated arms. Dark navy and black, thin ivory edges and three very faint warm embers, a thread of distant dawn at the far edge. Intimate, plain, respectful, mournful, still. No living animals, no hippo, no faces smiling, no text, no lettering, no framing, no icons. Full-bleed. Show these three remains clearly separated within central band. Match the clean layered pixel art of reference #2 and #3.

### 商店原画共用指令

For Whale Requiem create an original unlettered pixel-art promotional illustration. Reference #1 character strictly lock exactly: blue-cream squat baby hippopotamus, short legs, one giant black eye with cream crescent catchlight, pink inner ears, red triangle bandana and bright cobalt stepped outline. #3 is approved poster look, use its dark ultramarine, luminous ivory bone warmed by coral, blocky pixel rendering; #2 is narrative scale. Clean sophisticated deliberate clustered 16-bit pixel art, limited palette with large silhouettes, atmospheric negative space. Show a tiny hippo standing on a pale vertebra promontory, looking up in awe at a huge ghostly blue whalebone skeleton; its clear broad whale skull and pale amber eye face the hero. Deep ocean canyon backdrop with a few coral branches. No writing, no logos, no lettering, no UI, no framing, no ornamental marks.

- **hero**　Compose an ULTRA WIDE panoramic landscape, about 3:1. Place the hippo on its bone outcrop at 47% x 60% y, whale's full skull at 65% x 45% y and its ribcage curves off to far right. Keep entire hippo and entire skull within central horizontal band (y=30–70%) for ultrawide crop. Both leftmost third and rightmost edge are quiet landscape. Broad, almost empty atmospheric negative space to left; subdued dark blues, image motif clear at tiny size. NO type.
- **caps**　Compose a spacious WIDE landscape banner (2:1). Left 44% must be quiet empty midnight water in deep navy for typography added later. Whale skull and hippo occupy the right half. Place full whale skull at x=76%,y=36% facing left, looking down at little hippo on ivory outcrop at x=64% y=70%. Otherworldly but lovable. Skull and hippo have a generous 12% safe margin on all sides, both clearly separated and readable. Dramatic hierarchy. NO type.
- **itch**　Compose compact nearly square 5:4 poster. Large expressive very cute reference hippo at x=50% y=61% stands on a bone ledge, 25% of height, facing huge elongated cetacean skull above and right, full skull visible at x=65% y=26%. Broad arcing ribs over scene, descending scale, face-to-face eye line, hints of antique coral. Bottom 21% of image is a dark deep blue quiet smooth rocky foreground with empty low-detail space for an eventual single line title. NO type.

</details>

