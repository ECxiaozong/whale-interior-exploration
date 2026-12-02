# 《鲸魂曲》像素美术参考资产包

2026 年 12 月 2 日 16:00 美术对接用。六张图均为 1920 × 1080、16:9、每通道 8 位的 RGB PNG。01–05 是中文设定表，06 是带英文主标题与中文副标的海外展示封面。

## 看图索引

| 图 | 对接时核对什么 |
| --- | --- |
| [01　墙面材质与机关道具](./01_2x2墙面材质矩阵与机关道具设定表.png) | 横向比较硬、软，纵向比较糙、滑。固定鱼骨刺有一列尖肋，可拔的弹性骨刺是单根倒钩。右下橘子回复 1 心。 |
| [02　三灵体与三具遗骨](./02_三灵体与三具干枯骷髅设定表.png) | 按虾、河豚、章鱼的获得顺序逐列看。附身前后保留巨钳、圆笼、多腕三个剪影特征，从发光冷色变为干枯骨色。 |
| [03　双态神像与祭坛蜡烛](./03_双态神像存档点与祭坛蜡烛设定表.png) | 对照同一底座与石壳。阶段 0 以闭眼和白光建立安全感，阶段 2 用壳裂、紫瞳和血红骷髅揭示真容。下栏单列两种烛芯状态。 |
| [04　六幕场景、氛围色板与背景元素](./04_六大器官场景氛围色板与背景元素表.png) | 按口腔、胃、肺、心、脑、倒放归途阅读。肺气道远景可见追视巨眼，心脏壁面可见献祭队列，大脑下半幅的完整桥对应上半幅的缺口。 |
| [05　终极追逐 Boss 鲸鱼鬼魂](./05_终极追逐Boss鲸鱼鬼魂设定表.png) | 侧视图用引线标出头与身体，辅以正面、斜俯视和主角比例。头部接触扣 1 心，躯干、鳍与尾部可穿透。 |
| [06　WHALE REQUIEM 主视觉海报](./06_WhaleRequiem_鲸魂曲_像素主视觉封面海报.png) | 16:9 横向主视觉。左侧保留完整标题，中央骨台上的红领巾把视线引向上方鲸魂，右侧岩壁的第二只眼回望主角。 |

## 像素美术交接

- **角色基准。** 轮廓与设色对照[主角母版 15](../会议可视化图/15_主角小河马最终定型像素形象.jpg)，动作与比例对照[四形态总表 21](../会议可视化图/21_鲸魂曲_主角四形态最终定稿总表.png)。05 直接使用 21 的待机像素，06 在同一图素上微抬口鼻、保留四足着地。优先核对浅蓝宽吻、大月牙眼、粉耳和腮红、亮蓝外缘与红三角领巾。
- **首屏对接。** 可先并排打开 01、03 和 04 的口腔小景，在黑底上检查惨白骨壁、暗红肉褶、固定鱼骨与橘子的辨识度。神像白光与橘子的橙色应能各自引导视线。
- **机关口径。** 硬壁支持虾强反冲，软肉吸能。粗糙面支持章鱼吸附，光滑面会打滑。沉重活板门与船锚需要章鱼吸牢，再借虾反冲掀拔。固定鱼骨刺对本体造成 1 心伤害，河豚态减为 0.5 心。
- **叙事与存档。** 灵体附身后留下遗骨。归途由分身断后，玩家保留能力。祭坛负责存档与满血，蜡烛独立负责照明和全亮开门。远景巨眼只追随视线，不造成伤害。玩法依据见[前置策划五表](../鲸鱼体内探索·前置策划五表.md)和[最新画板全案](../画板导出/鲸魂曲_最新画板全案上下文.md)。
- **导出与取色。** 设定表底色为 `#070B1E`。灵体的通透感由冷色分阶、留空和轮廓亮度表现，成图为不透明 RGB。放大查看时选最近邻插值。图中 Boss 与主角的尺寸差用于美术比对，实际碰撞范围仍按关卡实测确定。

