---
name: fenyin-srpg-pipeline
description: >
  Guides development, dual-volume SSOT data authoring, Godot 4.7.2 and PixiJS 8 implementation,
  art asset processing, and validation checks for the Fenyin (焚银) SRPG project. Use when editing
  story or tactical JSON data, running validate_and_export_yaml.py, writing GDScript or TypeScript
  tactics/UI code, or processing character sprites with process_godot_art.py.
---

# 《焚银》战棋 SRPG 研发与双卷管线规范

用于指导《焚银》暗黑奇幻战棋 SRPG 双线工程（**第 1 卷《灰塔与腐骨》（1–36 章）** + **Skirmish-01** + **第 2 卷《黑帆新娘》（37–76 章）**）的 SSOT 数据编排、Godot 4.7.2 与 PixiJS 8 协同开发、美术批处理及全仓硬门控验收。

## 1. 头号工程红线（全仓扫描）

`tools/validate_and_export_yaml.py` 会递归扫描全仓文本文件（含 `.md`、`.json`、`.yaml`、`.yml`、`.py`、`.ts`、`.tsx`、`.js`、`.jsx`、`.css`、`.html`、`.cjs`、`.mjs`、`.gd`、`.gdshader`，仅自动排除 `node_modules`、`dist`、`.git`、`__pycache__`、`.vite`、`.godot`），**包括 `.agents/skills/*/SKILL.md` 在内**：

1. **零 ASCII 36 美元符**：全仓任何文件（代码、注释、台词、Markdown 文档）严禁出现 ASCII 36 美元符。GDScript 禁止使用节点简写符号，一律改用 `get_node("NodePath")`、`get_node_or_null("NodePath")` 或 `%UniqueNode`。
2. **零 LaTeX 数学命令**：严禁出现反斜杠搭配 `frac`、`sqrt`、`sum`、`int`、`alpha`、`beta`、`gamma`、`delta`、`theta`、`times`、`div`、`neq`、`leq`、`geq`、`begin`、`end`、`text`、`left`、`right` 等 LaTeX 命令。所有算式写成普通文本表达式（如 `24 * 4 = 96`、`a / b`），文档路径统一使用正斜杠 `/`。

## 2. 双卷 SSOT 数据结构

核心数据位于 `data/` 目录，经校验后 1:1 镜像导出至 `yaml_mirror/`：

- **`data/ssot/`（全局真相表）**：
  - `world_ssot_ledger.json`：货币体系、三笔黑账与银印超凡规则（锁死口径：北境暗部年赤字 `3000000` 银马克、全大陆存银 `3500` 吨、十二座缚银塔需求 `3000` 吨、玛尔塔抚恤金 `96` 银马克 `(24 * 4)`、教廷总黑账 `244200` 银马克）。
  - `characters_roster_v1.json` / `characters_roster_v2.json`：两卷角色档案、视觉锚点、银印侵蚀初值与台词音色表。
  - `style_guide_antislop.json`：去网文套话禁用词表与对白节奏准则。
  - `master_8vol_roadmap.json`：八卷总规划（锁死总量 `310` 章 / `70` 剧情节 / `24` 战役 / `24` 工坊 / `4` 遭遇战）。
- **`data/vol01_grey_tower/`（第 1 卷《灰塔与腐骨》）**：
  - `volume_01_manifest.json`：主路径编排、文件映射与 `overwatch_districts` 城区坐标。
  - `ledger_cards_v1.json`：18 张证物卡（`EV-V1-01` 至 `EV-V1-18`）。
  - `story_nodes/`：`S1-01` 至 `S1-10` 共 10 个剧情节 JSON。
  - `tactical_stages/`：`B1-01` 至 `B1-04` 共 4 场战役 + 过渡遭遇战 `Skirmish-01_storm_sea_escort.json`。
- **`data/vol02_black_sail/`（第 2 卷《黑帆新娘》）**：
  - `volume_02_manifest.json`：主路径 18 节点编排与文件映射。
  - `ledger_cards_v2.json`：16 张证物卡（`EV-V2-01` 至 `EV-V2-16`）。
  - `story_nodes/`：`S2-01` 至 `S2-10` 共 10 个剧情节 JSON。
  - `tactical_stages/`：`B2-01` 至 `B2-04` 共 4 场水陆/齿轮战术关 JSON。

## 3. 六大硬门控校验标准

执行 `python tools/validate_and_export_yaml.py` 时强制检验以下 6 项门控，任一项不通过即返回非零退出码：

1. **全仓禁词扫描**：全仓（含 `.agents/`）文本文件 ASCII 36 美元符检出数为 `0`，LaTeX 数学命令检出数为 `0`。
2. **章节精确覆盖**：第 1 卷剧情节与战术关 `source_chapters` 并集精确覆盖 `1..36` 章；第 2 卷精确覆盖 `37..76` 章；连续纯剧情节不超过 3 节；`Skirmish-01` 承接 `S1-10` 并指向 `S2-01`。
3. **34 张证物卡闭环引用**：`EV-V1-01..18`（18 张）与 `EV-V2-01..16`（16 张）共 34 张证物卡必须全部被对应卷次的剧情节或战术关引用闭合，不得悬空。
4. **剧本台词体量与字数红线**：
   - 纯剧情节（`S1-01..10`、`S2-01..10`）：`dialogue_lines` 句数严格在 `40..60`，`line_no` 连续，`veo_slots` 1–2 条且 `duration_sec` 在 `8..15`；
   - 战术关与 `Skirmish-01`：`mid_battle_dialogue` 总句数严格在 `25..35`；
   - 所有单句纯中文汉字数必须在 `1..45` 之间（剧情节单句总字符 `<= 60`）。
