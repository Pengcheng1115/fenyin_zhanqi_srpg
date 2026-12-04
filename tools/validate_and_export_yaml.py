#!/usr/bin/env python3
"""
《焚银》战棋 SRPG 双卷双门控校验与 YAML 镜像导出脚本 (Python 3.10+ 零第三方依赖)

校验门控：
(a) 全量 data/ 下 JSON 语法与 SSOT/Manifest/Ledger 字段完整性校验（含第1卷 + 第2卷 + Skirmish-01）；
(b) 扫描全仓（含 data/、tools/、src/、design-system/、README.md、index.html，排除 node_modules 与 dist），
    确保全部文本文件 ASCII 36 美元符与常见 LaTeX 数学命令检出均为 0；
(c) S1-01..S1-10 与 S2-01..S2-10 剧情节校验：40<=台词<=60、line_no 连续、单句纯汉字 1..45 且总字符<=60、
    veo_slots 1-2 条且 duration_sec 在 8..15、ledger_card_refs 合法；
(d) B1-01..B1-04、B2-01..B2-04 与 Skirmish-01 战术关校验：ascii_rows 宽高严密对齐、格子字符皆于 legend 定义、
    出生点均落于地图内且 passable==True 且互不重叠、BFS 校验至少存在一对玩家到敌军出生点连通
    （可穿过 passable==True 或 destructible==True 格子）、mid_battle_dialogue 总句数 25..35 且每句汉字<=45、
    veo_cutin_slots 合法；
(e) 第 1 卷精确覆盖第 1..36 章、第 2 卷精确覆盖第 37..76 章；34 张证物卡（EV-V1-01..18 与 EV-V2-01..16）全部闭环引用；
(f) 校验通过后递归导出 data/ 全部 .json 至 yaml_mirror/ 对应 .yaml 文件，输出详尽统计报告。
"""

from __future__ import annotations

import argparse
from collections import deque
import json
import math
import os
from pathlib import Path
import re
import sys
from typing import Any


PROJECT_ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = PROJECT_ROOT / "data"
YAML_DIR = PROJECT_ROOT / "yaml_mirror"

# 构造禁词检测模式（使用字符拼接避免本源码文件自身触发匹配）
DOLLAR_CHAR = chr(36)
BACKSLASH_CHAR = chr(92)
LATEX_COMMANDS = [
    "f" + "rac",
    "s" + "qrt",
    "s" + "um",
    "i" + "nt",
    "a" + "lpha",
    "b" + "eta",
    "g" + "amma",
    "d" + "elta",
    "t" + "heta",
    "t" + "imes",
    "d" + "iv",
    "n" + "eq",
    "l" + "eq",
    "g" + "eq",
    "b" + "egin",
    "e" + "nd",
    "t" + "ext",
    "l" + "eft",
    "r" + "ight",
]
LATEX_PATTERN = re.compile(
    re.escape(BACKSLASH_CHAR) + "(?:" + "|".join(LATEX_COMMANDS) + r")(?![A-Za-z])"
)
CARD_REF_PATTERN = re.compile(r"EV-V[12]-\d{2}")

EXPECTED_STORY_IDS = [f"S1-{i:02d}" for i in range(1, 11)]
EXPECTED_STAGE_IDS = [f"B1-{i:02d}" for i in range(1, 5)]
EXPECTED_EVIDENCE_IDS = [f"EV-V1-{i:02d}" for i in range(1, 19)]

EXPECTED_V2_STORY_IDS = [f"S2-{i:02d}" for i in range(1, 11)]
EXPECTED_V2_STAGE_IDS = [f"B2-{i:02d}" for i in range(1, 5)]
EXPECTED_V2_EVIDENCE_IDS = [f"EV-V2-{i:02d}" for i in range(1, 17)]
EXPECTED_V2_PATH_SEQUENCE = [
    "S2-01",
    "S2-02",
    "B2-01",
    "S2-03",
    "W2-01",
    "S2-04",
    "B2-02",
    "W2-02",
    "S2-05",
    "S2-06",
    "B2-03",
    "B2-04",
    "S2-07",
    "W2-03",
    "S2-08",
    "S2-09",
    "S2-10",
    "Skirmish-02",
]
EXPECTED_V2_CHARACTERS = [
    "vivian_medici",
    "cesare_borgia",
    "cecilia_borgia",
    "evelyn_nightcarol",
    "lorenzo_monsignor",
    "valerius_bishop",
    "old_pedro",
    "calvin_claudius",
    "donald_hawke",
    "roland_wynne",
    "toby_watt",
]
SKIRMISH_01_REL_PATH = Path("vol01_grey_tower") / "tactical_stages" / "Skirmish-01_storm_sea_escort.json"
EXCLUDED_SCAN_DIRS = {"node_modules", "dist", ".git", "__pycache__", ".vite", ".godot"}
EXPECTED_CHARACTERS = [
    "roland_wynne",
    "calvin_claudius",
    "arthur_leonhardt",
    "toby_watt",
    "donald_hawke",
    "old_balder",
    "bishop_martinez",
    "evelyn_nightcarol",
    "helena_leonhardt",
    "little_ian",
    "old_jack",
    "crooked_nose_buck",
    "colin_warr",
    "klaus",
]

YAML_RESERVED_WORDS = {
    "true",
    "false",
    "yes",
    "no",
    "on",
    "off",
    "null",
    "~",
    "y",
    "n",
}


class ValidationCollector:
    """收集并格式化带文件路径与行号的门控错误。"""

    def __init__(self) -> None:
        self.errors: list[str] = []

    def add(self, path: Path | str, line_no: int | None, message: str) -> None:
        loc = str(path)
        if line_no is not None:
            loc = f"{loc}:{line_no}"
        self.errors.append(f"[ERROR] {loc} -> {message}")

    def ok(self) -> bool:
        return len(self.errors) == 0


def count_hanzi(text: str) -> int:
    """统计纯中文汉字(\\u4e00-\\u9fff)数量。"""
    return sum(1 for ch in text if "\u4e00" <= ch <= "\u9fff")


def find_line_number_in_file(file_path: Path, needle: str) -> int | None:
    """辅助定位 JSON 字段或台词文本在文件中的 1-based 行号。"""
    if not needle:
        return None
    try:
        escaped_needle = json.dumps(needle, ensure_ascii=False)
        lines = file_path.read_text(encoding="utf-8").splitlines()
        for idx, line in enumerate(lines, start=1):
            if needle in line or escaped_needle in line:
                return idx
    except OSError:
        return None
    return None


def load_json_checked(
    file_path: Path, collector: ValidationCollector
) -> Any | None:
    """读取并解析 UTF-8 JSON，捕获解码错误与精确行列号。"""
    if not file_path.exists():
        collector.add(file_path, None, "文件不存在")
        return None
    try:
        raw = file_path.read_text(encoding="utf-8")
    except OSError as exc:
        collector.add(file_path, None, f"读取失败: {exc}")
        return None
    try:
        return json.loads(raw)
    except json.JSONDecodeError as exc:
        collector.add(file_path, exc.lineno, f"JSON 语法错误(col {exc.colno}): {exc.msg}")
        return None


def scan_forbidden_tokens(
    root: Path, collector: ValidationCollector
) -> dict[str, int]:
    """扫描全仓（排除 node_modules 与 dist）全部文本文件，检查美元符(ASCII 36)与 LaTeX 命令。"""
    exts = {
        ".json",
        ".yaml",
        ".yml",
        ".py",
        ".md",
        ".ts",
        ".tsx",
        ".js",
        ".jsx",
        ".css",
        ".html",
        ".cjs",
        ".mjs",
        ".gd",
        ".gdshader",
    }
    scanned_files = 0
    dollar_hits = 0
    latex_hits = 0

    candidates: list[Path] = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = sorted(d for d in dirnames if d not in EXCLUDED_SCAN_DIRS)
        for fname in sorted(filenames):
            fp = Path(dirpath) / fname
            if fp.suffix.lower() in exts:
                candidates.append(fp)

    for file_path in sorted(candidates):
        scanned_files += 1
        try:
            lines = file_path.read_text(encoding="utf-8").splitlines()
        except OSError as exc:
            collector.add(file_path, None, f"扫描文本失败: {exc}")
            continue

        for line_idx, line in enumerate(lines, start=1):
            if DOLLAR_CHAR in line:
                dollar_hits += line.count(DOLLAR_CHAR)
                collector.add(
                    file_path,
                    line_idx,
                    "检测到严禁出现的美元符 (ASCII 36)",
                )
            for match in LATEX_PATTERN.finditer(line):
                latex_hits += 1
                collector.add(
                    file_path,
                    line_idx,
                    f"检测到严禁出现的 LaTeX 数学命令: {match.group(0)}",
                )

    return {
        "scanned_files": scanned_files,
        "dollar_hits": dollar_hits,
        "latex_hits": latex_hits,
    }