## 六幕取色

下列色值直接取自 04 的六条色带，顺序与图中从左至右一致。

| 幕 | 画面采样色 |
| --- | --- |
| 口腔 | `#0B1525` · `#0F2F53` · `#2D589E` · `#95CBDF` · `#D1C9BE` |
| 胃囊 | `#25111F` · `#752A40` · `#97907C` · `#75A733` · `#A4F139` |
| 肺气道 | `#222239` · `#3A486E` · `#8CB4AC` · `#C2B3AF` · `#D4C9BB` |
| 心脏 | `#26101E` · `#60192E` · `#A02B40` · `#BF5A66` · `#DE6E75` |
| 大脑镜像 | `#281220` · `#8B2236` · `#E74356` · `#824DE3` · `#E9C6F2` |
| 倒放归途 | `#121429` · `#3B2A51` · `#7A379B` · `#B19AA7` · `#C2AFBA` |

## 制作与校验

使用内置 ImageGen 并行生成场景和物件画稿，随后进行像素取样、限色、主角合成与硬边文字排版。封面使用清空角色的骨台底图，再合入正式角色。六张均已逐张目检，并验证 PNG 文件头、解码、RGB 通道与整数像素网格。

<details>
<summary>展开查看英文生图提示词</summary>

共同画风以 15、21 两张图为准，场景使用午夜蓝底、离散色阶与清晰的阶梯状轮廓。下列为各画面的生成指令。成图中的文字均另行排版，04 的口腔小景在排版时已水平翻转，以符合剧本要求的左侧天光。

01. An 11-sample asset catalogue on single perfectly flat #070b1e. EXACTLY 4 columns by 3 rows of cells, each object isolated in center of a strict equally sized cell with deep empty gutters to allow cropping; NO dividing lines, scene or typography. Row one: exactly four little rectangular sideview wall cross-sections with readable play-facing edges: pitted ivory fossil-bone, rough ridged wine-red flesh, polished glazed pale blue ivory bone with linear specular highlights, dark plum fleshy tissue covered in dripping slick mucus. Row two: four items individually: sharp fish backbone with projecting pointy ribs, carved square ivory bone push-crate with X bone motif, faceted soluble translucent white salt cube, single flexible barbed bone spike with bent spring-like root. Row three: three distinct items centered in first three slots: heavy iron floor trapdoor with ring pull handle and hinge, corroded enormous nautical stock anchor, one plump brilliantly orange tangerine with green leaf. Fourth slot empty. Each object only once, complete silhouettes.

02. Six individual sprites, strict 3 columns x 2 rows on perfectly uniform #070b1e, generous margins, each sprite centered in its own equal cell. Entire row one: three luminous semi-transparent ghost animal spirits. Left: curled cyan pistol shrimp, segmented tail fan and single unmistakably oversized forward pincer. Middle: round azure inflated pufferfish with small spines, small fins and puckered mouth. Right: lilac octopus with a bell-shaped mantle and eight curling arms. Each with expressive eyes and a small broken ring of light and drifting pixel motes. Entire row two: their three corresponding dry relics laid to rest, ALL desaturated warm bone, no glow or eyes: broken shrimp exoskeleton with massive empty claw; round hollow puffer skull with spherical rib cage and radially projecting spines; stylized dried octopus skull relic with multiple branching segmented bonelike arms. Match the silhouettes vertically, sprite poses facing inward. Restrained emotionally affecting museum-quality pixel specimens.

03. Strict quadriptych of four isolated objects on flat #070b1e at centers of four equal quadrants. Upper left and upper right are large elaborate matched side-by-side 3/4-front shrine portraits: upper left a perfectly approachable gentle round stone idol with closed crescent eyes, two simple flippers, tiny soft smile, halo of discrete white light pixels; unadorned chunky concentric circular stone altar pedestal. Upper right SAME idol SAME pedestal same pose but shell split open, huge exposed violet vertical eye, revealed heap of small bone skulls, blood-red corrupted shrine with deep crimson ritual light. Distinct readable silhouettes; altar stays wholly inside quadrant. Bottom left only a single melted ivory candle unlit with black wick on saucer, bottom right only same candle with warm gold pixel flame. No merged altar scenery across quadrants. No extra sprites, no frames, no typography.

