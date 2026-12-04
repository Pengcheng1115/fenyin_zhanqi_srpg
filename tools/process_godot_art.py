#!/usr/bin/env python3
"""《焚银》Godot 4.7.2 角色立绘精抠与棋子生成管线（纯 PIL + numpy 实现）。

功能说明：
1. 纯 PIL + numpy 实现 #8A8A8A 中性灰四边漫延去背、封闭纯灰孔洞清理、
   孤立噪点剔除与 2px 轮廓去灰边反混（decontamination）。
2. 自动产出三类规范化透明 RGBA 资产：
   - fullbody/<id>.png：裁剪透明边距后等比缩放到高度 720px。
   - portraits/<id>_neutral.png：256x256 头肩重心顶对齐居中特写（留足顶部呼吸边距，不裁头顶）。
   - units/<id>_token.png：256x256 战棋圆形头像金属徽章棋子（4x 超采样绘制柔阴影、阵营色金属外圈、冷银内边斜角与暗铁底盘，头肩肖像裁入内圆框不裁头顶）。

用法示例：
    python tools/process_godot_art.py --batch-dir godot/assets/raw/chars --out-root godot/assets
    python tools/process_godot_art.py path/to/roland.png --id roland_wynne --faction player --out-root godot/assets
"""

from __future__ import annotations

import argparse
from collections import deque
import os
import sys
from typing import Dict, Iterable, List, Optional, Tuple

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


BG_DEFAULT = (0x8A, 0x8A, 0x8A)

CHAR_FACTION_MAP: Dict[str, str] = {
    "roland_wynne": "player",
    "calvin_claudius": "player",
    "toby_watt": "player",
    "arthur_leonhardt": "neutral",
    "old_balder": "neutral",
    "xiao_niqiu": "neutral",
    "julian_mohr": "enemy",
    "cole": "enemy",
    "vincent": "enemy",
}

REQUIRED_CHAR_IDS: Tuple[str, ...] = tuple(CHAR_FACTION_MAP.keys())

FACTION_PALETTES: Dict[str, Dict[str, Tuple[int, int, int]]] = {
    "player": {
        "ring": (0x3B, 0x6E, 0x8C),
        "highlight": (0x7A, 0xB2, 0xD2),
        "shadow": (0x20, 0x3F, 0x52),
    },
    "enemy": {
        "ring": (0xA6, 0x34, 0x29),
        "highlight": (0xDA, 0x65, 0x59),
        "shadow": (0x5E, 0x1A, 0x13),
    },
    "neutral": {
        "ring": (0xB5, 0x89, 0x3A),
        "highlight": (0xE5, 0xBE, 0x72),
        "shadow": (0x6B, 0x4E, 0x1C),
    },
}

OUTLINE_CHARCOAL = (22, 21, 20)


def _dist(c: Tuple[int, int, int], bg: Tuple[int, int, int]) -> float:
    return float(
        ((c[0] - bg[0]) ** 2 + (c[1] - bg[1]) ** 2 + (c[2] - bg[2]) ** 2) ** 0.5
    )


def _is_neutral_grey(c: Tuple[int, int, int]) -> bool:
    r, g, b = int(c[0]), int(c[1]), int(c[2])
    hi = max(r, g, b)
    lo = min(r, g, b)
    return 55 <= lo and hi <= 218 and (hi - lo) <= 22