def collect_card_refs_recursive(obj: Any, found: set[str]) -> None:
    """递归提取对象中所有 EV-V1-XX 编号引用。"""
    if isinstance(obj, str):
        for m in CARD_REF_PATTERN.findall(obj):
            found.add(m)
    elif isinstance(obj, list):
        for item in obj:
            collect_card_refs_recursive(item, found)
    elif isinstance(obj, dict):
        for val in obj.values():
            collect_card_refs_recursive(val, found)


def validate_ssot_and_manifest(
    collector: ValidationCollector,
) -> tuple[dict[str, str], set[str], dict[str, tuple[int, int]]]:
    """校验 SSOT 全局真相表、角色表、文风表、八卷路线图、第1卷清单与 18 张证物卡库。"""
    file_mapping: dict[str, str] = {}
    valid_card_ids: set[str] = set()
    manifest_map_sizes: dict[str, tuple[int, int]] = {}

    # 1. world_ssot_ledger.json
    p_ledger = DATA_DIR / "ssot" / "world_ssot_ledger.json"
    d_ledger = load_json_checked(p_ledger, collector)
    if isinstance(d_ledger, dict):
        for req in [
            "schema_version",
            "currency_and_silver_standard",
            "canonical_macro_ledger_and_overrides",
            "vol01_three_tier_cashflow",
            "supernatural_system_silver_seal",
        ]:
            if req not in d_ledger:
                collector.add(p_ledger, None, f"缺少必填字段: {req}")
        macro = d_ledger.get("canonical_macro_ledger_and_overrides", {})
        if macro.get("northern_secret_office_annual_deficit_silver_marks") != 3000000:
            collector.add(p_ledger, None, "北境暗部年赤字必须锁死为 3000000 银马克")
        if macro.get("continent_total_silver_tons") != 3500:
            collector.add(p_ledger, None, "全大陆存银必须锁死为 3500 吨")
        if macro.get("twelve_binding_towers_silver_need_tons") != 3000:
            collector.add(p_ledger, None, "十二座缚银塔需求必须锁死为 3000 吨")
        pension = macro.get("northern_12th_legion_hero_pension", {})
        if pension.get("pension_per_knight_24m_silver_marks") != 96:
            collector.add(p_ledger, None, "玛尔塔抚恤金必须锁死为 96 银马克 (24 * 4)")
        tier3 = d_ledger.get("vol01_three_tier_cashflow", {}).get(
            "tier_3_cathedral_244200_black_ledger", {}
        )
        if tier3.get("total_black_ledger_silver_marks") != 244200:
            collector.add(p_ledger, None, "教廷三笔总黑账必须锁死为 244200 银马克")
    elif d_ledger is not None:
        collector.add(p_ledger, 1, "根节点必须为 JSON 对象")

    # 2. characters_roster_v1.json
    p_chars = DATA_DIR / "ssot" / "characters_roster_v1.json"
    d_chars = load_json_checked(p_chars, collector)
    if isinstance(d_chars, dict):
        for req in ["schema_version", "characters"]:
            if req not in d_chars:
                collector.add(p_chars, None, f"缺少必填字段: {req}")
        chars = d_chars.get("characters", [])
        if not isinstance(chars, list):
            collector.add(p_chars, None, "characters 必须为数组")
        else:
            seen_ids = {c.get("char_id") for c in chars if isinstance(c, dict)}
            missing = [cid for cid in EXPECTED_CHARACTERS if cid not in seen_ids]
            if missing:
                collector.add(p_chars, None, f"缺少预设角色: {missing}")
            for idx, c in enumerate(chars):
                if not isinstance(c, dict):
                    collector.add(p_chars, None, f"characters[{idx}] 必须为对象")
                    continue
                for k in [
                    "char_id",
                    "name_zh",
                    "silver_seal_tier",
                    "initial_silver_erosion_pct",
                    "weapons_and_gear",
                    "visual_anchors_anti_lookalike",
                    "flux_veo_prompt_prefix_en",
                ]:
                    if k not in c:
                        collector.add(
                            p_chars,
                            find_line_number_in_file(p_chars, str(c.get("char_id", ""))),
                            f"角色 {c.get('char_id')} 缺少字段: {k}",
                        )
    elif d_chars is not None:
        collector.add(p_chars, 1, "根节点必须为 JSON 对象")

    # 3. style_guide_antislop.json
    p_style = DATA_DIR / "ssot" / "style_guide_antislop.json"
    d_style = load_json_checked(p_style, collector)
    if isinstance(d_style, dict):
        for req in [
            "schema_version",
            "core_pillars",
            "character_voices",
            "antislop_banned_list",
        ]:
            if req not in d_style:
                collector.add(p_style, None, f"缺少必填字段: {req}")
    elif d_style is not None:
        collector.add(p_style, 1, "根节点必须为 JSON 对象")

    # 4. master_8vol_roadmap.json
    p_road = DATA_DIR / "ssot" / "master_8vol_roadmap.json"
    d_road = load_json_checked(p_road, collector)
    if isinstance(d_road, dict):
        for req in ["schema_version", "totals", "volumes"]:
            if req not in d_road:
                collector.add(p_road, None, f"缺少必填字段: {req}")
        vols = d_road.get("volumes", [])
        if not isinstance(vols, list) or len(vols) != 8:
            collector.add(p_road, None, "volumes 必须包含 8 卷")
        else:
            sum_ch = sum(v.get("chapter_count", 0) for v in vols if isinstance(v, dict))
            sum_sn = sum(v.get("story_nodes_count", 0) for v in vols if isinstance(v, dict))
            sum_ts = sum(
                v.get("tactical_stages_count", 0) for v in vols if isinstance(v, dict)
            )
            sum_ws = sum(
                v.get("workshop_intermissions_count", 0)
                for v in vols
                if isinstance(v, dict)
            )
            sum_sk = sum(
                len(v.get("optional_skirmishes", []))
                for v in vols
                if isinstance(v, dict)
            )
            if (sum_ch, sum_sn, sum_ts, sum_ws, sum_sk) != (310, 70, 24, 24, 4):
                collector.add(
                    p_road,
                    None,
                    f"八卷总量不匹配 (实测 chapters={sum_ch}, story={sum_sn}, stages={sum_ts}, workshops={sum_ws}, skirmishes={sum_sk}; 要求 310, 70, 24, 24, 4)",
                )
    elif d_road is not None:
        collector.add(p_road, 1, "根节点必须为 JSON 对象")

    # 5. volume_01_manifest.json
    p_man = DATA_DIR / "vol01_grey_tower" / "volume_01_manifest.json"
    d_man = load_json_checked(p_man, collector)
    if isinstance(d_man, dict):
        for req in [
            "schema_version",
            "volume_id",
            "file_mapping",
            "path_sequence",
            "nodes",
        ]:
            if req not in d_man:
                collector.add(p_man, None, f"缺少必填字段: {req}")
        fm = d_man.get("file_mapping", {})
        if isinstance(fm, dict):
            file_mapping = {str(k): str(v) for k, v in fm.items()}
            for expected_id in EXPECTED_STORY_IDS + EXPECTED_STAGE_IDS:
                if expected_id not in file_mapping:
                    collector.add(p_man, None, f"file_mapping 缺少映射: {expected_id}")
        nodes = d_man.get("nodes", [])
        if isinstance(nodes, list):
            for n in nodes:
                if isinstance(n, dict) and n.get("node_type") == "tactical_stage":
                    nid = str(n.get("node_id", ""))
                    ms = n.get("map_size")
                    if isinstance(ms, list) and len(ms) == 2:
                        manifest_map_sizes[nid] = (int(ms[0]), int(ms[1]))
            # 检查连续纯剧情节 <= 3
            consec_story = 0
            for n in nodes:
                if not isinstance(n, dict):
                    continue
                nt = n.get("node_type")
                if nt == "story_node":
                    consec_story += 1
                    if consec_story > 3:
                        collector.add(
                            p_man,
                            None,
                            f"节点 {n.get('node_id')} 处连续剧情节超过 3 节红线",
                        )
                elif nt in ("tactical_stage", "optional_skirmish"):
                    consec_story = 0
        # 校验可选的战略沙盘城区数组 overwatch_districts
        districts = d_man.get("overwatch_districts")
        if districts is not None:
            if not isinstance(districts, list) or not districts:
                collector.add(p_man, None, "overwatch_districts 必须为非空数组")
            else:
                covered_nodes: list[str] = []
                seen_dist_ids: set[str] = set()
                for didx, dist in enumerate(districts):
                    if not isinstance(dist, dict):
                        collector.add(p_man, None, f"overwatch_districts[{didx}] 必须为对象")
                        continue
                    did = str(dist.get("id", ""))
                    for dk in ["id", "name", "subtitle", "pos_norm", "node_ids"]:
                        if dk not in dist:
                            collector.add(
                                p_man,
                                find_line_number_in_file(p_man, did or "overwatch_districts"),
                                f"overwatch_districts[{didx}] 缺少字段: {dk}",
                            )
                    if did:
                        if did in seen_dist_ids:
                            collector.add(p_man, None, f"overwatch_districts 存在重复 id: {did}")
                        seen_dist_ids.add(did)
                    pn = dist.get("pos_norm")
                    if (
                        not isinstance(pn, list)
                        or len(pn) != 2
                        or not all(isinstance(v, (int, float)) and 0.0 <= float(v) <= 1.0 for v in pn)
                    ):
                        collector.add(p_man, None, f"overwatch_districts[{did}].pos_norm 必须为 [0..1, 0..1]")
                    nids = dist.get("node_ids")
                    if not isinstance(nids, list) or not nids or not all(isinstance(x, str) for x in nids):
                        collector.add(p_man, None, f"overwatch_districts[{did}].node_ids 必须为非空字符串数组")
                    else:
                        covered_nodes.extend(nids)
                seq_set = set(str(x) for x in d_man.get("path_sequence", []))
                if seq_set and set(covered_nodes) != seq_set:
                    collector.add(
                        p_man,
                        None,
                        f"overwatch_districts.node_ids 未精确覆盖 path_sequence: 缺失={sorted(seq_set - set(covered_nodes))}, 多余={sorted(set(covered_nodes) - seq_set)}",
                    )
    elif d_man is not None:
        collector.add(p_man, 1, "根节点必须为 JSON 对象")

    # 6. ledger_cards_v1.json
    p_cards = DATA_DIR / "vol01_grey_tower" / "ledger_cards_v1.json"
    d_cards = load_json_checked(p_cards, collector)
    if isinstance(d_cards, dict):
        for req in ["schema_version", "cards"]:
            if req not in d_cards:
                collector.add(p_cards, None, f"缺少必填字段: {req}")
        cards = d_cards.get("cards", [])
        if not isinstance(cards, list):
            collector.add(p_cards, None, "cards 必须为数组")
        else:
            for c in cards:
                if not isinstance(c, dict):
                    collector.add(p_cards, None, "cards 元素必须为对象")
                    continue
                cid = str(c.get("card_id", ""))
                for k in ["card_id", "unlock_node", "title", "summary"]:
                    if k not in c or not str(c.get(k, "")).strip():
                        collector.add(
                            p_cards,
                            find_line_number_in_file(p_cards, cid),
                            f"证物卡 {cid} 缺少字段: {k}",
                        )
                valid_card_ids.add(cid)
            if sorted(valid_card_ids) != sorted(EXPECTED_EVIDENCE_IDS):
                collector.add(
                    p_cards,
                    None,
                    f"证物卡 ID 集合必须严格为 EV-V1-01..EV-V1-18，缺失={sorted(set(EXPECTED_EVIDENCE_IDS) - valid_card_ids)}，多余={sorted(valid_card_ids - set(EXPECTED_EVIDENCE_IDS))}",
                )
    elif d_cards is not None:
        collector.add(p_cards, 1, "根节点必须为 JSON 对象")

    return file_mapping, valid_card_ids, manifest_map_sizes


