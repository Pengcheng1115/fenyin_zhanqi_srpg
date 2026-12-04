#!/usr/bin/env python3
"""《焚银》战棋地图静态可通行性与节奏检查脚本。

检查项目：
1. 棋盘尺寸、行列对齐与图例完整性；
2. 全部友军与敌军出生点是否越界、是否落在不可通行格上、是否互相重叠；
3. 基于地形 move_cost 的 Dijkstra 连通性校验：
   - 所有我方单位是否可达至少一个撤离/出口格（若关卡设有出口）；
   - 是否存在第 1 回合即可偷鸡撤离的出口捷径；
   - 全部我方单位与敌方单位之间是否存在连通路径（无孤岛死格）；
4. 接敌回合计算（我方单向接敌回合 + 双方相向接敌回合），确保无拖沓走图。

用法示例：
    python tools/check_tactical_map.py --stage B1-01
    python tools/check_tactical_map.py --file data/vol01_grey_tower/tactical_stages/B1-01_training_ground.json
    python tools/check_tactical_map.py --all
"""

from __future__ import annotations

import argparse
import heapq
import json
import math
import pathlib
import sys
from typing import Any, Dict, List, Optional, Set, Tuple


ROOT_DIR = pathlib.Path(__file__).resolve().parent.parent
DATA_DIR = ROOT_DIR / "data"

DEFAULT_IMPASSABLE = {"#", "W", "P", "X"}
DEFAULT_EXIT_CHARS = {"E"}
INF = 10**9


def find_stage_files(stage_id: Optional[str], file_path: Optional[str], check_all: bool) -> List[pathlib.Path]:
    if file_path:
        p = pathlib.Path(file_path)
        if not p.is_absolute():
            p = ROOT_DIR / p
        return [p]
    candidates = sorted(DATA_DIR.glob("vol*/tactical_stages/*.json"))
    if check_all:
        return candidates
    if stage_id:
        want = stage_id.strip().lower()
        matched: List[pathlib.Path] = []
        for c in candidates:
            try:
                obj = json.loads(c.read_text(encoding="utf-8"))
            except Exception:
                continue
            sid = str(obj.get("stage_id", obj.get("node_id", ""))).strip().lower()
            if sid == want or c.stem.lower().startswith(want):
                matched.append(c)
        return matched
    return []


def parse_legend(map_spec: Dict[str, Any]) -> Dict[str, Dict[str, Any]]:
    raw = map_spec.get("legend") or map_spec.get("terrain_legend") or {}
    out: Dict[str, Dict[str, Any]] = {}
    for ch, meta in raw.items():
        if isinstance(meta, dict):
            passable = bool(meta.get("passable", ch not in DEFAULT_IMPASSABLE))
            move_cost = int(meta.get("move_cost", 1))
            if move_cost >= 99 or not passable:
                passable = False
            out[ch] = {
                "passable": passable,
                "move_cost": max(1, move_cost),
                "name": str(meta.get("name", meta.get("terrain", ch))),
                "is_exit": bool(meta.get("is_exit", ch in DEFAULT_EXIT_CHARS)),
            }
        else:
            out[ch] = {
                "passable": ch not in DEFAULT_IMPASSABLE,
                "move_cost": 2 if ch == "~" else 1,
                "name": str(meta),
                "is_exit": ch in DEFAULT_EXIT_CHARS,
            }
    return out


def extract_exit_tiles(
    grid: List[str],
    legend: Dict[str, Dict[str, Any]],
    map_spec: Dict[str, Any],
) -> List[Tuple[int, int]]:
    exits: Set[Tuple[int, int]] = set()
    h = len(grid)
    w = len(grid[0]) if h > 0 else 0
    for y, row in enumerate(grid):
        for x, ch in enumerate(row):
            if legend.get(ch, {}).get("is_exit", False) or ch in DEFAULT_EXIT_CHARS:
                exits.add((x, y))

    exit_keywords = ("exit", "extract", "retreat", "evac", "gate", "出口", "撤离", "突围", "铁闸", "逃生")
    for z in map_spec.get("special_zones", []):
        if not isinstance(z, dict):
            continue
        blob = " ".join(
            str(z.get(k, "")).lower()
            for k in ("zone_id", "type", "role", "name", "label", "effect")
        )
        if not any(kw in blob for kw in exit_keywords):
            continue
        coords = []
        if "coord" in z and isinstance(z["coord"], list) and len(z["coord"]) == 2:
            coords.append(z["coord"])
        for c in z.get("coords", z.get("tiles", [])):
            if isinstance(c, list) and len(c) == 2:
                coords.append(c)
        if "rect" in z and isinstance(z["rect"], list) and len(z["rect"]) == 4:
            rx, ry, rw, rh = z["rect"]
            for yy in range(ry, ry + rh):
                for xx in range(rx, rx + rw):
                    coords.append([xx, yy])
        for c in coords:
            cx, cy = int(c[0]), int(c[1])
            if 0 <= cx < w and 0 <= cy < h:
                ch = grid[cy][cx]
                if legend.get(ch, {}).get("passable", False):
                    exits.add((cx, cy))
    return sorted(exits)


