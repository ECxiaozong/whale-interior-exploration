# Whale Requiem · 八语出海本地化包

本包面向六幕 Godot 原型、51 房 WhaleForge 网页冒险和海外商店页。主语言为英语。资源键、关卡 ID 和变量名在八种语言中通用。

| 资产 | 覆盖范围 |
|---|---|
| [Godot 原生翻译 CSV](godot/whale_requiem_translations.csv) | 141 键 × 8 语种。含六幕工程全部 134 键（其中 31 个 `slice.*`）、6 个新增语言菜单自称和 1 个鼠标输入名称 |
| [Web JSON](web/i18n_8lang.json) | 416 键 × 8 语种。141 个 Godot 键、253 条原网页版词语和句子、22 个网页补充键。含 51 个房名、全部 50 条非空房间提示、六幕名、能力、菜单、结局及统计 |
| [商店 JSON](steam_store/steam_store_8lang.json) · [商店审稿和复制版](steam_store/Steam_Store_Copy_8_Languages.md) | 每语种 1 个品牌标题及副标题建议、1 条短描述、1 份 BBCode 详情、5 个卖点、3 条预告字幕和 1 条 itch.io 标语 |
| [八语术语表](glossary/terminology_8lang.md) | 22 个术语，含专名、物件、动作、墙面材质与两条物理规则 |
| [校验器](validate_localization.py) · [逐项宽度报告](viewport_width_report.tsv) | Python 标准库。TSV 含 672 条记录，每条列出估算宽度、像素预算和代入变量后的显示文字 |

## 文案口径

以 `Godot4_鲸魂曲原型工程/assets/data/03_海外提交英文与中英双语UI文案包.json` 的 `strings` 为六幕基准，同时核对 `技术验证_Godot与数值标定` 下的同名文案。中英文保留原句，结局栏 `slice.stats` 把分隔点两侧各三个空格收为一个。按三位数时长和橘子数代入，英语估宽从 285 px 降至 225 px，栏宽为 278 px。

网页版以 `鲸体关卡工坊/js/requiem-copy.json` 为准，用战役样例的稳定 ID 对齐房名。六幕原型的 `ui.start` 是“新游戏 / New Game”，网页保留 `web.ui.start` 的“开始 / Start”。镜湖初照原本没有房间提示，首次映桥仍留给玩家自己发现。两版能力和房间文本通过各自对应的键使用。

商店文案依据 `出海宣发与Playtest套件/01_English_PressKit_IGF_IndieCade_Steam.md`。六幕、键鼠操作、墙面对反冲和吸附的不同反馈均沿用原型口径。51 房只用于介绍网页战役。游戏内字幕和术语表含结局信息，商店短描述和预告字幕可用于公开展示。

## Godot 4 接入