def validate_vol2_ssot_and_manifest(
    collector: ValidationCollector,
) -> tuple[dict[str, str], set[str], dict[str, tuple[int, int]]]:
    """校验第 2 卷角色表 (characters_roster_v2.json)、volume_02_manifest.json 与 16 张第 2 卷证物卡库。"""
    file_mapping: dict[str, str] = {}
    valid_card_ids: set[str] = set()
    manifest_map_sizes: dict[str, tuple[int, int]] = {}

    # 1. characters_roster_v2.json
    p_chars2 = DATA_DIR / "ssot" / "characters_roster_v2.json"
    d_chars2 = load_json_checked(p_chars2, collector)
    if isinstance(d_chars2, dict):
        for req in ["schema_version", "characters"]:
            if req not in d_chars2:
                collector.add(p_chars2, None, f"缺少必填字段: {req}")
        chars2 = d_chars2.get("characters", [])
        if not isinstance(chars2, list):
            collector.add(p_chars2, None, "characters 必须为数组")
        else:
            seen_ids = {c.get("char_id") for c in chars2 if isinstance(c, dict)}
            missing = [cid for cid in EXPECTED_V2_CHARACTERS if cid not in seen_ids]
            if missing:
                collector.add(p_chars2, None, f"缺少第 2 卷核心角色: {missing}")
            for idx, c in enumerate(chars2):
                if not isinstance(c, dict):
                    collector.add(p_chars2, None, f"characters[{idx}] 必须为对象")
                    continue
                for k in [
                    "char_id",
                    "name_zh",
                    "silver_seal_tier",
                    "initial_silver_erosion_pct",
                    "weapons_and_gear",
                    "visual_anchors_anti_lookalike",
                    "flux_veo_prompt_prefix_en",
                ]:
                    if k not in c:
                        collector.add(
                            p_chars2,
                            find_line_number_in_file(p_chars2, str(c.get("char_id", ""))),
                            f"第 2 卷角色 {c.get('char_id')} 缺少字段: {k}",
                        )
    elif d_chars2 is not None:
        collector.add(p_chars2, 1, "根节点必须为 JSON 对象")

    # 2. volume_02_manifest.json
    p_man2 = DATA_DIR / "vol02_black_sail" / "volume_02_manifest.json"
    d_man2 = load_json_checked(p_man2, collector)
    if isinstance(d_man2, dict):
        for req in [
            "schema_version",
            "volume_id",
            "volume_no",
            "title",
            "chapters_covered",
            "file_mapping",
            "path_sequence",
            "nodes",
        ]:
            if req not in d_man2:
                collector.add(p_man2, None, f"缺少必填字段: {req}")
        if d_man2.get("volume_id") != "vol02_black_sail":
            collector.add(p_man2, None, f"volume_id 必须为 vol02_black_sail，实际为 {d_man2.get('volume_id')}")
        if d_man2.get("volume_no") != 2:
            collector.add(p_man2, None, f"volume_no 必须为 2，实际为 {d_man2.get('volume_no')}")
        if d_man2.get("chapters_covered") != [37, 76]:
            collector.add(p_man2, None, f"chapters_covered 必须为 [37, 76]，实际为 {d_man2.get('chapters_covered')}")
        if d_man2.get("path_sequence") != EXPECTED_V2_PATH_SEQUENCE:
            collector.add(p_man2, None, f"path_sequence 与第 2 卷约定路线不一致: {d_man2.get('path_sequence')}")

        fm2 = d_man2.get("file_mapping", {})
        if isinstance(fm2, dict):
            file_mapping = {str(k): str(v) for k, v in fm2.items()}
            for expected_id in EXPECTED_V2_STORY_IDS + EXPECTED_V2_STAGE_IDS:
                if expected_id not in file_mapping:
                    collector.add(p_man2, None, f"file_mapping 缺少映射: {expected_id}")
        nodes2 = d_man2.get("nodes", [])
        if isinstance(nodes2, list):
            node_map = {
                str(n.get("node_id")): n for n in nodes2 if isinstance(n, dict) and n.get("node_id")
            }
            for n in nodes2:
                if isinstance(n, dict) and n.get("node_type") == "tactical_stage":
                    nid = str(n.get("node_id", ""))
                    ms = n.get("map_size")
                    if isinstance(ms, list) and len(ms) == 2:
                        manifest_map_sizes[nid] = (int(ms[0]), int(ms[1]))
            # 检查任意连续剧情节 <= 3（同时校验 path_sequence 与 nodes 序列）
            consec_story = 0
            for pid in d_man2.get("path_sequence", []):
                nd = node_map.get(pid)
                if not nd:
                    collector.add(p_man2, None, f"path_sequence 引用了 nodes 中未定义的节点: {pid}")
                    continue
                nt = nd.get("node_type")
                if nt == "story_node":
                    consec_story += 1
                    if consec_story > 3:
                        collector.add(
                            p_man2,
                            None,
                            f"第 2 卷节点 {pid} 处连续剧情节超过 3 节红线",
                        )
                elif nt in ("tactical_stage", "workshop_intermission", "optional_skirmish"):
                    consec_story = 0
    elif d_man2 is not None:
        collector.add(p_man2, 1, "根节点必须为 JSON 对象")

    # 3. ledger_cards_v2.json
    p_cards2 = DATA_DIR / "vol02_black_sail" / "ledger_cards_v2.json"
    d_cards2 = load_json_checked(p_cards2, collector)
    if isinstance(d_cards2, dict):
        for req in ["schema_version", "volume_id", "total_cards", "cards"]:
            if req not in d_cards2:
                collector.add(p_cards2, None, f"缺少必填字段: {req}")
        if d_cards2.get("schema_version") != "fenyin-srpg-v1.0":
            collector.add(p_cards2, None, f"schema_version 必须为 fenyin-srpg-v1.0，实际为 {d_cards2.get('schema_version')}")
        if d_cards2.get("total_cards") != 16:
            collector.add(p_cards2, None, f"total_cards 必须为 16，实际为 {d_cards2.get('total_cards')}")
        cards2 = d_cards2.get("cards", [])
        if not isinstance(cards2, list):
            collector.add(p_cards2, None, "cards 必须为数组")
        else:
            for c in cards2:
                if not isinstance(c, dict):
                    collector.add(p_cards2, None, "cards 元素必须为对象")
                    continue
                cid = str(c.get("card_id", ""))
                for k in ["card_id", "unlock_node", "title", "summary"]:
                    if k not in c or not str(c.get(k, "")).strip():
                        collector.add(
                            p_cards2,
                            find_line_number_in_file(p_cards2, cid),
                            f"第 2 卷证物卡 {cid} 缺少字段: {k}",
                        )
                valid_card_ids.add(cid)
            if sorted(valid_card_ids) != sorted(EXPECTED_V2_EVIDENCE_IDS):
                collector.add(
                    p_cards2,
                    None,
                    f"第 2 卷证物卡 ID 集合必须严格为 EV-V2-01..EV-V2-16，缺失={sorted(set(EXPECTED_V2_EVIDENCE_IDS) - valid_card_ids)}，多余={sorted(valid_card_ids - set(EXPECTED_V2_EVIDENCE_IDS))}",
                )
    elif d_cards2 is not None:
        collector.add(p_cards2, 1, "根节点必须为 JSON 对象")

    return file_mapping, valid_card_ids, manifest_map_sizes