04. Six atmospheric full-bleed 2D side-scrolling pixel game environment screenshots like six cinematic film stills. STRICT contact sheet 3 columns x 2 rows, ALL SIX equal-sized landscape panels, no margins, no separators, no writing. Region silhouettes, beautiful strong forms, limited color ramps. Row 1 left: dark ocean-blue whale mouth inside monstrous ivory teeth, a single shaft of daylight at far right. Row 1 middle: maroon folds of the whale stomach drape above a bright acid-green pool with bone stepping ledges. Row 1 right: lung airway with curving ivory ribs in a cage rhythm, mint drafts and a distant staring abyssal eye in the wall. Row 2 left: crimson pulsing heart artery passage, large ancient sacrifice mural of procession bearing an offering carved on red wall. Row 2 middle: striking symmetrical brain mirror, above a beautiful pale violet luminous neural garden with a gap in its bridge, below the horizontal waterline a terrifying red reflection with a COMPLETE pale bridge. Row 2 right: corrupted return chase toward bright narrow exit, skull-whale spectre, broken falling bones, purple-black decay crawling back through familiar tunnels. No humans, absolutely NO text, pixel game graphics in the same simple tile language as cute bright-blue hippo atlas.

05. Whale ghost turnaround, on perfectly flat uninterrupted #070b1e background, composed as EXACTLY THREE clearly separated fully contained individual specimens, with generous clean gutters and no text. Top HALF centered: ONE long side-profile ghost of an immense skeletal humpback whale facing LEFT, distinct chalk-cyan long whale cranium at left, wide hinged lower jaw, fading transparent midnight-blue ribs and vertebrae within translucent blue whale outline extending to flukes at RIGHT. Only skull opaque, rest pale translucent in stepped colors. Big silhouette should span 82% width of the sheet. Bottom half: on lower left, second view of SAME haunting ghost whale seen directly from FRONT with symmetry and pectoral fins, and lower right, third view in dramatic overhead oblique perspective with skull, receding ribs and flukes visible. No hippo needed, artist will add exact sprite. Sparse crisp ice-blue glow contour. Flat lit square pixel clusters not feathery or photoreal. Elegant natural history pixel art.

06. Premium narrative indie game store key art. Full bleed 16:9, one cinematic scene. A colossal blue ghost whale, old exposed ivory skull with a huge menacing eye, gracefully passes overhead to the RIGHT in a cathedral-like pelagic abyss, ribs fading across upper half, vast scale, silhouettes of rib arches, a SECOND separate colossal abyssal eye opens in the right cavern wall, subtle violet and muted coral highlights. On a pale ivory vertebra outcrop in the EXACT HORIZONTAL CENTER near lower third, a single small round light periwinkle-blue baby hippopotamus exactly like the supplied mother sprite with the same oversized rounded muzzle, pink cheeks and inner ears, blue outline, huge crescent eye, short legs, and striking red triangular neckerchief faces upper right and looks up at the ghost whale. Tiny hopeful warm bright character against ominous cold husk. Graphic diagonal, strong hierarchy, use negative space, long curving elegant bone forms, restrained pixel motifs, clear silhouettes. LEFTMOST 30% mostly flat midnight-blue negative space with a few silhouettes for a title to be typeset later. DO NOT draw any text, symbols or borders. Art-direct as a finished bespoke pixel key visual, authentic hard pixel artwork not an oil painting.

封面底图修订要求为移除中央小河马、补全后方洞壁及脚下骨台，保留构图、色彩、双眼与标题留白，以便合入正式像素角色。

</details>