def dijkstra_grid(
    grid: List[str],
    legend: Dict[str, Dict[str, Any]],
    start: Tuple[int, int],
) -> List[List[int]]:
    h = len(grid)
    w = len(grid[0])
    dist = [[INF] * w for _ in range(h)]
    sx, sy = start
    if not (0 <= sx < w and 0 <= sy < h):
        return dist
    if not legend.get(grid[sy][sx], {}).get("passable", False):
        return dist
    dist[sy][sx] = 0
    pq: List[Tuple[int, int, int]] = [(0, sx, sy)]
    while pq:
        d, x, y = heapq.heappop(pq)
        if d != dist[y][x]:
            continue
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if not (0 <= nx < w and 0 <= ny < h):
                continue
            info = legend.get(grid[ny][nx], {})
            if not info.get("passable", False):
                continue
            nd = d + int(info.get("move_cost", 1))
            if nd < dist[ny][nx]:
                dist[ny][nx] = nd
                heapq.heappush(pq, (nd, nx, ny))
    return dist


def unit_range_bounds(unit: Dict[str, Any]) -> Tuple[int, int]:
    rmin = int(unit.get("range_min", 0))
    rmax = int(unit.get("range_max", 0))
    stats = unit.get("stats", {})
    if rmax == 0 and isinstance(stats, dict) and stats.get("rng", 0):
        rmax = max(rmax, int(stats.get("rng", 1)))
    if rmax > 0:
        return max(1, rmin), rmax
    best_min = 99
    best_max = 1
    for sk in unit.get("skills", []):
        if not isinstance(sk, dict):
            continue
        if sk.get("target_type", "enemy") != "enemy":
            continue
        rng_val = sk.get("range", None)
        if isinstance(rng_val, list) and len(rng_val) == 2:
            smin, smax = int(rng_val[0]), int(rng_val[1])
        elif isinstance(rng_val, (int, float)):
            smin, smax = 1, int(rng_val)
        else:
            smin = int(sk.get("range_min", 1))
            smax = int(sk.get("range_max", 1))
        best_min = min(best_min, smin)
        best_max = max(best_max, smax)
    return (1 if best_min > best_max else best_min), max(1, best_max)


def get_unit_pos(u: Dict[str, Any]) -> Optional[Tuple[int, int]]:
    sp = u.get("spawn") or u.get("pos") or u.get("position")
    if isinstance(sp, list) and len(sp) == 2:
        return int(sp[0]), int(sp[1])
    if isinstance(sp, dict) and "x" in sp and "y" in sp:
        return int(sp["x"]), int(sp["y"])
    if "x" in u and "y" in u:
        return int(u["x"]), int(u["y"])
    return None