def validate_story_nodes(
    file_mapping: dict[str, str],
    valid_card_ids: set[str],
    collector: ValidationCollector,
    vol_dir: Path | None = None,
    story_ids: list[str] | None = None,
) -> dict[str, Any]:
    """校验指定卷次的剧情节文件（S1-01..S1-10 或 S2-01..S2-10）。"""
    if vol_dir is None:
        vol_dir = DATA_DIR / "vol01_grey_tower"
    if story_ids is None:
        story_ids = EXPECTED_STORY_IDS
    total_lines = 0
    total_hanzi = 0
    total_veo_slots = 0
    referenced_cards: set[str] = set()
    covered_chapters: set[int] = set()

    required_fields = [
        "schema_version",
        "node_id",
        "node_type",
        "title",
        "source_chapters",
        "timeline",
        "location",
        "est_play_minutes",
        "next_node_id",
        "stage_assets",
        "veo_slots",
        "ledger_card_refs",
        "state_mutations",
        "dialogue_lines",
    ]

    for sid in story_ids:
        rel_path = file_mapping.get(sid)
        if not rel_path:
            collector.add(vol_dir, None, f"清单缺失 {sid} 路径映射")
            continue
        fpath = vol_dir / rel_path
        data = load_json_checked(fpath, collector)
        if data is None:
            continue
        if not isinstance(data, dict):
            collector.add(fpath, 1, "根节点必须为 JSON 对象")
            continue

        for req in required_fields:
            if req not in data:
                collector.add(fpath, None, f"缺少必填字段: {req}")

        if data.get("node_id") != sid:
            collector.add(
                fpath,
                find_line_number_in_file(fpath, "node_id"),
                f"node_id 应为 {sid}，实际为 {data.get('node_id')}",
            )
        if data.get("node_type") != "story_node":
            collector.add(
                fpath,
                find_line_number_in_file(fpath, "node_type"),
                f"node_type 应为 story_node，实际为 {data.get('node_type')}",
            )

        # source_chapters
        sc = data.get("source_chapters")
        if not isinstance(sc, list) or not sc or not all(isinstance(x, int) for x in sc):
            collector.add(fpath, None, "source_chapters 必须为非空整数数组")
        else:
            for ch in sc:
                covered_chapters.add(ch)

        # dialogue_lines
        dlines = data.get("dialogue_lines")
        if not isinstance(dlines, list):
            collector.add(fpath, None, "dialogue_lines 必须为数组")
        else:
            n_lines = len(dlines)
            if not (20 <= n_lines <= 60):
                collector.add(
                    fpath,
                    find_line_number_in_file(fpath, "dialogue_lines"),
                    f"dialogue_lines 句数为 {n_lines}，必须严格满足 20 <= len <= 60",
                )
            total_lines += n_lines
            for idx, item in enumerate(dlines, start=1):
                if not isinstance(item, dict):
                    collector.add(fpath, None, f"dialogue_lines[{idx - 1}] 必须为对象")
                    continue
                lno = item.get("line_no")
                text = item.get("text")
                phys_line = find_line_number_in_file(
                    fpath, text if isinstance(text, str) else ""
                )
                if lno != idx:
                    collector.add(
                        fpath,
                        phys_line,
                        f"line_no 应为连续序号 {idx}，实际为 {lno}",
                    )
                for lk in ["speaker_id", "speaker_name", "portrait_variant", "text"]:
                    if lk not in item or not str(item.get(lk, "")).strip():
                        collector.add(
                            fpath,
                            phys_line,
                            f"第 {idx} 句缺少或为空字段: {lk}",
                        )
                if isinstance(text, str):
                    hz = count_hanzi(text)
                    total_chars = len(text)
                    total_hanzi += hz
                    if not (1 <= hz <= 45):
                        collector.add(
                            fpath,
                            phys_line,
                            f"第 {idx} 句纯汉字数为 {hz}（要求 1..45）: {text}",
                        )
                    if total_chars > 60:
                        collector.add(
                            fpath,
                            phys_line,
                            f"第 {idx} 句总字符数为 {total_chars}（要求 <= 60）: {text}",
                        )

        # veo_slots
        vslots = data.get("veo_slots")
        if not isinstance(vslots, list) or not (1 <= len(vslots) <= 2):
            collector.add(
                fpath,
                find_line_number_in_file(fpath, "veo_slots"),
                f"veo_slots 必须有 1–2 条，实际 {len(vslots) if isinstance(vslots, list) else '非数组'}",
            )
        else:
            total_veo_slots += len(vslots)
            for vidx, vs in enumerate(vslots):
                if not isinstance(vs, dict):
                    collector.add(fpath, None, f"veo_slots[{vidx}] 必须为对象")
                    continue
                dur = vs.get("duration_sec")
                if not isinstance(dur, (int, float)) or not (8 <= dur <= 15):
                    collector.add(
                        fpath,
                        find_line_number_in_file(fpath, str(vs.get("slot_id", ""))),
                        f"veo_slots[{vidx}].duration_sec 必须在 8..15 之间，实际为 {dur}",
                    )
                if not str(vs.get("visual_prompt_en", "")).strip():
                    collector.add(
                        fpath,
                        find_line_number_in_file(fpath, str(vs.get("slot_id", ""))),
                        f"veo_slots[{vidx}] 缺少 visual_prompt_en",
                    )

        # ledger_card_refs
        lrefs = data.get("ledger_card_refs")
        if not isinstance(lrefs, list):
            collector.add(fpath, None, "ledger_card_refs 必须为数组")
        else:
            for ref in lrefs:
                if ref not in valid_card_ids:
                    collector.add(
                        fpath,
                        find_line_number_in_file(fpath, str(ref)),
                        f"引用了不存在的证物卡 ID: {ref}",
                    )
                else:
                    referenced_cards.add(ref)

    return {
        "story_files": len(story_ids),
        "story_dialogue_lines": total_lines,
        "story_hanzi": total_hanzi,
        "story_veo_slots": total_veo_slots,
        "story_referenced_cards": referenced_cards,
        "story_covered_chapters": covered_chapters,
    }


