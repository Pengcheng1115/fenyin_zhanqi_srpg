# 《焚银》圣城审计卷宗 SRPG — 视觉设计系统总纲 (MASTER)

本文件为《焚银：圣城审计卷宗》全前端界面（双页账簿书卷、三明治剧情剧场、红字审计证物弹窗、Veo 宽银幕预演器、幕间工坊及 2.5D 战棋指挥台）的唯一权威视觉规范。严格遵守 `zh-ui-pro` 中西文混排与去 AI 塑料感准则。

## 1. 核心美学定位：19 世纪冷峻哥特审计账房

- **题材气韵**：圣三一修道院石室油灯、生铁算盘、湿冷羊皮纸、朱砂云母火漆与缚银铅白蒸汽。
- **反塑料感铁律**：
  - 严禁高饱和蓝紫渐变与零偏移霓虹光晕（No neon glow）。
  - 严禁对中文使用倾斜字体（禁用斜体属性）；强调统一使用字重（500 / 600 / 700）与语义色彩对比。
  - 严禁使用 Emoji 充当按钮或节点图标；全部图标由 `src/ui/icons.ts` 统一输出等线宽内联 SVG 矢量图形。
  - 全仓库文本严格执行零美元符（ASCII 36）与零 LaTeX 命令门控。

## 2. 色彩语义令牌 (Color Tokens)

### 深色石室与账房基底 (Dark Mode Surfaces)
- `--bg-void`: `#0E1014` — 圣城铅灰炭黑（主画布底色）
- `--bg-panel`: `#161A22` — 石青炭板（全局顶栏、战术指挥侧栏、悬浮容器）
- `--bg-panel-deep`: `#11141B` — 凹陷槽位与数据轨底色
- `--bg-hover`: `#1E2430` — 交互悬停态底面

### 羊皮纸卷宗与铁胆墨水 (Parchment Ledger Surfaces)
- `--parchment-base`: `#E6DFD3` — 旧羊皮纸暖白（双页书卷、证物卡与对白稿纸）
- `--parchment-light`: `#F2ECE1` — 提亮羊皮纸面（卡片内页与页眉）
- `--parchment-edge`: `#C9BEAA` — 羊皮纸折痕与 `1px` 细分隔线
- `--ink-dark`: `#1C1917` — 苦槠果铁胆黑墨（羊皮纸主正文，对比度大于 11:1）
- `--ink-muted`: `#524B43` — 褪色账目副墨（注释与章节页码，对比度大于 5.5:1）

### 语义点缀与材质色 (Semantic & Material Accents)
- `--silver-text`: `#CBD5E1` — 缚银冷白（深色基底主文字，对比度大于 11:1）
- `--silver-bright`: `#E2E8F0` — 缚银高光（标题与激活项）
- `--silver-muted`: `#94A3B8` — 冷钢次级文本（深色基底辅助说明，对比度大于 5.8:1）
- `--crimson-seal`: `#991B1B` — 朱砂火漆暗红（未闭环警示、红字审计批注、银蚀险情）
- `--crimson-ink`: `#881313` — 羊皮纸上批红正文（对比度大于 6.8:1）
- `--crimson-bright`: `#DC2626` — 深色基底上的警报红字与敌军标牌
- `--gold-crown`: `#B4833E` — 金王冠暗金（重要边界线、节点激活锚点、Veo 胶片徽记）
- `--gold-bright`: `#D6A456` — 深色基底上的金王冠数字与焦点描边

### 低对比度细边框 (1px Hairlines)
- `--border-dark`: `rgba(203, 213, 225, 0.14)`
- `--border-dark-strong`: `rgba(203, 213, 225, 0.26)`
- `--border-parchment`: `rgba(28, 25, 23, 0.18)`

## 3. 中西文混排字体栈与排版尺度

- **无衬线界面栈 (`--font-sans`)**:
  `"Inter", "Geist", -apple-system, BlinkMacSystemFont, "PingFang SC", "HarmonyOS Sans SC", "Hiragino Sans GB", "Microsoft YaHei UI", "Noto Sans SC", sans-serif`
- **人文与卷宗衬线栈 (`--font-serif`)**:
  `"Source Han Serif SC", "Noto Serif SC", Georgia, serif`
- **账目与代码等宽栈 (`--font-mono`)**:
  `"JetBrains Mono", "Cascadia Code", "Sarasa Mono SC", Consolas, monospace`
- **硬性排版规则**:
  - 中文正文：`line-height: 1.72`，单行阅读宽度严格控制在 `36em` 至 `42em`（对白框与证物鉴定结语）。
  - 中文标题：`line-height: 1.3`，`letter-spacing >= 0`（禁用负字距挤压汉字）。
  - 等宽对齐数字：所有金王冠/银马克/铜便士金额、银蚀百分比、HP、回合数、网格坐标一律启用 `font-variant-numeric: tabular-nums`。

## 4. 界面模块构成与交互节奏

1. **顶部《圣城全局账簿栏》 (`AppShell`)**：固定高度 56px，单行紧凑展示当前卷宗与圣历时间、三级钱袋（金王冠 / 银马克 / 铜便士）、缚银破甲弹存量、核心队友银蚀警戒条，以及【档案袋查看全部证物】与【全节点试玩解锁】开关。
2. **双页羊皮纸书卷 (`LedgerBookView`)**：支持第一卷《灰塔与腐骨》与第二卷《黑帆新娘》实时切换（Vol.2 若仍在编译中显示沉稳等待提示与刷新按钮）。左页呈现卷宗财务黑账摘要（4,292 / 114,000 / 244,200 银马克与 3,000 吨铸塔进度）与参战人员银蚀卡；右页呈现精细 SVG 时间轴节点路径，清晰区分 `[剧情节]`、`[战术关]`、`[幕间工坊]`、`[可选遭遇战]`。
3. **三明治剧情剧场 (`StoryTheaterView`)**：全屏程序化暗沉 4K 质感氛围绘景 Canvas + 左右角色名牌肖像卡（随 `portrait_variant` 动态更新神态标签与克制呼吸动效）+ 底部 `40em` 窄栏哥特羊皮纸对白框。严格按 `veo_slots.trigger_at_line` 触发 16:9 `VeoCutsceneModal`，按 `ui_event: "show_card:EV-..."` 高亮并一键开启 `EvidenceModal`。
4. **2.5D 战棋指挥界面**：左侧全尺寸 PixiJS 交互沙盘，右侧 360px 战术指挥与账务风控栏（当前单位属性、银蚀开炉风险提示、缚银破甲弹装配开关、战中剧情横幅、胜利/失败结算与速通按钮）。