def analyze_stage(path: pathlib.Path) -> Tuple[bool, List[str], List[str], Dict[str, Any]]:
    errors: List[str] = []
    warnings: List[str] = []
    obj = json.loads(path.read_text(encoding="utf-8"))
    stage_id = str(obj.get("stage_id", obj.get("node_id", path.stem)))
    map_spec = obj.get("map_spec", {})
    grid: List[str] = map_spec.get("ascii_rows") or map_spec.get("grid") or []
    if not grid:
        return False, [f"{stage_id}: missing map_spec.ascii_rows / map_spec.grid"], [], {}

    h = len(grid)
    w = len(grid[0])
    for r_idx, row in enumerate(grid):
        if len(row) != w:
            errors.append(f"{stage_id}: row {r_idx} width {len(row)} != {w}")

    dims = map_spec.get("dimensions") or map_spec.get("grid_size")
    if isinstance(dims, list) and len(dims) == 2:
        if [w, h] != [int(dims[0]), int(dims[1])]:
            errors.append(f"{stage_id}: grid is {w}x{h}, declared dimensions={dims}")
    elif "width" in map_spec and "height" in map_spec:
        dw, dh = int(map_spec["width"]), int(map_spec["height"])
        if [w, h] != [dw, dh]:
            errors.append(f"{stage_id}: grid is {w}x{h}, declared {dw}x{dh}")

    legend = parse_legend(map_spec)
    for y, row in enumerate(grid):
        for x, ch in enumerate(row):
            if ch not in legend:
                errors.append(f"{stage_id}: undefined terrain char '{ch}' at ({x},{y})")

    units_block = obj.get("units", {})
    allies: List[Dict[str, Any]] = (
        obj.get("units_player")
        or units_block.get("allies")
        or obj.get("player_units")
        or []
    )
    enemies: List[Dict[str, Any]] = (
        obj.get("units_enemy")
        or units_block.get("enemies")
        or obj.get("enemy_units")
        or []
    )
    if not allies:
        errors.append(f"{stage_id}: no allied units deployed")
    if not enemies:
        errors.append(f"{stage_id}: no enemy units deployed")

    occupied: Dict[Tuple[int, int], str] = {}
    for side_label, group in (("ally", allies), ("enemy", enemies)):
        for u in group:
            uid = str(u.get("char_id", u.get("unit_id", u.get("id", "unknown"))))
            pos = get_unit_pos(u)
            if pos is None:
                errors.append(f"{stage_id}: {side_label} {uid} missing spawn coordinates")
                continue
            ux, uy = pos
            if not (0 <= ux < w and 0 <= uy < h):
                errors.append(f"{stage_id}: {side_label} {uid} spawn ({ux},{uy}) out of {w}x{h} bounds")
                continue
            tile_ch = grid[uy][ux]
            if not legend.get(tile_ch, {}).get("passable", False):
                errors.append(f"{stage_id}: {side_label} {uid} spawn ({ux},{uy}) on impassable '{tile_ch}'")
            if pos in occupied:
                errors.append(f"{stage_id}: {side_label} {uid} overlaps {occupied[pos]} at ({ux},{uy})")
            else:
                occupied[pos] = f"{side_label}:{uid}"

    exits = extract_exit_tiles(grid, legend, map_spec)
    win_text = json.dumps(obj.get("win_conditions", obj.get("victory_conditions", [])), ensure_ascii=False).lower()
    escape_win = any(k in win_text for k in ("exit", "evac", "escape", "撤离", "逃生", "抵近", "登船"))

    ally_dists: Dict[str, List[List[int]]] = {}
    exit_turns_list: List[Tuple[str, int, int]] = []
    for u in allies:
        uid = str(u.get("char_id", u.get("unit_id", u.get("id", "ally"))))
        pos = get_unit_pos(u)
        if not pos:
            continue
        dmat = dijkstra_grid(grid, legend, pos)
        ally_dists[uid] = dmat
        mov = max(1, int(u.get("stats", u).get("mov", u.get("mov", 4))))
        if exits:
            best_exit_cost = min(dmat[ey][ex] for ex, ey in exits)
            if best_exit_cost >= INF:
                errors.append(f"{stage_id}: ally {uid} at {pos} CANNOT reach any exit tile {exits}")
            else:
                eturns = 1 if best_exit_cost == 0 else int(math.ceil(best_exit_cost / float(mov)))
                exit_turns_list.append((uid, best_exit_cost, eturns))
                if escape_win and eturns <= 1:
                    errors.append(f"{stage_id}: Turn-1 escape cheese detected for {uid} (cost={best_exit_cost}, mov={mov})")

    enemy_dists: Dict[str, List[List[int]]] = {}
    for e in enemies:
        eid = str(e.get("char_id", e.get("unit_id", e.get("id", "enemy"))))
        epos = get_unit_pos(e)
        if epos:
            enemy_dists[eid] = dijkstra_grid(grid, legend, epos)

    solo_contact_turns: List[Tuple[str, int, str, int]] = []
    mutual_contact_turns: List[int] = []
    unreachable_pairs: List[str] = []

    for u in allies:
        uid = str(u.get("char_id", u.get("unit_id", u.get("id", "ally"))))
        if uid not in ally_dists:
            continue
        dmat = ally_dists[uid]
        mov_a = max(1, int(u.get("stats", u).get("mov", u.get("mov", 4))))
        rmin_a, rmax_a = unit_range_bounds(u)

        best_cost_to_strike = INF
        best_target = ""
        for e in enemies:
            eid = str(e.get("char_id", e.get("unit_id", e.get("id", "enemy"))))
            epos = get_unit_pos(e)
            if not epos:
                continue
            ex, ey = epos
            reached_e = False
            for ty in range(max(0, ey - rmax_a), min(h, ey + rmax_a + 1)):
                for tx in range(max(0, ex - rmax_a), min(w, ex + rmax_a + 1)):
                    md = abs(tx - ex) + abs(ty - ey)
                    if md < rmin_a or md > rmax_a:
                        continue
                    if not legend.get(grid[ty][tx], {}).get("passable", False):
                        continue
                    c = dmat[ty][tx]
                    if c < INF:
                        reached_e = True
                        if c < best_cost_to_strike:
                            best_cost_to_strike = c
                            best_target = eid
            if not reached_e:
                unreachable_pairs.append(f"{uid}->{eid}")

            edmat = enemy_dists.get(eid)
            if edmat is not None:
                mov_e = max(1, int(e.get("stats", e).get("mov", e.get("mov", 4))))
                upos = get_unit_pos(u)
                if upos:
                    ux, uy = upos
                    c_between = edmat[uy][ux]
                    if c_between < INF:
                        gap = max(0, c_between - rmax_a)
                        mturns = 1 if gap == 0 else int(math.ceil(gap / float(mov_a + mov_e)))
                        mutual_contact_turns.append(mturns)

        if best_cost_to_strike < INF:
            sturns = 1 if best_cost_to_strike == 0 else int(math.ceil(best_cost_to_strike / float(mov_a)))
            solo_contact_turns.append((uid, best_cost_to_strike, best_target, sturns))

    if unreachable_pairs:
        errors.append(f"{stage_id}: unreachable unit pairs: {', '.join(unreachable_pairs[:6])}")

    min_solo = min((x[3] for x in solo_contact_turns), default=99)
    min_mutual = min(mutual_contact_turns, default=99)
    if min_mutual > 3:
        errors.append(f"{stage_id}: mutual contact too slow (min_mutual_turns={min_mutual})")
    elif min_solo > 2:
        warnings.append(f"{stage_id}: player solo contact takes {min_solo} turns (mutual={min_mutual})")

    summary = {
        "stage_id": stage_id,
        "grid": f"{w}x{h}",
        "allies": len(allies),
        "enemies": len(enemies),
        "exits": exits,
        "exit_reach": exit_turns_list,
        "min_solo_contact_turns": min_solo,
        "min_mutual_contact_turns": min_mutual,
        "fastest_allies": sorted(solo_contact_turns, key=lambda t: (t[3], t[1]))[:4],
    }
    return len(errors) == 0, errors, warnings, summary


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="《焚银》战棋地图检查工具")
    parser.add_argument("--stage", help="关卡 ID，如 B1-01")
    parser.add_argument("--file", help="指定关卡 JSON 文件路径")
    parser.add_argument("--all", action="store_true", help="校验全部战棋关卡 JSON")
    args = parser.parse_args(argv)

    files = find_stage_files(args.stage, args.file, args.all)
    if not files:
        print("[ERROR] 未找到匹配的战棋关卡文件（请使用 --stage B1-01 / --file / --all）", file=sys.stderr)
        return 1

    all_ok = True
    for p in files:
        ok, errs, warns, info = analyze_stage(p)
        sid = info.get("stage_id", p.stem)
        if ok:
            ex_txt = f"exits={len(info.get('exits', []))}"
            if info.get("exit_reach"):
                costs = [c for _, c, _ in info["exit_reach"]]
                ex_txt += f" (cost={min(costs)}..{max(costs)})"
            fast = ", ".join(f"{u}->{t}(cost={c},T{trn})" for u, c, t, trn in info.get("fastest_allies", []))
            print(
                f"[PASS] {sid:12s} grid={info.get('grid')} units={info.get('allies')}v{info.get('enemies')} "
                f"{ex_txt} contact=mutual_T{info.get('min_mutual_contact_turns')}/solo_T{info.get('min_solo_contact_turns')} "
                f"[{fast}]"
            )
            for w in warns:
                print(f"  [WARN] {w}")
        else:
            all_ok = False
            print(f"[FAIL] {sid} ({p.name}):")
            for e in errs:
                print(f"  - {e}")
            for w in warns:
                print(f"  - [WARN] {w}")

    return 0 if all_ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