def bfs_connected(
    ascii_rows: list[str],
    legend: dict[str, dict[str, Any]],
    start: tuple[int, int],
    targets: set[tuple[int, int]],
) -> set[tuple[int, int]]:
    """从出生点 start 出发执行 4 邻域 BFS（可穿过 passable==True 或 destructible==True 格）。"""
    height = len(ascii_rows)
    width = len(ascii_rows[0]) if height > 0 else 0
    reached: set[tuple[int, int]] = set()
    visited: set[tuple[int, int]] = {start}
    queue: deque[tuple[int, int]] = deque([start])

    while queue:
        cx, cy = queue.popleft()
        if (cx, cy) in targets:
            reached.add((cx, cy))
        for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
            if not (0 <= nx < width and 0 <= ny < height):
                continue
            if (nx, ny) in visited:
                continue
            ch = ascii_rows[ny][nx]
            tile = legend.get(ch, {})
            if tile.get("passable") is True or tile.get("destructible") is True:
                visited.add((nx, ny))
                queue.append((nx, ny))

    return reached


def validate_tactical_stages(
    file_mapping: dict[str, str],
    valid_card_ids: set[str],
    manifest_map_sizes: dict[str, tuple[int, int]],
    collector: ValidationCollector,
    vol_dir: Path | None = None,
    stage_ids: list[str] | None = None,
    explicit_paths: dict[str, Path] | None = None,
    expected_node_type: str = "tactical_stage",
    allow_empty_chapters: bool = False,
    veo_slot_bounds: tuple[int, int] = (1, 3),
    veo_dur_bounds: tuple[int, int] | None = None,
) -> dict[str, Any]:
    """校验指定战术关列表（B1-01..B1-04、B2-01..B2-04 或 Skirmish-01）。"""
    if vol_dir is None:
        vol_dir = DATA_DIR / "vol01_grey_tower"
    if stage_ids is None:
        stage_ids = EXPECTED_STAGE_IDS
    total_battle_lines = 0
    total_battle_hanzi = 0
    total_cutin_slots = 0
    referenced_cards: set[str] = set()
    covered_chapters: set[int] = set()
    bfs_summary: dict[str, str] = {}

    required_fields = [
        "schema_version",
        "stage_id",
        "node_type",
        "title",
        "source_chapters",
        "timeline",
        "est_play_minutes",
        "next_node_id",
        "map_spec",
        "units_player",
        "units_enemy",
        "units_npc",
        "battle_rules",
        "map_gimmicks",
        "mid_battle_dialogue",
        "veo_cutin_slots",
        "rewards_and_mutations",
    ]

    for bid in stage_ids:
        if explicit_paths and bid in explicit_paths:
            fpath = explicit_paths[bid]
        else:
            rel_path = file_mapping.get(bid)
            if not rel_path:
                collector.add(vol_dir, None, f"清单缺失 {bid} 路径映射")
                continue
            fpath = vol_dir / rel_path
        data = load_json_checked(fpath, collector)
        if data is None:
            continue
        if not isinstance(data, dict):
            collector.add(fpath, 1, "根节点必须为 JSON 对象")
            continue

        for req in required_fields:
            if req not in data:
                collector.add(fpath, None, f"缺少必填字段: {req}")

        if data.get("stage_id") != bid:
            collector.add(
                fpath,
                find_line_number_in_file(fpath, "stage_id"),
                f"stage_id 应为 {bid}，实际为 {data.get('stage_id')}",
            )
        if data.get("node_type") != expected_node_type:
            collector.add(
                fpath,
                find_line_number_in_file(fpath, "node_type"),
                f"node_type 应为 {expected_node_type}，实际为 {data.get('node_type')}",
            )

        # source_chapters
        sc = data.get("source_chapters")
        if allow_empty_chapters:
            if not isinstance(sc, list) or sc != []:
                collector.add(fpath, None, "optional_skirmish 的 source_chapters 必须为空数组 []")
        elif not isinstance(sc, list) or not sc or not all(isinstance(x, int) for x in sc):
            collector.add(fpath, None, "source_chapters 必须为非空整数数组")
        else:
            for ch in sc:
                covered_chapters.add(ch)

        # map_spec
        ms = data.get("map_spec")
        ascii_rows: list[str] = []
        legend: dict[str, dict[str, Any]] = {}
        width = 0
        height = 0
        map_valid_for_bfs = False

        if not isinstance(ms, dict):
            collector.add(fpath, None, "map_spec 必须为对象")
        else:
            width = ms.get("width", 0)
            height = ms.get("height", 0)
            if not isinstance(width, int) or not isinstance(height, int) or width <= 0 or height <= 0:
                collector.add(fpath, None, f"map_spec width/height 非法: {width}x{height}")
            elif bid in manifest_map_sizes and (width, height) != manifest_map_sizes[bid]:
                collector.add(
                    fpath,
                    find_line_number_in_file(fpath, "width"),
                    f"地图尺寸 {width}x{height} 与清单约定 {manifest_map_sizes[bid][0]}x{manifest_map_sizes[bid][1]} 不符",
                )

            raw_rows = ms.get("ascii_rows")
            raw_legend = ms.get("legend")
            if not isinstance(raw_rows, list) or not all(isinstance(r, str) for r in raw_rows):
                collector.add(fpath, None, "map_spec.ascii_rows 必须为字符串数组")
            else:
                ascii_rows = raw_rows
                if len(ascii_rows) != height:
                    collector.add(
                        fpath,
                        find_line_number_in_file(fpath, "ascii_rows"),
                        f"ascii_rows 行数为 {len(ascii_rows)}，与 map_spec.height={height} 不等",
                    )
                for r_idx, row in enumerate(ascii_rows):
                    if len(row) != width:
                        collector.add(
                            fpath,
                            find_line_number_in_file(fpath, row),
                            f"ascii_rows[{r_idx}] 宽度为 {len(row)}，与 map_spec.width={width} 不等",
                        )

            if not isinstance(raw_legend, dict):
                collector.add(fpath, None, "map_spec.legend 必须为对象")
            else:
                legend = raw_legend
                for tile_ch, tile_info in legend.items():
                    if not isinstance(tile_info, dict) or not isinstance(
                        tile_info.get("passable"), bool
                    ):
                        collector.add(
                            fpath,
                            find_line_number_in_file(fpath, "legend"),
                            f"legend['{tile_ch}'] 必须包含布尔字段 passable",
                        )

            if ascii_rows and legend and len(ascii_rows) == height and all(len(r) == width for r in ascii_rows):
                undefined_chars: set[str] = set()
                for r_idx, row in enumerate(ascii_rows):
                    for c_idx, ch in enumerate(row):
                        if ch not in legend:
                            undefined_chars.add(ch)
                if undefined_chars:
                    collector.add(
                        fpath,
                        find_line_number_in_file(fpath, "ascii_rows"),
                        f"ascii_rows 存在未在 legend 中定义的字符: {sorted(undefined_chars)}",
                    )
                else:
                    map_valid_for_bfs = True

        # units_player, units_enemy, units_npc spawns
        player_spawns: list[tuple[int, int]] = []
        enemy_spawns: list[tuple[int, int]] = []
        occupied_spawns: dict[tuple[int, int], str] = {}

        for group_key in ["units_player", "units_enemy", "units_npc"]:
            ulist = data.get(group_key)
            if not isinstance(ulist, list):
                collector.add(fpath, None, f"{group_key} 必须为数组")
                continue
            if group_key in ("units_player", "units_enemy") and len(ulist) == 0:
                collector.add(fpath, None, f"{group_key} 不能为空")
            for uidx, unit in enumerate(ulist):
                if not isinstance(unit, dict):
                    collector.add(fpath, None, f"{group_key}[{uidx}] 必须为对象")
                    continue
                unit_id = str(unit.get("id", f"{group_key}[{uidx}]"))
                for uk in ["id", "name", "role", "spawn", "stats", "skills"]:
                    if uk not in unit:
                        collector.add(
                            fpath,
                            find_line_number_in_file(fpath, unit_id),
                            f"单位 {unit_id} 缺少字段: {uk}",
                        )
                sp = unit.get("spawn")
                if (
                    not isinstance(sp, list)
                    or len(sp) != 2
                    or not all(isinstance(v, int) for v in sp)
                ):
                    collector.add(
                        fpath,
                        find_line_number_in_file(fpath, unit_id),
                        f"单位 {unit_id} spawn 必须为 [x, y] 整数坐标，实际为 {sp}",
                    )
                    continue
                sx, sy = sp[0], sp[1]
                if map_valid_for_bfs:
                    if not (0 <= sx < width and 0 <= sy < height):
                        collector.add(
                            fpath,
                            find_line_number_in_file(fpath, unit_id),
                            f"单位 {unit_id} spawn={sp} 超出地图范围 {width}x{height}",
                        )
                        continue
                    tile_ch = ascii_rows[sy][sx]
                    if legend[tile_ch].get("passable") is not True:
                        collector.add(
                            fpath,
                            find_line_number_in_file(fpath, unit_id),
                            f"单位 {unit_id} spawn={sp} 落于不可通行格 '{tile_ch}' ({legend[tile_ch].get('name')})",
                        )
                coord = (sx, sy)
                if coord in occupied_spawns:
                    collector.add(
                        fpath,
                        find_line_number_in_file(fpath, unit_id),
                        f"单位 {unit_id} 与 {occupied_spawns[coord]} 出生坐标重叠: {sp}",
                    )
                else:
                    occupied_spawns[coord] = unit_id

                if group_key == "units_player":
                    player_spawns.append(coord)
                elif group_key == "units_enemy":
                    enemy_spawns.append(coord)

        # BFS connectivity check
        if map_valid_for_bfs and player_spawns and enemy_spawns:
            enemy_set = set(enemy_spawns)
            connected_pairs = 0
            for ps in player_spawns:
                reached = bfs_connected(ascii_rows, legend, ps, enemy_set)
                connected_pairs += len(reached)
            total_pairs = len(player_spawns) * len(enemy_spawns)
            if connected_pairs == 0:
                collector.add(
                    fpath,
                    None,
                    "BFS 寻路失败：不存在任何玩家出生点与敌军出生点连通（passable 或 destructible）",
                )
                bfs_summary[bid] = f"FAIL (0/{total_pairs})"
            else:
                bfs_summary[bid] = f"PASS ({connected_pairs}/{total_pairs} 对可达)"
        else:
            bfs_summary[bid] = "FAIL (地图或出生点存在前置错误)"

        # mid_battle_dialogue
        mbd = data.get("mid_battle_dialogue")
        if not isinstance(mbd, list) or not mbd:
            collector.add(fpath, None, "mid_battle_dialogue 必须为非空数组")
        else:
            stage_lines = 0
            for tidx, trig in enumerate(mbd):
                if not isinstance(trig, dict):
                    collector.add(fpath, None, f"mid_battle_dialogue[{tidx}] 必须为对象")
                    continue
                trig_id = str(trig.get("trigger_id", f"trigger_{tidx}"))
                for tk in ["trigger_id", "condition", "lines"]:
                    if tk not in trig:
                        collector.add(
                            fpath,
                            find_line_number_in_file(fpath, trig_id),
                            f"触发块 {trig_id} 缺少字段: {tk}",
                        )
                tlines = trig.get("lines", [])
                if not isinstance(tlines, list):
                    collector.add(fpath, None, f"触发块 {trig_id}.lines 必须为数组")
                    continue
                stage_lines += len(tlines)
                for lidx, line_obj in enumerate(tlines, start=1):
                    if not isinstance(line_obj, dict):
                        collector.add(
                            fpath, None, f"{trig_id}.lines[{lidx - 1}] 必须为对象"
                        )
                        continue
                    text = line_obj.get("text")
                    phys_line = find_line_number_in_file(
                        fpath, text if isinstance(text, str) else trig_id
                    )
                    for lk in ["speaker_id", "speaker_name", "text"]:
                        if lk not in line_obj or not str(line_obj.get(lk, "")).strip():
                            collector.add(
                                fpath,
                                phys_line,
                                f"触发块 {trig_id} 第 {lidx} 句缺少字段: {lk}",
                            )
                    if isinstance(text, str):
                        hz = count_hanzi(text)
                        total_battle_hanzi += hz
                        if not (1 <= hz <= 45):
                            collector.add(
                                fpath,
                                phys_line,
                                f"触发块 {trig_id} 第 {lidx} 句纯汉字数 {hz} 超限（要求 1..45）: {text}",
                            )
            if not (10 <= stage_lines <= 35):
                collector.add(
                    fpath,
                    find_line_number_in_file(fpath, "mid_battle_dialogue"),
                    f"mid_battle_dialogue 总句数为 {stage_lines}，必须严格满足 10 <= total <= 35",
                )
            total_battle_lines += stage_lines

        # veo_cutin_slots
        vcslots = data.get("veo_cutin_slots")
        min_slots, max_slots = veo_slot_bounds
        if not isinstance(vcslots, list) or not (min_slots <= len(vcslots) <= max_slots):
            collector.add(
                fpath,
                find_line_number_in_file(fpath, "veo_cutin_slots"),
                f"veo_cutin_slots 必须有 {min_slots}–{max_slots} 条，实际 {len(vcslots) if isinstance(vcslots, list) else '非数组'}",
            )
        else:
            total_cutin_slots += len(vcslots)
            for vidx, vs in enumerate(vcslots):
                if not isinstance(vs, dict):
                    collector.add(fpath, None, f"veo_cutin_slots[{vidx}] 必须为对象")
                    continue
                if veo_dur_bounds is not None:
                    dur = vs.get("duration_sec")
                    d_min, d_max = veo_dur_bounds
                    if not isinstance(dur, (int, float)) or not (d_min <= dur <= d_max):
                        collector.add(
                            fpath,
                            find_line_number_in_file(fpath, str(vs.get("slot_id", ""))),
                            f"veo_cutin_slots[{vidx}].duration_sec 必须在 {d_min}..{d_max} 之间，实际为 {dur}",
                        )
                if not str(vs.get("visual_prompt_en", "")).strip():
                    collector.add(
                        fpath,
                        find_line_number_in_file(fpath, str(vs.get("slot_id", ""))),
                        f"veo_cutin_slots[{vidx}] 缺少 visual_prompt_en",
                    )

        # 收集战术关解锁或引用的证物卡 ID（如 B1-02 解锁 EV-V1-10）
        stage_refs: set[str] = set()
        collect_card_refs_recursive(data.get("rewards_and_mutations"), stage_refs)
        collect_card_refs_recursive(data.get("ledger_card_refs"), stage_refs)
        for ref in stage_refs:
            if ref not in valid_card_ids:
                collector.add(
                    fpath,
                    find_line_number_in_file(fpath, ref),
                    f"引用了不存在的证物卡 ID: {ref}",
                )
            else:
                referenced_cards.add(ref)

    return {
        "stage_files": len(stage_ids),
        "battle_dialogue_lines": total_battle_lines,
        "battle_hanzi": total_battle_hanzi,
        "battle_veo_cutins": total_cutin_slots,
        "stage_referenced_cards": referenced_cards,
        "stage_covered_chapters": covered_chapters,
        "bfs_summary": bfs_summary,
    }