def _sample_border_keys(arr_rgb: np.ndarray, tol: float) -> List[Tuple[int, int, int]]:
    """沿画幅四边密集采样中性灰像素，生成稳健的背景色基准列表。"""
    h, w, _ = arr_rgb.shape
    pts: List[Tuple[int, int, int]] = []
    step_x = max(1, w // 32)
    step_y = max(1, h // 32)
    for x in range(0, w, step_x):
        pts.append(tuple(int(v) for v in arr_rgb[0, x]))
        pts.append(tuple(int(v) for v in arr_rgb[h - 1, x]))
    for y in range(0, h, step_y):
        pts.append(tuple(int(v) for v in arr_rgb[y, 0]))
        pts.append(tuple(int(v) for v in arr_rgb[y, w - 1]))

    corners = [
        tuple(int(v) for v in arr_rgb[0, 0]),
        tuple(int(v) for v in arr_rgb[0, w - 1]),
        tuple(int(v) for v in arr_rgb[h - 1, 0]),
        tuple(int(v) for v in arr_rgb[h - 1, w - 1]),
    ]
    pts.extend(corners)

    gray_pts = [c for c in pts if _is_neutral_grey(c)]
    keys: List[Tuple[int, int, int]] = []

    if len(gray_pts) >= 8:
        arr_g = np.array(gray_pts, dtype=np.float32)
        for q in (25, 50, 75):
            cand = tuple(int(round(float(np.percentile(arr_g[:, k], q)))) for k in range(3))
            if all(_dist(cand, ex) > 3.0 for ex in keys):
                keys.append(cand)
        return keys

    if all(_is_neutral_grey(c) for c in corners):
        avg = tuple(sum(c[k] for c in corners) // 4 for k in range(3))
        spread = max(_dist(c, avg) for c in corners)
        if spread <= max(tol, 26.0) and all(_dist(avg, ex) > 3.0 for ex in keys):
            keys.append(avg)

    if not keys:
        keys.append(BG_DEFAULT)

    return keys


def _remove_small_foreground_islands(seen: np.ndarray, alpha: np.ndarray, min_area: int = 64) -> None:
    """剔除人物主体以外的极小孤立悬浮碎点噪点。"""
    h, w = seen.shape
    fg = (seen == 0) & (alpha >= 16)
    visited = np.zeros((h, w), dtype=np.uint8)
    comps: List[List[Tuple[int, int]]] = []
    ys, xs = np.where(fg)
    for sy, sx in zip(ys.tolist(), xs.tolist()):
        if visited[sy, sx]:
            continue
        comp: List[Tuple[int, int]] = []
        q = deque([(sx, sy)])
        visited[sy, sx] = 1
        while q:
            cx, cy = q.popleft()
            comp.append((cx, cy))
            for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                if 0 <= nx < w and 0 <= ny < h and not visited[ny, nx] and fg[ny, nx]:
                    visited[ny, nx] = 1
                    q.append((nx, ny))
        comps.append(comp)

    if not comps:
        return
    max_len = max(len(c) for c in comps)
    if max_len < 2000:
        return
    for comp in comps:
        if len(comp) < min_area:
            for cx, cy in comp:
                seen[cy, cx] = 1


def remove_bg_neutral_grey(
    im: Image.Image,
    tol: float = 24.0,
    clean_holes: bool = True,
) -> Image.Image:
    """纯 PIL + numpy 四边漫延抠图 + 封闭纯灰洞清理 + 2px 轮廓去灰边反混。"""
    rgba = im.convert("RGBA")
    w, h = rgba.size
    arr = np.array(rgba, dtype=np.uint8)
    alpha = arr[:, :, 3]

    # 若源图自身四周已有明显透明通道，直接复用并清理孤立噪点
    border_alpha_min = min(
        int(alpha[0, 0]),
        int(alpha[0, w - 1]),
        int(alpha[h - 1, 0]),
        int(alpha[h - 1, w - 1]),
    )
    if border_alpha_min < 16 and int(alpha.min()) < 16:
        out = arr.copy()
        out[out[:, :, 3] < 8] = [0, 0, 0, 0]
        return Image.fromarray(out, mode="RGBA")

    rgb = arr[:, :, :3].astype(np.float32)
    keys = _sample_border_keys(arr[:, :, :3], tol)
    tol = float(tol)

    min_dist = np.full((h, w), 1e9, dtype=np.float32)
    for key in keys:
        k_arr = np.array(key, dtype=np.float32)
        d = np.sqrt(np.sum((rgb - k_arr) ** 2, axis=2))
        min_dist = np.minimum(min_dist, d)

    chroma = np.max(arr[:, :, :3], axis=2).astype(np.int16) - np.min(
        arr[:, :, :3], axis=2
    ).astype(np.int16)

    is_bg_mask = (alpha < 16) | ((min_dist <= tol) & (chroma <= 24))

    seen = np.zeros((h, w), dtype=np.uint8)
    q: deque[Tuple[int, int]] = deque()

    def push(x: int, y: int) -> None:
        if not seen[y, x] and is_bg_mask[y, x]:
            seen[y, x] = 1
            q.append((x, y))

    for x in range(w):
        push(x, 0)
        if h > 1:
            push(x, h - 1)
    for y in range(h):
        push(0, y)
        if w > 1:
            push(w - 1, y)

    while q:
        x, y = q.popleft()
        if x > 0:
            push(x - 1, y)
        if x + 1 < w:
            push(x + 1, y)
        if y > 0:
            push(x, y - 1)
        if y + 1 < h:
            push(x, y + 1)

    if clean_holes and np.any(seen == 1):
        bg_samples = rgb[seen == 1]
        bg_med = np.median(bg_samples, axis=0).astype(np.float32)
        bg_std = float(np.mean(np.std(bg_samples, axis=0)))
        strict_tol = max(5.5, min(7.5, 2.5 * bg_std + 4.8))
        bg_dist = np.sqrt(np.sum((rgb - bg_med) ** 2, axis=2))
        flat_bg = (seen == 0) & (bg_dist <= strict_tol) & (chroma <= 6)
        visited_hole = np.zeros((h, w), dtype=np.uint8)
        ys, xs = np.where(flat_bg)
        for sy, sx in zip(ys.tolist(), xs.tolist()):
            if visited_hole[sy, sx] or seen[sy, sx]:
                continue
            comp: List[Tuple[int, int]] = []
            hq = deque([(sx, sy)])
            visited_hole[sy, sx] = 1
            while hq:
                cx, cy = hq.popleft()
                comp.append((cx, cy))
                for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                    if 0 <= nx < w and 0 <= ny < h and not visited_hole[ny, nx]:
                        if flat_bg[ny, nx]:
                            visited_hole[ny, nx] = 1
                            hq.append((nx, ny))
            min_hole_area = max(120, (w * h) // 9000)
            if min_hole_area <= len(comp) <= (w * h) // 14:
                vals = np.array([rgb[cy, cx] for cx, cy in comp], dtype=np.float32)
                mean_col = vals.mean(axis=0)
                mean_dist = float(np.sqrt(np.sum((mean_col - bg_med) ** 2)))
                if float(np.mean(np.std(vals, axis=0))) < 2.0 and mean_dist <= 4.5:
                    for cx, cy in comp:
                        seen[cy, cx] = 1

    _remove_small_foreground_islands(seen, alpha, min_area=64)

    out = arr.copy()
    out[seen == 1] = [0, 0, 0, 0]

    # 轮廓 2px 去灰边反混（decontamination）
    feather = max(16.0, tol * 0.90)
    near = np.full((h, w), 255, dtype=np.uint8)
    near[seen == 1] = 0
    dq: deque[Tuple[int, int]] = deque(zip(*np.where(seen == 1)))
    while dq:
        cy, cx = dq.popleft()
        d_cur = int(near[cy, cx])
        if d_cur >= 2:
            continue
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h and near[ny, nx] == 255:
                near[ny, nx] = d_cur + 1
                dq.append((ny, nx))

    edge_ys, edge_xs = np.where((near > 0) & (near <= 2) & (out[:, :, 3] > 0))
    for y, x in zip(edge_ys.tolist(), edge_xs.tolist()):
        c = (int(out[y, x, 0]), int(out[y, x, 1]), int(out[y, x, 2]))
        key = min(keys, key=lambda k: _dist(c, k))
        d = _dist(c, key)
        if d < tol + feather:
            af = 0.0 if d <= tol else (d - tol) / feather
            if af <= 0.04:
                out[y, x] = [0, 0, 0, 0]
                continue
            fr = (c[0] - (1.0 - af) * key[0]) / af
            fg = (c[1] - (1.0 - af) * key[1]) / af
            fb = (c[2] - (1.0 - af) * key[2]) / af
            out[y, x, 0] = max(0, min(255, int(round(fr))))
            out[y, x, 1] = max(0, min(255, int(round(fg))))
            out[y, x, 2] = max(0, min(255, int(round(fb))))
            out[y, x, 3] = max(0, min(255, int(round(af * 255))))
        elif near[y, x] == 1 and chroma[y, x] <= 12 and d <= tol + 34.0 and min(c) >= 62 and max(c) <= 190:
            # 对最外圈 1px 暗线与灰底半透明抗锯齿混色像素温和剥离灰雾
            af = min(0.88, max(0.35, (d - tol) / 36.0))
            fr = (c[0] - (1.0 - af) * key[0]) / af
            fg = (c[1] - (1.0 - af) * key[1]) / af
            fb = (c[2] - (1.0 - af) * key[2]) / af
            out[y, x, 0] = max(0, min(255, int(round(fr))))
            out[y, x, 1] = max(0, min(255, int(round(fg))))
            out[y, x, 2] = max(0, min(255, int(round(fb))))
            out[y, x, 3] = max(0, min(255, int(round(af * 255))))

    return Image.fromarray(out, mode="RGBA")


def resize_premult(im: Image.Image, target_size: Tuple[int, int]) -> Image.Image:
    """预乘 Alpha 后 Lanczos 缩放，彻底避免透明边界产生黑边或灰晕。"""
    rgba = im.convert("RGBA")
    resized = rgba.convert("RGBa").resize(target_size, Image.Resampling.LANCZOS).convert("RGBA")
    arr = np.array(resized, dtype=np.uint8)
    arr[arr[:, :, 3] < 6] = [0, 0, 0, 0]
    return Image.fromarray(arr, mode="RGBA")


def trim_alpha(im: Image.Image, alpha_thresh: int = 10) -> Image.Image:
    rgba = im.convert("RGBA")
    alpha = rgba.getchannel("A")
    mask = alpha.point(lambda a: 255 if a > alpha_thresh else 0)
    box = mask.getbbox()
    if box is None:
        return Image.new("RGBA", (1, 1), (0, 0, 0, 0))
    return rgba.crop(box)


def fit_fullbody(im: Image.Image, target_h: int = 720) -> Image.Image:
    """裁去透明留白后等比缩放到高度 720px，输出透明底 RGBA。"""
    trimmed = trim_alpha(im)
    if trimmed.height < 1 or trimmed.width < 1:
        return Image.new("RGBA", (1, target_h), (0, 0, 0, 0))
    nw = max(1, int(round(trimmed.width * (float(target_h) / trimmed.height))))
    return resize_premult(trimmed, (nw, target_h))


def fit_portrait(im: Image.Image, size: int = 256) -> Image.Image:
    """生成 256x256 头肩重心顶对齐居中特写（保留顶部安全边距，不裁头顶）。"""
    trimmed = trim_alpha(im)
    w, h = trimmed.size
    if w < 2 or h < 2:
        return Image.new("RGBA", (size, size), (0, 0, 0, 0))

    arr = np.array(trimmed)
    alpha = arr[:, :, 3] > 36

    # 先从肩胸带 (0.20h .. 0.42h) 锁定身体水平中心，过滤边缘长武器/斗篷
    torso = alpha[int(round(h * 0.20)) : int(round(h * 0.42)), :]
    _, txs = np.where(torso)
    cx_torso = int(round(float(np.median(txs)))) if len(txs) > 0 else w // 2

    half_band = max(48, int(round(w * 0.26)))
    hx0 = max(0, cx_torso - half_band)
    hx1 = min(w, cx_torso + half_band)
    head_zone = alpha[:, hx0:hx1]
    row_w = head_zone.sum(axis=1)

    min_head_span = max(20, int(round(w * 0.07)))
    y_top = 0
    scan_limit = max(1, int(round(h * 0.32)))
    for y in range(scan_limit):
        if y + 4 <= h and all(int(row_w[y + k]) >= min_head_span for k in range(4)):
            y_top = y
            break

    crown_h = max(24, int(round(h * 0.11)))
    crown = head_zone[y_top : min(h, y_top + crown_h), :]
    _, cxs = np.where(crown)
    if len(cxs) > 0:
        cx = hx0 + int(round(float(np.median(cxs))))
        head_w = int(np.percentile(cxs, 96) - np.percentile(cxs, 4))
    else:
        cx = cx_torso
        head_w = int(round(h * 0.11))

    side = int(round(float(np.clip(max(head_w * 2.30, h * 0.28), h * 0.24, h * 0.32))))
    side = max(48, min(side, max(w, h)))

    pad_top = max(8, int(round(side * 0.045)))
    x0 = cx - side // 2
    x1 = x0 + side
    y0 = y_top - pad_top
    y1 = y0 + side

    square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    src_x0 = max(0, x0)
    src_y0 = max(0, y0)
    src_x1 = min(w, x1)
    src_y1 = min(h, y1)
    if src_x1 > src_x0 and src_y1 > src_y0:
        crop = trimmed.crop((src_x0, src_y0, src_x1, src_y1))
        square.paste(crop, (src_x0 - x0, src_y0 - y0), crop)

    return resize_premult(square, (size, size))


def _render_metallic_pedestal(faction: str, width: int = 128, height: int = 160) -> Image.Image:
    """以 4x 超采样程序化绘制精致椭圆金属战棋底座（外环高光细边 + 阵营金属圈 + 暗铁内盘）。"""
    pal = FACTION_PALETTES.get(faction, FACTION_PALETTES["neutral"])
    ss = 4
    sw, sh = width * ss, height * ss
    cx = sw // 2
    cy = 140 * ss
    rx = 36 * ss
    ry = 12 * ss
    bevel_dy = 4 * ss

    # 1. 底部地面投影
    shadow_layer = Image.new("RGBA", (sw, sh), (0, 0, 0, 0))
    sdraw = ImageDraw.Draw(shadow_layer)
    sdraw.ellipse(
        [cx - rx - 3 * ss, cy + bevel_dy - ry + 2 * ss, cx + rx + 3 * ss, cy + bevel_dy + ry + 3 * ss],
        fill=(8, 8, 10, 145),
    )
    shadow_layer = shadow_layer.filter(ImageFilter.GaussianBlur(radius=3 * ss))

    # 2. 底座立面圆柱厚度（暗铁斜边）
    base_layer = Image.new("RGBA", (sw, sh), (0, 0, 0, 0))
    yy, xx = np.mgrid[0:sh, 0:sw]
    dx_n = (xx - cx) / float(rx)

    wall_arr = np.zeros((sh, sw, 4), dtype=np.uint8)
    wall_mask = np.zeros((sh, sw), dtype=bool)
    for dy_step in range(bevel_dy + 1):
        ell = (dx_n ** 2) + (((yy - (cy + dy_step)) / float(ry)) ** 2)
        wall_mask |= ell <= 1.0

    # 水平金属光照梯度：左前略亮，右缘收暗
    horiz_shade = np.clip(0.88 - 0.35 * (dx_n - 0.15) ** 2 + 0.12 * (-dx_n), 0.38, 1.05)
    base_wall_col = pal["shadow"]
    wall_arr[wall_mask, 0] = np.clip(base_wall_col[0] * horiz_shade[wall_mask], 14, 240).astype(np.uint8)
    wall_arr[wall_mask, 1] = np.clip(base_wall_col[1] * horiz_shade[wall_mask], 14, 240).astype(np.uint8)
    wall_arr[wall_mask, 2] = np.clip(base_wall_col[2] * horiz_shade[wall_mask], 16, 240).astype(np.uint8)
    wall_arr[wall_mask, 3] = 255
    wall_img = Image.fromarray(wall_arr, mode="RGBA")
    base_layer = Image.alpha_composite(shadow_layer, wall_img)

    # 底座立面最外圈细炭黑描边
    bdraw = ImageDraw.Draw(base_layer)
    bdraw.ellipse(
        [cx - rx, cy + bevel_dy - ry, cx + rx, cy + bevel_dy + ry],
        outline=(18, 18, 20, 255),
        width=max(2, int(round(1.2 * ss))),
    )

    # 3. 顶面阵营金属外环 + 暗铁内盘
    top_arr = np.zeros((sh, sw, 4), dtype=np.uint8)
    dy_n = (yy - cy) / float(ry)
    r_ell = np.sqrt(dx_n ** 2 + dy_n ** 2)

    # 阵营金属圈（0.76 <= r <= 1.0）
    ring_mask = r_ell <= 1.0
    # Directional highlight from top-left (-0.4, -0.5)
    spec = np.clip(0.55 - 0.35 * (dx_n + 0.35) - 0.30 * (dy_n + 0.35), 0.15, 1.15)
    ring_rgb = np.array(pal["ring"], dtype=np.float32)
    hi_rgb = np.array(pal["highlight"], dtype=np.float32)
    sh_rgb = np.array(pal["shadow"], dtype=np.float32)

    mix_hi = np.clip((spec - 0.55) / 0.55, 0.0, 1.0)
    mix_sh = np.clip((0.55 - spec) / 0.45, 0.0, 1.0)
    col_r = ring_rgb[0] * (1.0 - mix_hi - mix_sh) + hi_rgb[0] * mix_hi + sh_rgb[0] * mix_sh
    col_g = ring_rgb[1] * (1.0 - mix_hi - mix_sh) + hi_rgb[1] * mix_hi + sh_rgb[1] * mix_sh
    col_b = ring_rgb[2] * (1.0 - mix_hi - mix_sh) + hi_rgb[2] * mix_hi + sh_rgb[2] * mix_sh

    top_arr[ring_mask, 0] = np.clip(col_r[ring_mask], 0, 255).astype(np.uint8)
    top_arr[ring_mask, 1] = np.clip(col_g[ring_mask], 0, 255).astype(np.uint8)
    top_arr[ring_mask, 2] = np.clip(col_b[ring_mask], 0, 255).astype(np.uint8)
    top_arr[ring_mask, 3] = 255

    # 内环凹槽（0.75 <= r <= 0.80）
    groove_mask = (r_ell >= 0.745) & (r_ell <= 0.805)
    top_arr[groove_mask] = [16, 17, 20, 255]

    # 暗铁内盘（r < 0.75）
    disc_mask = r_ell < 0.745
    disc_radial = np.clip(1.0 - (r_ell / 0.745) ** 1.6, 0.0, 1.0)
    disc_sheen = np.clip(1.0 - ((dx_n + 0.15) ** 2 + (dy_n + 0.1) ** 2) * 1.4, 0.0, 1.0)
    disc_v = 20.0 + 18.0 * disc_radial + 12.0 * disc_sheen
    top_arr[disc_mask, 0] = np.clip(disc_v[disc_mask], 14, 72).astype(np.uint8)
    top_arr[disc_mask, 1] = np.clip(disc_v[disc_mask] + 2, 15, 75).astype(np.uint8)
    top_arr[disc_mask, 2] = np.clip(disc_v[disc_mask] + 6, 18, 82).astype(np.uint8)
    top_arr[disc_mask, 3] = 255

    top_img = Image.fromarray(top_arr, mode="RGBA")
    tdraw = ImageDraw.Draw(top_img)

    # 外环亮色高光细边（外缘一圈金属倒角反光）
    rim_bright = (
        min(255, pal["highlight"][0] + 35),
        min(255, pal["highlight"][1] + 35),
        min(255, pal["highlight"][2] + 35),
        245,
    )
    tdraw.ellipse(
        [cx - rx + ss, cy - ry + ss, cx + rx - ss, cy + ry - ss],
        outline=rim_bright,
        width=max(2, int(round(1.35 * ss))),
    )
    # 最外层 1px 暗炭锁边防融底
    tdraw.ellipse(
        [cx - rx, cy - ry, cx + rx, cy + ry],
        outline=(18, 18, 20, 255),
        width=max(2, ss),
    )

    combined = Image.alpha_composite(base_layer, top_img)
    return resize_premult(combined, (width, height))


def _add_charcoal_outline(char_canvas: Image.Image, radius_px: float = 2.0) -> Image.Image:
    """为 128x160 缩略立牌角色绘制平滑的 2px 深炭色外描边防融底。"""
    arr = np.array(char_canvas.convert("RGBA"), dtype=np.uint8)
    h, w, _ = arr.shape
    src_alpha = arr[:, :, 3].astype(np.float32) / 255.0
    max_a = np.zeros((h, w), dtype=np.float32)

    r_ceil = int(np.ceil(radius_px))
    for dy in range(-r_ceil, r_ceil + 1):
        for dx in range(-r_ceil, r_ceil + 1):
            dist = (dx * dx + dy * dy) ** 0.5
            if dist > radius_px + 0.05:
                continue
            weight = 1.0 if dist <= 1.45 else 0.72
            y0_src = max(0, -dy)
            y1_src = min(h, h - dy)
            x0_src = max(0, -dx)
            x1_src = min(w, w - dx)
            y0_dst = max(0, dy)
            y1_dst = min(h, h + dy)
            x0_dst = max(0, dx)
            x1_dst = min(w, w + dx)
            if y1_src > y0_src and x1_src > x0_src:
                shifted = src_alpha[y0_src:y1_src, x0_src:x1_src] * weight
                np.maximum(
                    max_a[y0_dst:y1_dst, x0_dst:x1_dst],
                    shifted,
                    out=max_a[y0_dst:y1_dst, x0_dst:x1_dst],
                )

    outline_arr = np.zeros((h, w, 4), dtype=np.uint8)
    outline_arr[:, :, 0] = OUTLINE_CHARCOAL[0]
    outline_arr[:, :, 1] = OUTLINE_CHARCOAL[1]
    outline_arr[:, :, 2] = OUTLINE_CHARCOAL[2]
    outline_arr[:, :, 3] = np.clip(np.round(max_a * 255.0), 0, 255).astype(np.uint8)

    outline_img = Image.fromarray(outline_arr, mode="RGBA")
    return Image.alpha_composite(outline_img, char_canvas)


def build_unit_token(
    cut_im: Image.Image,
    faction: str = "neutral",
    width: int = 128,
    height: int = 160,
) -> Image.Image:
    """生成 128x160 全身战棋立牌棋子：底座 + 脚底接触阴影 + 2px 深炭描边角色。"""
    base = _render_metallic_pedestal(faction, width=width, height=height)
    trimmed = trim_alpha(cut_im)
    if trimmed.width < 2 or trimmed.height < 2:
        return base

    feet_y = 141
    top_margin = 6
    avail_h = feet_y - top_margin
    avail_w = width - 10

    scale = min(float(avail_h) / trimmed.height, float(avail_w) / trimmed.width)
    cw = max(1, int(round(trimmed.width * scale)))
    ch = max(1, int(round(trimmed.height * scale)))
    resized_char = resize_premult(trimmed, (cw, ch))

    # 以双脚重心为水平锚点居中，避免侧向长剑或手杖将双脚推离底座中心
    r_arr = np.array(resized_char)
    r_alpha = r_arr[:, :, 3] > 64
    feet_band = r_alpha[int(ch * 0.84) : ch, :]
    _, fxs = np.where(feet_band)
    feet_cx = int(round(float(np.median(fxs)))) if len(fxs) > 0 else (cw // 2)
    px = max(3, min(width - 3 - cw, (width // 2) - feet_cx))
    py = feet_y - ch
    shadow_cx = max(24, min(width - 24, px + feet_cx))

    # 在暗铁内盘上绘制角色脚底接触暗影
    foot_shadow = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    fdraw = ImageDraw.Draw(foot_shadow)
    srx = max(12, min(22, int(round(cw * 0.28))))
    sry = 4
    fdraw.ellipse(
        [shadow_cx - srx, feet_y - sry, shadow_cx + srx, feet_y + sry],
        fill=(6, 6, 8, 175),
    )
    foot_shadow = foot_shadow.filter(ImageFilter.GaussianBlur(radius=2.0))
    base = Image.alpha_composite(base, foot_shadow)

    char_canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    char_canvas.paste(resized_char, (px, py), resized_char)

    outlined_char = _add_charcoal_outline(char_canvas, radius_px=2.0)
    return Image.alpha_composite(base, outlined_char)


def _derive_guard_variant(im: Image.Image, variant: str) -> Image.Image:
    """当 cole 与 vincent 共享 arena_shield_guard 原画时，微调冷灰/锈红披肩色调与朝向以作区分。"""
    rgba = im.convert("RGBA")
    if variant == "cole":
        # 冷灰调微调（偏冷钢蓝灰）
        arr = np.array(rgba, dtype=np.float32)
        r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
        lum = 0.299 * r + 0.587 * g + 0.114 * b
        # 对中等饱和度织物区域压冷偏灰蓝
        chroma = np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b)
        mask = (arr[:, :, 3] > 20) & (chroma > 18) & (lum < 170)
        arr[mask, 0] = np.clip(arr[mask, 0] * 0.78 + lum[mask] * 0.16, 0, 255)
        arr[mask, 1] = np.clip(arr[mask, 1] * 0.86 + lum[mask] * 0.14, 0, 255)
        arr[mask, 2] = np.clip(arr[mask, 2] * 0.98 + lum[mask] * 0.14, 0, 255)
        return Image.fromarray(arr.astype(np.uint8), mode="RGBA")
    if variant == "vincent":
        # 锈红披肩调色 + 水平镜像区分站姿
        flipped = rgba.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        arr = np.array(flipped, dtype=np.float32)
        r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
        lum = 0.299 * r + 0.587 * g + 0.114 * b
        # 将披肩/衣袍中灰暗部微调为暗锈红，保留皮肤与金属冷调
        neutral_cloth = (arr[:, :, 3] > 20) & (lum > 38) & (lum < 135) & (np.abs(r - b) < 22)
        arr[neutral_cloth, 0] = np.clip(arr[neutral_cloth, 0] * 1.24 + 14.0, 0, 255)
        arr[neutral_cloth, 1] = np.clip(arr[neutral_cloth, 1] * 0.76, 0, 255)
        arr[neutral_cloth, 2] = np.clip(arr[neutral_cloth, 2] * 0.72, 0, 255)
        return Image.fromarray(arr.astype(np.uint8), mode="RGBA")
    return rgba


def build_circular_portrait_token(
    port_im: Image.Image,
    faction: str = "neutral",
    size: int = 256,
) -> Image.Image:
    """生成 256x256 超采样圆形半身头像战棋徽章棋子。"""
    pal = FACTION_PALETTES.get(faction, FACTION_PALETTES["neutral"])
    ss = 4
    cs = size * ss  # 1024x1024 超采样画布
    pad = int(round(cs * 0.055))
    outer_r = (cs // 2) - pad
    cx, cy = cs // 2, cs // 2

    # 1. 底部投影层
    shadow_layer = Image.new("RGBA", (cs, cs), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow_layer, "RGBA")
    sd.ellipse(
        [cx - outer_r, cy - outer_r + 14, cx + outer_r, cy + outer_r + 14],
        fill=(6, 7, 10, 175),
    )
    shadow_layer = shadow_layer.filter(ImageFilter.GaussianBlur(radius=16))

    canvas = Image.new("RGBA", (cs, cs), (0, 0, 0, 0))
    canvas.alpha_composite(shadow_layer)

    # 2. 外圈金属斜边 + 阵营环 + 暗铁凹盘
    cd = ImageDraw.Draw(canvas, "RGBA")
    rim_hl = (0xCB, 0xD5, 0xE1) if faction == "player" else pal["highlight"]
    cd.ellipse(
        [cx - outer_r, cy - outer_r, cx + outer_r, cy + outer_r],
        fill=(24, 26, 30, 255),
    )
    cd.ellipse(
        [cx - outer_r + 6, cy - outer_r + 6, cx + outer_r - 6, cy + outer_r - 6],
        fill=(pal["shadow"][0], pal["shadow"][1], pal["shadow"][2], 255),
        outline=(rim_hl[0], rim_hl[1], rim_hl[2], 235),
        width=6,
    )
    ring_w = int(round(cs * 0.048))
    mid_r = outer_r - 12
    cd.ellipse(
        [cx - mid_r, cy - mid_r, cx + mid_r, cy + mid_r],
        fill=(pal["ring"][0], pal["ring"][1], pal["ring"][2], 255),
    )

    inner_r = mid_r - ring_w
    # 暗铁梯度底盘（裁切掩码严格同心，仅保留柔和偏上微高光）
    yy, xx = np.ogrid[:cs, :cs]
    dist_center = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    dist_lit = np.sqrt((xx - cx) ** 2 + (yy - cy * 0.92) ** 2)
    t_norm = np.clip(dist_lit / float(max(1, inner_r)), 0.0, 1.0)
    bg_arr = np.zeros((cs, cs, 4), dtype=np.uint8)
    inside = dist_center <= inner_r
    bg_arr[inside, 0] = np.clip(46 - t_norm[inside] * 26, 12, 60).astype(np.uint8)
    bg_arr[inside, 1] = np.clip(50 - t_norm[inside] * 28, 14, 66).astype(np.uint8)
    bg_arr[inside, 2] = np.clip(58 - t_norm[inside] * 32, 16, 76).astype(np.uint8)
    bg_arr[inside, 3] = 255
    canvas.alpha_composite(Image.fromarray(bg_arr, mode="RGBA"))

    # 3. 放入半身特写并按内圆蒙版柔和裁切（留出头部上方呼吸边距）
    inner_diam = inner_r * 2
    p_scaled = port_im.convert("RGBA").resize(
        (int(round(inner_diam * 0.98)), int(round(inner_diam * 0.98))),
        Image.Resampling.LANCZOS,
    )
    mask = Image.new("L", (cs, cs), 0)
    ImageDraw.Draw(mask).ellipse(
        [cx - inner_r + 2, cy - inner_r + 2, cx + inner_r - 2, cy + inner_r - 2],
        fill=255,
    )
    mask = mask.filter(ImageFilter.GaussianBlur(radius=1.5))

    portrait_layer = Image.new("RGBA", (cs, cs), (0, 0, 0, 0))
    px = (cs - p_scaled.size[0]) // 2
    py = cy - inner_r + int(round(inner_diam * 0.05))
    portrait_layer.paste(p_scaled, (px, py), p_scaled)
    portrait_alpha = Image.fromarray(
        np.minimum(np.array(portrait_layer)[:, :, 3], np.array(mask)),
        mode="L",
    )
    portrait_layer.putalpha(portrait_alpha)
    canvas.alpha_composite(portrait_layer)

    # 4. 压上内圆冷银/高光倒角细环，让胸像沉进徽章内部
    bevel = Image.new("RGBA", (cs, cs), (0, 0, 0, 0))
    bd = ImageDraw.Draw(bevel, "RGBA")
    bd.ellipse(
        [cx - inner_r, cy - inner_r, cx + inner_r, cy + inner_r],
        outline=(rim_hl[0], rim_hl[1], rim_hl[2], 220),
        width=8,
    )
    bd.ellipse(
        [cx - inner_r + 8, cy - inner_r + 8, cx + inner_r - 8, cy + inner_r - 8],
        outline=(18, 20, 24, 180),
        width=4,
    )
    canvas.alpha_composite(bevel)

    return canvas.resize((size, size), Image.Resampling.LANCZOS)


def process_character(
    src_path: str,
    char_id: str,
    out_root: str,
    faction: Optional[str] = None,
    tol: float = 24.0,
    clean_holes: bool = True,
    variant_hint: Optional[str] = None,
) -> Tuple[str, str, str]:
    """处理单个角色原画并输出 fullbody / portraits / units 三件套。"""
    im = Image.open(src_path)
    cut = remove_bg_neutral_grey(im, tol=tol, clean_holes=clean_holes)
    if variant_hint in ("cole", "vincent"):
        cut = _derive_guard_variant(cut, variant_hint)

    active_faction = faction or CHAR_FACTION_MAP.get(char_id, "neutral")
    full_im = fit_fullbody(cut, target_h=720)
    port_im = fit_portrait(cut, size=256)
    unit_im = build_circular_portrait_token(port_im, faction=active_faction, size=256)

    full_dir = os.path.join(out_root, "fullbody")
    port_dir = os.path.join(out_root, "portraits")
    unit_dir = os.path.join(out_root, "units")
    os.makedirs(full_dir, exist_ok=True)
    os.makedirs(port_dir, exist_ok=True)
    os.makedirs(unit_dir, exist_ok=True)

    full_out = os.path.join(full_dir, f"{char_id}.png")
    port_out = os.path.join(port_dir, f"{char_id}_neutral.png")
    unit_out = os.path.join(unit_dir, f"{char_id}_token.png")

    full_im.save(full_out, format="PNG", optimize=True)
    port_im.save(port_out, format="PNG", optimize=True)
    unit_im.save(unit_out, format="PNG", optimize=True)

    print(
        f"[OK] {char_id:18s} ({active_faction:7s}): "
        f"fullbody={full_im.size} ({os.path.getsize(full_out) // 1024}KB), "
        f"portrait={port_im.size} ({os.path.getsize(port_out) // 1024}KB), "
        f"token={unit_im.size} ({os.path.getsize(unit_out) // 1024}KB)"
    )
    return full_out, port_out, unit_out


def process_batch(
    batch_dir: str,
    out_root: str,
    tol: float = 24.0,
    clean_holes: bool = True,
) -> int:
    """批量处理 raw/chars 目录下全部角色原画。"""
    if not os.path.isdir(batch_dir):
        raise SystemExit(f"目录不存在: {batch_dir}")

    processed = 0
    seen_ids = set()

    # 先处理 9 名核心角色（支持 arena_shield_guard 回退映射）
    shared_guard = os.path.join(batch_dir, "arena_shield_guard.png")
    for cid in REQUIRED_CHAR_IDS:
        direct_path = os.path.join(batch_dir, f"{cid}.png")
        if os.path.isfile(direct_path):
            process_character(
                direct_path,
                cid,
                out_root,
                faction=CHAR_FACTION_MAP[cid],
                tol=tol,
                clean_holes=clean_holes,
            )
            seen_ids.add(cid)
            processed += 1
        elif cid in ("cole", "vincent") and os.path.isfile(shared_guard):
            process_character(
                shared_guard,
                cid,
                out_root,
                faction=CHAR_FACTION_MAP[cid],
                tol=tol,
                clean_holes=clean_holes,
                variant_hint=cid,
            )
            seen_ids.add(cid)
            processed += 1
        else:
            print(f"[WARN] 缺失原画: {direct_path}", file=sys.stderr)

    # 再处理目录内其他额外角色 PNG（若有）
    for fname in sorted(os.listdir(batch_dir)):
        if not fname.lower().endswith(".png"):
            continue
        cid = os.path.splitext(fname)[0]
        if cid in seen_ids or cid == "arena_shield_guard":
            continue
        process_character(
            os.path.join(batch_dir, fname),
            cid,
            out_root,
            faction=CHAR_FACTION_MAP.get(cid, "neutral"),
            tol=tol,
            clean_holes=clean_holes,
        )
        processed += 1

    print(f"批量处理完成，共输出 {processed} 名角色的 3 件套资产。")
    return processed


def main(argv: Optional[Iterable[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="《焚银》Godot 角色立绘精抠与战棋立牌管线")
    parser.add_argument("src", nargs="?", help="单张原画路径")
    parser.add_argument("--id", help="角色 ID（如 roland_wynne）")
    parser.add_argument(
        "--faction",
        choices=("player", "enemy", "neutral"),
        help="底座阵营色（默认根据角色映射表自动判定）",
    )
    parser.add_argument("--batch-dir", help="批量扫描原画目录（例如 godot/assets/raw/chars）")
    parser.add_argument(
        "--out-root",
        default="godot/assets",
        help="输出资产根目录（自动写入 fullbody / portraits / units）",
    )
    parser.add_argument("--tol", type=float, default=24.0, help="背景欧氏距离容差，默认 24.0")
    parser.add_argument("--no-clean-holes", action="store_true", help="禁用内部闭合灰洞清理")
    args = parser.parse_args(list(argv) if argv is not None else None)

    if args.batch_dir:
        process_batch(
            args.batch_dir,
            args.out_root,
            tol=args.tol,
            clean_holes=not args.no_clean_holes,
        )
        return 0

    if not args.src or not args.id:
        parser.error("单文件模式需同时提供 src 与 --id，或使用 --batch-dir")
    if not os.path.isfile(args.src):
        raise SystemExit(f"找不到源图: {args.src}")

    process_character(
        args.src,
        args.id,
        args.out_root,
        faction=args.faction,
        tol=args.tol,
        clean_holes=not args.no_clean_holes,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
