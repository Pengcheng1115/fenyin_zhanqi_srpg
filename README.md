# 《焚银》战棋 SRPG 双卷数据管线与网页战棋原型工程

本项目为长篇暗黑奇幻小说《焚银》改编写作与游玩的双线工程：包含 **第 1 卷《灰塔与腐骨》（第 1–36 章）**、**过渡遭遇战 Skirmish-01**、**第 2 卷《黑帆新娘》（第 37–76 章）** 完整结构化台本与战棋关卡数据库，以及基于 Vite + TypeScript + PixiJS 的 2.5D 战棋内核与《圣城审计卷宗》剧场前端原型。

## 目录结构

```text
焚银_战棋SRPG/
├── data/
│   ├── ssot/
│   │   ├── world_ssot_ledger.json          # 全局货币体系、三笔黑账与银印超凡规则
│   │   ├── characters_roster_v1.json       # 第 1 卷角色视觉锚点与台词音色表
│   │   ├── characters_roster_v2.json       # 第 2 卷新增角色与成长态档案（薇薇安/老鲨鱼/塞西莉亚/伊芙琳/唐纳德等）
│   │   ├── style_guide_antislop.json       # 去网文套话清单与对白节奏准则
│   │   └── master_8vol_roadmap.json        # 八卷总规划（310 章 / 70 剧情节 / 24 战役 / 24 工坊）
│   ├── vol01_grey_tower/
│   │   ├── volume_01_manifest.json         # 第 1 卷主路径编排与文件映射
│   │   ├── ledger_cards_v1.json            # 第 1 卷 18 张证物卡（EV-V1-01 至 EV-V1-18）
│   │   ├── story_nodes/                    # S1-01 至 S1-10 共 10 个纯剧情节 JSON
│   │   └── tactical_stages/                # B1-01 至 B1-04（4 场）+ Skirmish-01（14x10 栈桥甲板遭遇战）
│   └── vol02_black_sail/
│       ├── volume_02_manifest.json         # 第 2 卷主路径编排与 18 节点文件映射
│       ├── ledger_cards_v2.json            # 第 2 卷 16 张证物卡（EV-V2-01 至 EV-V2-16）
│       ├── story_nodes/                    # S2-01 至 S2-10 共 10 个纯剧情节 JSON
│       └── tactical_stages/                # B2-01 至 B2-04 共 4 场水陆/齿轮战术关 JSON
├── yaml_mirror/                            # data/ 全量 JSON 的 1:1 YAML 自动导出镜像
├── tools/
│   └── validate_and_export_yaml.py         # Python 3.10+ 零第三方依赖全仓校验与 YAML 导出工具
├── design-system/                          # 《圣城审计卷宗》视觉与排版规范
├── src/                                    # TypeScript + PixiJS 战棋引擎、剧场 UI 与状态账簿
├── index.html
├── package.json
├── tsconfig.json
└── vite.config.ts
```

## 常用校验与构建命令

1. **SSOT、Manifest、Ledger 与 Skirmish-01 快速自检**（不检查尚未收齐的 S2/B2 节点，用于基建阶段）：
   ```bash
   python tools/validate_and_export_yaml.py --ssot-only
   ```

2. **双卷全量双门控校验 + 全仓禁词扫描 + YAML 镜像导出**：
   ```bash
   python tools/validate_and_export_yaml.py
   ```

3. **前端 TypeScript 类型检查与生产包构建**：
   ```bash
   npx tsc --noEmit
   npm run build
   ```

## 核心校验门控与工程红线

1. **零美元符与零 LaTeX 门控**：全仓文本文件（含 `data/`、`tools/`、`src/`、`design-system/`、`README.md`、`index.html`，自动排除 `node_modules` 与 `dist`）严禁出现美元符（ASCII 36）与任何 LaTeX 数学命令，所有算式统一使用普通文本表达（如 `24 * 4 = 96`）。
2. **章节全覆盖门控**：第 1 卷剧情节与战术关并集精确覆盖第 1 至 36 章；第 2 卷并集精确覆盖第 37 至 76 章；`Skirmish-01` 承接 `S1-10` 并指向 `S2-01`。
3. **证物卡全闭环**：第 1 卷 18 张（`EV-V1-01`–`EV-V1-18`）与第 2 卷 16 张（`EV-V2-01`–`EV-V2-16`）共计 34 张证物卡必须全部被对应卷次的剧情节或战术关引用闭合。
4. **剧本台词体量与字数红线**：纯剧情节台词严格控制为 40–60 句，战术关与 `Skirmish-01` 战中台词严格控制为 25–35 句；所有单句纯中文汉字数不超过 45 字。
5. **战棋地图 BFS 寻路连通**：`B1-01..B1-04`、`Skirmish-01` 与 `B2-01..B2-04` 的 ASCII 地图尺寸须与清单完全一致，出生点均落于合法可通行格且不重叠，经由可通行或可破坏格子必须连通玩家与敌军目标。
6. **1:1 YAML 镜像同步**：校验全部通过后自动清扫过期镜像，并将 `data/` 目录下全部 JSON 1:1 导出为 `yaml_mirror/` 对应 `.yaml` 文件。