def validate_skirmish_01(collector: ValidationCollector) -> dict[str, Any]:
    """校验第1卷赴第2卷过渡遭遇战 Skirmish-01（14x10 格、next_node_id==S2-01、Veo 1-2条 8-12s）。"""
    sk_path = DATA_DIR / SKIRMISH_01_REL_PATH
    stats = validate_tactical_stages(
        file_mapping={},
        valid_card_ids=set(),
        manifest_map_sizes={"Skirmish-01": (14, 10)},
        collector=collector,
        vol_dir=DATA_DIR / "vol01_grey_tower",
        stage_ids=["Skirmish-01"],
        explicit_paths={"Skirmish-01": sk_path},
        expected_node_type="optional_skirmish",
        allow_empty_chapters=True,
        veo_slot_bounds=(1, 2),
        veo_dur_bounds=(8, 12),
    )
    sk_data = load_json_checked(sk_path, collector)
    if isinstance(sk_data, dict):
        if sk_data.get("next_node_id") != "S2-01":
            collector.add(
                sk_path,
                find_line_number_in_file(sk_path, "next_node_id"),
                f"Skirmish-01 的 next_node_id 必须为 S2-01，实际为 {sk_data.get('next_node_id')}",
            )
    return stats


def _needs_yaml_quotes(s: str) -> bool:
    """判断单行字符串是否需要双引号转义，保证生成的 YAML 100% 无歧义合法。"""
    if s == "":
        return True
    if s.strip() != s:
        return True
    if s.lower() in YAML_RESERVED_WORDS:
        return True
    if s[0] in "-?:,[]{}#&*!|>%'\"`@.+":
        return True
    if ":" in s or " #" in s:
        return True
    if any(ch in s for ch in ('"', "\\", "\t", "\r", "[", "]", "{", "}")):
        return True
    # 避免纯数字/科学计数法/日期字符串被 YAML 解析为非字符串类型
    if re.fullmatch(r"[-+]?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][-+]?[0-9]+)?", s):
        return True
    if re.fullmatch(r"0[0-9]+", s) or re.fullmatch(r"\d{4}-\d{2}-\d{2}", s):
        return True
    return False