1. 将 CSV 复制到目标工程的 `res://` 下，让编辑器按 CSV Translation、逗号分隔导入。在 Project Settings → Localization → Translations 中确认八个生成的翻译资源均已登记。文件使用 UTF-8 无 BOM 和 CRLF。[Godot 4.4 CSV 导入说明](https://docs.godotengine.org/en/4.4/tutorials/assets_pipeline/importing_translations.html)
2. 语言选择器传入 `en / zh_CN / ja / ko / es / fr / de / pt_BR` 中的一个值。现有原型通过双语 JSON 和二态按钮切换。接入时把入口绑定到 `ui.language`，八个选项使用 `ui.english` 至 `ui.portuguese_brazil` 对应的语言自称。存档记录选择的 locale，换场景时复用。
3. 调用 `tr(key)` 后再填入变量。键鼠映射从当前输入配置读取，鼠标左键的译名可取 `tr("input.fire")`。例如下例在西语下显示「Naranjas recogidas · 12」。[TranslationServer](https://docs.godotengine.org/en/4.4/classes/class_translationserver.html)

```gdscript
TranslationServer.set_locale("es")
count_label.text = tr("slice.count").format({"count": 12})
```

`slice.lang` 和 `slice.language_hud` 的中英文基准含旧双语切换器的字样。八项菜单的 HUD 可以显示当前语言代码，完整菜单展开后显示语言自称。打包时用实际字体复核日文、韩文、变音字母与省略号的字形。

## 网页与官网接入

`strings[key][locale]` 是统一的文本入口。`phrase_keys[中文原句]` 用于现有网页版的原句查找。`language_names[locale]` 提供语言菜单自称。新代码优先使用稳定键，例如 `web.room.daybreak.name`、`ability.shrimp` 和 `web.ending.title`。地图连接、遗迹状态和数量采用整句模板，便于不同语言调整语序。

```js
const pack = await fetch("./web/i18n_8lang.json").then(response => response.json());
function text(key, locale, values = {}) {
  const row = pack.strings[key];
  const template = row?.[locale] ?? row?.[pack.default_locale] ?? key;
  return template.replace(/\{(\w+)\}/g, (token, name) => values[name] ?? token);
}

roomHeading.textContent = text("web.room.daybreak.name", "ja");
endingHeading.textContent = text(pack.phrase_keys["潮声回来了"], "fr");
counter.textContent = text("web.hud.orange_count", "pt_BR", {count: 12});
```

网页的现有双语 `toggleLocale()` 需要改为按所选语言查表。语言属性可将资源代码中的下划线换成连字符，例如 `document.documentElement.lang = "pt-BR"`。正文写入 `textContent`，Steam BBCode 单独用于商店编辑器。

## 商店交付

`steam_store_8lang.json` 的顶层键为语言代码，字段名与任务清单一致。Markdown 的代码块保留可粘贴的 BBCode。`[*]` 是列表项起始标记，外层 `[list]` 由 `[/list]` 闭合。英文第一条预告字幕完整保留「Cute hippo. Haunted whale. No words.」。短描述与 itch.io 标语逐语言按 Unicode 码点计数，包括空格和标点。Steam 短描述使用纯文本。[Steamworks 商店文案说明](https://partner.steamgames.com/doc/store/page/description)

| 语言 | Steam 字符数 / 300 | itch.io 字符数 / 120 |
|---|---:|---:|
| en | 236 | 76 |
| zh_CN | 79 | 37 |
| ja | 92 | 35 |
| ko | 128 | 47 |
| es | 272 | 103 |
| fr | 289 | 100 |
| de | 285 | 102 |
| pt_BR | 280 | 95 |

## 复核与宽度预算

从本包目录运行下列命令。校验器默认读取上一级的项目源，也可用 `--source-root "/path/to/鲸鱼体内探索"` 指定权威源所在的仓库。第二条命令把完整 TSV 写到当前目录，摘要输出到标准错误流。校验失败会给出具体键或字段并返回非零退出码。

```sh
python3 validate_localization.py
python3 validate_localization.py --width-report > viewport_width_report.tsv
```

- **完整性**逐键核对 CSV、Web、双语原文和网页原句索引，同时核对八语的键集合、空值、重复键、未翻译标记及直接复制的英中文。语言自称、日中共用汉字和法德同形词按键列出例外。命名占位符允许调换语序，名称和出现次数必须相同。匿名 printf 参数还须保持类型与顺序。
- **版面**取自 `Godot4_鲸魂曲原型工程/scripts/interface.gd` 的 320×180 逻辑视口。10 px 按钮字号、左右各 3 px 边距下，幕按钮可用 38 px，提示按钮 34 px，HUD 语言按钮 40 px。房名栏可用 133 px，结局统计 278 px。底部提示条按原型可缩到的 7 px 字号验算，栏宽 271 px。
- **未在六幕 UI 挂载的标签**使用预留内容宽度。普通菜单 112 px，能力与生命标签 110 px，操作列表 125 px，单列标题和确认问句分别为 306 和 220 px。
- **估算**按 Unicode 东亚宽字符和全角字符计 2 单位，其余可见字符计 1 单位，组合音标计 0。1 单位取字号的一半，最终像素数向上取整。表内同时给出整行宽度和最长连续非空白片段宽度。变量样例取 `999:59`、999 个橘子、6/6 幕、3/3 灵体和 2.5/3 生命。该方法检查给定预算及样例，实际字形宽度、字体回退和更长的运行时输入仍受目标构建影响。

交付时校验通过。84 组标签和提示 × 8 语种共 672 项宽度检查，估算超限为 0。最紧的是日语、韩语和西语提示按钮，均为 30 / 34 px。另用 13 个故障样本检验了缺键、占位符丢失或乱序、未译或空值、非法 CSV、BBCode 错配、商店文本超长和短按钮超宽。未做引擎内八语逐屏截图或母语玩家审校。