5. **战棋地图尺寸对齐与 BFS 连通**：`B1-01..B1-04`、`Skirmish-01` 与 `B2-01..B2-04` 的 `ascii_rows` 宽高必须与清单 `map_size` 完全一致，所有地形字符在 `legend` 中定义；出生点须落于合法 `passable == true` 格且互不重叠；经由 `passable == true` 或 `destructible == true` 格子必须存在至少一条连通玩家与敌军目标的 BFS 路径。
6. **1:1 YAML 镜像同步**：全部门控通过后，自动清理过期文件并将 `data/` 下全部 `.json` 1:1 导出至 `yaml_mirror/` 对应 `.yaml`，随后执行二次全仓禁词扫描。

## 4. 双端代码架构与美术管线

### Godot 4.7.2 原型端 (`godot/`)

- **工程配置** (`godot/project.godot`)：Godot `4.7` + `GL Compatibility` 渲染器，主场景 `res://scenes/main.tscn`，视口 `1920x1080`（`canvas_items` / `keep`）。
- **脚本分层** (`godot/scripts/`)：
  - 入口：`godot/scripts/main.gd`（支持 `--selftest` 与 `--capture-showcase` 启动参数）。
  - `godot/scripts/core/`：`asset_loader.gd`、`data_repo.gd`、`game_state.gd`、`theme_factory.gd`。
  - `godot/scripts/tactics/`：`combat_rules.gd`、`tactical_ai.gd`、`tactical_battle_view.gd`、`battle_cutin_overlay.gd`。
  - `godot/scripts/ui/`：`top_audit_bar.gd`、`soren_overwatch_view.gd`、`story_theater_view.gd`、`evidence_drawer.gd`、`workshop_modal.gd`、`cinematic_player.gd`。
- **GDScript 约束**：严禁在任何 `.gd` / `.gdshader` 中写美元符节点简写，一律使用 `get_node()`、`get_node_or_null()`、`%UniqueNode` 或成员引用。

### PixiJS 8 网页端 (`src/`)

- **技术栈** (`package.json`)：`pixi.js` (`^8.6.6`) + `typescript` (`^5.7.2`) + `vite` (`^6.0.5`)。
- **模块分层**：
  - 启动与数据：`src/main.ts`、`src/dataLoader.ts`（通过 `/data/` 读取 JSON）、`src/types.ts`。
  - 状态账簿：`src/state/gameStore.ts`。
  - 战棋内核：`src/tactics/combatRules.ts`、`src/tactics/TacticalBoardApp.ts`。
  - 剧场与卷宗 UI：`src/ui/AppShell.ts`、`src/ui/StoryTheaterView.ts`、`src/ui/LedgerBookView.ts`、`src/ui/EvidenceModal.ts`、`src/ui/WorkshopView.ts`、`src/ui/VeoCutsceneModal.ts`、`src/ui/icons.ts`，样式位于 `src/styles/theme.css`。

### 美术资产处理管线 (`tools/process_godot_art.py`)

- 纯 PIL + numpy 实现 `#8A8A8A` 中性灰四边漫延去背、封闭纯灰孔洞清理、孤立噪点剔除与 2px 轮廓去灰边反混（`--tol` 默认 `24.0`，可用 `--no-clean-holes` 关闭孔洞清理）。
- 内置 `CHAR_FACTION_MAP` 阵营映射（player / neutral / enemy，并支持 `cole`、`vincent` 从 `arena_shield_guard.png` 派生色相与水平翻转）。
- 单次运行自动产出三类透明 RGBA 资产至 `--out-root`（默认 `godot/assets`）：
  - `fullbody/<id>.png`：裁剪透明边距后等比缩放至高度 720px；
  - `portraits/<id>_neutral.png`：256x256 头肩顶对齐居中特写；
  - `units/<id>_token.png`：128x160 战棋全身立牌棋子（4x 超采样绘制阵营金属椭圆底座、脚底投影与 2px 深炭色外描边）。
- 常用命令：

```powershell
# 批量处理 raw/chars 目录下全部角色原画
python tools/process_godot_art.py --batch-dir godot/assets/raw/chars --out-root godot/assets

# 处理单个角色原画并显式指定阵营
python tools/process_godot_art.py path/to/char.png --id roland_wynne --faction player --out-root godot/assets
```

## 5. 必跑验收命令

在项目根目录 `C:/Users/82362/.gemini/antigravity/scratch/焚银_战棋SRPG` 的 Windows PowerShell 下执行（前端命令务必使用 `.cmd` 后缀）：

```powershell
# 1. SSOT / Manifest / Ledger / Skirmish-01 快速自检
python tools/validate_and_export_yaml.py --ssot-only

# 2. 双卷全门控校验 + 全仓美元符/LaTeX 扫描 + 1:1 YAML 镜像导出
python tools/validate_and_export_yaml.py

# 3. 网页端 TypeScript 类型检查
npx.cmd tsc --noEmit

# 4. 网页端生产包构建（tsc --noEmit && vite build）
npm.cmd run build
```