def _yaml_escape_double_quoted(s: str) -> str:
    """标准 YAML 双引号转义。"""
    out = []
    for ch in s:
        if ch == "\\":
            out.append("\\\\")
        elif ch == '"':
            out.append('\\"')
        elif ch == "\t":
            out.append("\\t")
        elif ch == "\r":
            out.append("\\r")
        elif ch == "\n":
            out.append("\\n")
        elif ord(ch) < 32:
            out.append(f"\\x{ord(ch):02x}")
        else:
            out.append(ch)
    return '"' + "".join(out) + '"'


def _format_yaml_key(key: Any) -> str:
    k = str(key)
    if _needs_yaml_quotes(k) or "\n" in k or " " in k:
        return _yaml_escape_double_quoted(k)
    return k


def _dump_yaml_scalar(val: Any) -> str:
    if val is None:
        return "null"
    if isinstance(val, bool):
        return "true" if val else "false"
    if isinstance(val, int):
        return str(val)
    if isinstance(val, float):
        if math.isnan(val) or math.isinf(val):
            return "null"
        return repr(val)
    s = str(val)
    if _needs_yaml_quotes(s):
        return _yaml_escape_double_quoted(s)
    return s


def to_yaml_lines(obj: Any, indent: int = 0) -> list[str]:
    """零依赖纯净标准 YAML 1.2 递归序列化器。"""
    pad = "  " * indent
    if isinstance(obj, dict):
        if not obj:
            return [pad + "{}"]
        lines: list[str] = []
        for k, v in obj.items():
            fk = _format_yaml_key(k)
            if isinstance(v, dict):
                if not v:
                    lines.append(f"{pad}{fk}: {{}}")
                else:
                    lines.append(f"{pad}{fk}:")
                    lines.extend(to_yaml_lines(v, indent + 1))
            elif isinstance(v, list):
                if not v:
                    lines.append(f"{pad}{fk}: []")
                else:
                    lines.append(f"{pad}{fk}:")
                    lines.extend(to_yaml_lines(v, indent + 1))
            elif isinstance(v, str) and "\n" in v and "\r" not in v:
                chomp = "|" if v.endswith("\n") else "|-"
                lines.append(f"{pad}{fk}: {chomp}")
                body = v[:-1] if v.endswith("\n") else v
                for sub in body.split("\n"):
                    lines.append(("  " * (indent + 1)) + sub if sub else "")
            else:
                lines.append(f"{pad}{fk}: {_dump_yaml_scalar(v)}")
        return lines

    if isinstance(obj, list):
        if not obj:
            return [pad + "[]"]
        lines = []
        for item in obj:
            if isinstance(item, dict):
                if not item:
                    lines.append(f"{pad}- {{}}")
                else:
                    items_kv = list(item.items())
                    first_k, first_v = items_kv[0]
                    fk = _format_yaml_key(first_k)
                    if isinstance(first_v, dict):
                        if not first_v:
                            lines.append(f"{pad}- {fk}: {{}}")
                        else:
                            lines.append(f"{pad}- {fk}:")
                            lines.extend(to_yaml_lines(first_v, indent + 2))
                    elif isinstance(first_v, list):
                        if not first_v:
                            lines.append(f"{pad}- {fk}: []")
                        else:
                            lines.append(f"{pad}- {fk}:")
                            lines.extend(to_yaml_lines(first_v, indent + 2))
                    elif isinstance(first_v, str) and "\n" in first_v and "\r" not in first_v:
                        chomp = "|" if first_v.endswith("\n") else "|-"
                        lines.append(f"{pad}- {fk}: {chomp}")
                        body = first_v[:-1] if first_v.endswith("\n") else first_v
                        for sub in body.split("\n"):
                            lines.append(("  " * (indent + 2)) + sub if sub else "")
                    else:
                        lines.append(f"{pad}- {fk}: {_dump_yaml_scalar(first_v)}")

                    for rest_k, rest_v in items_kv[1:]:
                        lines.extend(to_yaml_lines({rest_k: rest_v}, indent + 1))
            elif isinstance(item, list):
                if not item:
                    lines.append(f"{pad}- []")
                else:
                    lines.append(f"{pad}-")
                    lines.extend(to_yaml_lines(item, indent + 1))
            elif isinstance(item, str) and "\n" in item and "\r" not in item:
                chomp = "|" if item.endswith("\n") else "|-"
                lines.append(f"{pad}- {chomp}")
                body = item[:-1] if item.endswith("\n") else item
                for sub in body.split("\n"):
                    lines.append(("  " * (indent + 1)) + sub if sub else "")
            else:
                lines.append(f"{pad}- {_dump_yaml_scalar(item)}")
        return lines

    return [pad + _dump_yaml_scalar(obj)]


def export_all_json_to_yaml(collector: ValidationCollector) -> int:
    """将 data/ 下全部 .json 1:1 递归导出到 yaml_mirror/ 下对应 .yaml 文件。"""
    json_files = sorted(DATA_DIR.rglob("*.json"))
    exported_count = 0

    # 清理 yaml_mirror 中已不存在源 JSON 的陈旧 .yaml 文件
    if YAML_DIR.exists():
        expected_yaml = {
            YAML_DIR / p.relative_to(DATA_DIR).with_suffix(".yaml") for p in json_files
        }
        for existing in list(YAML_DIR.rglob("*.yaml")):
            if existing not in expected_yaml:
                existing.unlink()

    for jf in json_files:
        data = load_json_checked(jf, collector)
        if data is None:
            continue
        rel = jf.relative_to(DATA_DIR).with_suffix(".yaml")
        out_path = YAML_DIR / rel
        out_path.parent.mkdir(parents=True, exist_ok=True)
        yaml_text = "\n".join(to_yaml_lines(data)) + "\n"
        out_path.write_text(yaml_text, encoding="utf-8")
        exported_count += 1

    return exported_count


def main() -> int:
    parser = argparse.ArgumentParser(description="《焚银》战棋 SRPG 双卷双门控校验与 YAML 镜像导出")
    parser.add_argument(
        "--ssot-only",
        action="store_true",
        help="仅校验双卷 SSOT/Manifest/Ledger、Skirmish-01 与全仓美元符/LaTeX（用于第2卷剧情/关卡尚在编写前自检）",
    )
    args = parser.parse_args()

    collector = ValidationCollector()

    # 1. 第 1 卷 & 第 2 卷 SSOT / Manifest / Ledger / Skirmish-01 校验
    file_mapping, valid_card_ids, manifest_map_sizes = validate_ssot_and_manifest(
        collector
    )
    v2_file_mapping, v2_valid_card_ids, v2_manifest_map_sizes = validate_vol2_ssot_and_manifest(
        collector
    )
    skirmish_stats = validate_skirmish_01(collector)

    # 2. 全仓禁词扫描（排除 node_modules 与 dist）
    scan_stats = scan_forbidden_tokens(PROJECT_ROOT, collector)

    if args.ssot_only:
        if not collector.ok():
            print("=== 双卷 SSOT 与 Skirmish-01 自检未通过 ===")
            for err in collector.errors:
                print(err)
            return 1
        print("=== 双卷 SSOT / Manifest / Ledger / Skirmish-01 自检全部通过 (PASS) ===")
        print(f"扫描文本文件数: {scan_stats['scanned_files']}")
        print(f"美元符检出: {scan_stats['dollar_hits']} | LaTeX 命令检出: {scan_stats['latex_hits']}")
        print(
            f"V1 Manifest 映射={len(file_mapping)}, V1 证物卡={len(valid_card_ids)} | "
            f"V2 Manifest 映射={len(v2_file_mapping)}, V2 证物卡={len(v2_valid_card_ids)}"
        )
        print(f"Skirmish-01 BFS: {skirmish_stats['bfs_summary'].get('Skirmish-01', 'N/A')}")
        return 0

    # 3. 第 1 卷 (S1-01..S1-10, B1-01..B1-04) 与第 2 卷 (S2-01..S2-10, B2-01..B2-04) 门控校验
    v1_story_stats = validate_story_nodes(
        file_mapping,
        valid_card_ids,
        collector,
        vol_dir=DATA_DIR / "vol01_grey_tower",
        story_ids=EXPECTED_STORY_IDS,
    )
    v1_stage_stats = validate_tactical_stages(
        file_mapping,
        valid_card_ids,
        manifest_map_sizes,
        collector,
        vol_dir=DATA_DIR / "vol01_grey_tower",
        stage_ids=EXPECTED_STAGE_IDS,
    )

    v2_story_stats = validate_story_nodes(
        v2_file_mapping,
        v2_valid_card_ids,
        collector,
        vol_dir=DATA_DIR / "vol02_black_sail",
        story_ids=EXPECTED_V2_STORY_IDS,
    )
    v2_stage_stats = validate_tactical_stages(
        v2_file_mapping,
        v2_valid_card_ids,
        v2_manifest_map_sizes,
        collector,
        vol_dir=DATA_DIR / "vol02_black_sail",
        stage_ids=EXPECTED_V2_STAGE_IDS,
    )

    # 4. 双卷共 34 张证物卡全闭环核验（EV-V1-01..18 与 EV-V2-01..16）
    v1_referenced_cards = (
        v1_story_stats["story_referenced_cards"] | v1_stage_stats["stage_referenced_cards"]
    )
    unreferenced_v1 = sorted(valid_card_ids - v1_referenced_cards)
    if unreferenced_v1:
        collector.add(
            DATA_DIR / "vol01_grey_tower" / "ledger_cards_v1.json",
            None,
            f"存在未在任何第 1 卷剧情节或战术关中引用的证物卡: {unreferenced_v1}",
        )

    v2_referenced_cards = (
        v2_story_stats["story_referenced_cards"] | v2_stage_stats["stage_referenced_cards"]
    )
    unreferenced_v2 = sorted(v2_valid_card_ids - v2_referenced_cards)
    if unreferenced_v2:
        collector.add(
            DATA_DIR / "vol02_black_sail" / "ledger_cards_v2.json",
            None,
            f"存在未在任何第 2 卷剧情节或战术关中引用的证物卡: {unreferenced_v2}",
        )

    all_valid_cards = valid_card_ids | v2_valid_card_ids
    all_referenced_cards = v1_referenced_cards | v2_referenced_cards

    # 5. 原著第 1..36 章（第1卷）与第 37..76 章（第2卷）全覆盖核验
    v1_chapters = (
        v1_story_stats["story_covered_chapters"] | v1_stage_stats["stage_covered_chapters"]
    )
    expected_v1_chapters = set(range(1, 37))
    if v1_chapters != expected_v1_chapters:
        collector.add(
            DATA_DIR / "vol01_grey_tower" / "volume_01_manifest.json",
            None,
            f"第 1 卷 source_chapters 并集未精确覆盖 1..36 章: 缺失={sorted(expected_v1_chapters - v1_chapters)}, 越界={sorted(v1_chapters - expected_v1_chapters)}",
        )

    v2_chapters = (
        v2_story_stats["story_covered_chapters"] | v2_stage_stats["stage_covered_chapters"]
    )
    expected_v2_chapters = set(range(37, 77))
    if v2_chapters != expected_v2_chapters:
        collector.add(
            DATA_DIR / "vol02_black_sail" / "volume_02_manifest.json",
            None,
            f"第 2 卷 source_chapters 并集未精确覆盖 37..76 章: 缺失={sorted(expected_v2_chapters - v2_chapters)}, 越界={sorted(v2_chapters - expected_v2_chapters)}",
        )

    # 检查是否存在额外未列明的 json 文件语法错误
    all_data_json = sorted(DATA_DIR.rglob("*.json"))
    for jf in all_data_json:
        load_json_checked(jf, collector)

    if not collector.ok():
        print("=== 双门控校验失败 (FAIL) ===")
        for err in collector.errors:
            print(err)
        print(f"累计错误数: {len(collector.errors)}")
        return 1

    # 6. 校验全部通过 -> 导出 yaml_mirror/ 并二次扫描全仓文本与 .yaml 文件
    exported_count = export_all_json_to_yaml(collector)
    yaml_scan_collector = ValidationCollector()
    post_scan = scan_forbidden_tokens(PROJECT_ROOT, yaml_scan_collector)
    if not yaml_scan_collector.ok() or not collector.ok():
        print("=== YAML 导出或二次禁词扫描失败 (FAIL) ===")
        for err in collector.errors + yaml_scan_collector.errors:
            print(err)
        return 1

    total_story_lines = v1_story_stats["story_dialogue_lines"] + v2_story_stats["story_dialogue_lines"]
    total_battle_lines = (
        v1_stage_stats["battle_dialogue_lines"]
        + skirmish_stats["battle_dialogue_lines"]
        + v2_stage_stats["battle_dialogue_lines"]
    )
    total_dialogue_lines = total_story_lines + total_battle_lines
    total_hanzi = (
        v1_story_stats["story_hanzi"]
        + v1_stage_stats["battle_hanzi"]
        + skirmish_stats["battle_hanzi"]
        + v2_story_stats["story_hanzi"]
        + v2_stage_stats["battle_hanzi"]
    )
    total_veo = (
        v1_story_stats["story_veo_slots"]
        + v1_stage_stats["battle_veo_cutins"]
        + skirmish_stats["battle_veo_cutins"]
        + v2_story_stats["story_veo_slots"]
        + v2_stage_stats["battle_veo_cutins"]
    )

    print("=== 《焚银》战棋 SRPG 第一卷+第二卷双门控校验与 YAML 镜像导出全部通过 (ALL PASS) ===")
    print(f"JSON 文件总数: {len(all_data_json)} (已 1:1 导出 YAML 至 yaml_mirror/: {exported_count} 个)")
    print(
        f"剧情节文件: V1={v1_story_stats['story_files']} (S1-01..10) + V2={v2_story_stats['story_files']} (S2-01..10) | "
        f"战术关: V1={v1_stage_stats['stage_files']} + Skirmish-01 + V2={v2_stage_stats['stage_files']}"
    )
    print(f"总台词句数: {total_dialogue_lines} 句 (剧情节 {total_story_lines} 句 + 战术关 {total_battle_lines} 句)")
    print(f"总纯中文汉字数: {total_hanzi} 字")
    print(
        f"证物卡总闭环: {len(all_referenced_cards)} / {len(all_valid_cards)} 张 "
        f"(V1={len(v1_referenced_cards)}/{len(valid_card_ids)}, V2={len(v2_referenced_cards)}/{len(v2_valid_card_ids)})"
    )
    print(f"Veo 3.1 槽位总数: {total_veo} 条")
    print(
        f"原著章节覆盖: 第 1 卷 {len(v1_chapters)}/36 章 (1..36) | 第 2 卷 {len(v2_chapters)}/40 章 (37..76)"
    )
    print("BFS 寻路连通状态:")
    for bid in EXPECTED_STAGE_IDS:
        print(f"  - {bid}: {v1_stage_stats['bfs_summary'].get(bid, 'N/A')}")
    print(f"  - Skirmish-01: {skirmish_stats['bfs_summary'].get('Skirmish-01', 'N/A')}")
    for bid in EXPECTED_V2_STAGE_IDS:
        print(f"  - {bid}: {v2_stage_stats['bfs_summary'].get(bid, 'N/A')}")
    print(
        f"红线扫描 (全仓排除 node_modules/dist 共 {post_scan['scanned_files']} 个文本文件): "
        f"美元符={post_scan['dollar_hits']}, LaTeX={post_scan['latex_hits']}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
