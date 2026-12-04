#!/usr/bin/env python3
"""《焚银》共享战棋 96x96 图块集生成脚本（TileMapLayer / TileSetAtlasSource 专用）。

从锁定的原画母版（战棋地图_训练场俯视.png 与 场景_审计院煤厅.png）提取石砌、黄沙、木棚与煤石地板纹理，
采用独立透明 overlay 图层合成以保证全图块不透明（alpha=255），输出 8x2 (768x192) RGBA PNG 图块集：
godot/assets/tilesets/tactical_gothic_96.png。

Row 0:
  (0, 0) '.' 中央黄沙擂台（平地 MoveCost=1）
  (1, 0) '=' 演武场石板通路（平地 MoveCost=1）
  (2, 0) '#' 石砌围墙/看台底座（不可通行）
  (3, 0) 'W' 三号修械木棚侧壁（不可通行）
  (4, 0) '^' 看台石阶高地（高度+1，可通行）
  (5, 0) '~' 深沙陷脚区（MoveCost=2）
  (6, 0) 'P' 木桩半掩体（不可通行/半掩体）
  (7, 0) 'E' 演武场西拱门退场口（平地 MoveCost=1）
Row 1（后续关卡共用拓展图块）：
  (0, 1) 'S' 暗巷石影/木廊平地
  (1, 1) ',' 积水石泥洼地
  (2, 1) 'D' 重铁包铜大门
  (3, 1) 'C' 橡木货箱/军械障碍
  (4, 1) 'L' 熟石灰酸水池
  (5, 1) 'B' 暗河铁栅/石台格
  (6, 1) 'F' 暖灯火光石地
  (7, 1) 'G' 反锁防盗铁栅门
"""

from __future__ import annotations

import os
import pathlib
from typing import Tuple

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance


ROOT_DIR = pathlib.Path(__file__).resolve().parent.parent
ARENA_PLATE = ROOT_DIR / "美术母版" / "战棋地图_训练场俯视.png"
HALL_PLATE = ROOT_DIR / "美术母版" / "场景_审计院煤厅.png"
OUT_PATH = ROOT_DIR / "godot" / "assets" / "tilesets" / "tactical_gothic_96.png"

TILE_SIZE = 96
COLS = 8
ROWS = 2
SS = 4  # 4x 超采样（384x384 -> LANCZOS -> 96x96）


def _crop_tile_patch(
    plate: Image.Image,
    rx: int,
    ry: int,
    rw: int,
    rh: int,
    desat: float = 0.85,
    bright: float = 0.88,
    tint: Tuple[float, float, float] = (1.0, 1.0, 1.0),
) -> Image.Image:
    pw, ph = plate.size
    x0 = max(0, min(pw - rw, rx))
    y0 = max(0, min(ph - rh, ry))
    sub = plate.crop((x0, y0, x0 + rw, y0 + rh)).convert("RGB")
    up = sub.resize((TILE_SIZE * SS, TILE_SIZE * SS), Image.Resampling.BICUBIC)
    arr = np.array(up, dtype=np.float32)
    flipped = arr[::-1, ::-1, :]
    blended = np.clip(arr * 0.62 + flipped * 0.38, 0, 255).astype(np.uint8)
    tile = Image.fromarray(blended, mode="RGB")
    tile = ImageEnhance.Color(tile).enhance(desat)
    tile = ImageEnhance.Brightness(tile).enhance(bright)
    t_arr = np.array(tile, dtype=np.float32)
    t_arr[:, :, 0] = np.clip(t_arr[:, :, 0] * tint[0], 0, 255)
    t_arr[:, :, 1] = np.clip(t_arr[:, :, 1] * tint[1], 0, 255)
    t_arr[:, :, 2] = np.clip(t_arr[:, :, 2] * tint[2], 0, 255)
    return Image.fromarray(t_arr.astype(np.uint8), mode="RGB").convert("RGBA")


def _new_overlay(im: Image.Image) -> Tuple[Image.Image, ImageDraw.ImageDraw]:
    ov = Image.new("RGBA", im.size, (0, 0, 0, 0))
    return ov, ImageDraw.Draw(ov, "RGBA")


def _commit_overlay(im: Image.Image, ov: Image.Image) -> Image.Image:
    return Image.alpha_composite(im, ov)


def _finalize_tile(im: Image.Image, seam_alpha: int = 44) -> Image.Image:
    ov, d = _new_overlay(im)
    s = im.size[0]
    d.rectangle([0, 0, s - 1, s - 1], outline=(16, 18, 22, seam_alpha), width=SS)
    comp = _commit_overlay(im, ov).convert("RGB").convert("RGBA")
    return comp.resize((TILE_SIZE, TILE_SIZE), Image.Resampling.LANCZOS)


def make_sand_tile(arena: Image.Image) -> Image.Image:
    im = _crop_tile_patch(arena, 1340, 560, 256, 256, desat=0.62, bright=0.64, tint=(0.94, 0.89, 0.82))
    ov, d = _new_overlay(im)
    s = im.size[0]
    rng = np.random.default_rng(101)
    for _ in range(110):
        px = int(rng.integers(8, s - 8))
        py = int(rng.integers(8, s - 8))
        rad = int(rng.integers(2, 5))
        if rng.random() < 0.55:
            col = (58, 48, 36, 26)
        else:
            col = (156, 132, 98, 22)
        d.ellipse([px - rad, py - rad, px + rad, py + rad], fill=col)
    return _finalize_tile(_commit_overlay(im, ov), seam_alpha=36)


def make_flagstone_tile(hall: Image.Image, warm: bool = False) -> Image.Image:
    tint = (1.02, 0.99, 0.94) if warm else (0.94, 0.98, 1.06)
    im = _crop_tile_patch(hall, 1080, 1270, 256, 256, desat=0.70, bright=1.08, tint=tint)
    ov, d = _new_overlay(im)
    s = im.size[0]
    mid = s // 2
    d.line([(0, mid), (s, mid)], fill=(14, 16, 20, 165), width=6)
    d.line([(mid, 0), (mid, mid)], fill=(14, 16, 20, 165), width=6)
    d.line([(s // 4, mid), (s // 4, s)], fill=(14, 16, 20, 165), width=6)
    d.line([(0, mid + 6), (s, mid + 6)], fill=(165, 175, 190, 42), width=3)
    d.line([(6, 6), (s - 6, 6)], fill=(165, 175, 190, 42), width=3)
    return _finalize_tile(_commit_overlay(im, ov), seam_alpha=58)


def make_stone_wall_tile(arena: Image.Image) -> Image.Image:
    im = _crop_tile_patch(arena, 420, 20, 240, 240, desat=0.62, bright=0.72, tint=(0.86, 0.90, 0.98))
    ov, d = _new_overlay(im)
    s = im.size[0]
    pad = 24
    d.rectangle([0, 0, s - 1, s - 1], fill=(22, 25, 31, 130))
    d.rectangle([pad, pad, s - pad, s - pad], fill=(54, 60, 68, 232), outline=(18, 20, 25, 245), width=8)
    d.rectangle([pad + 14, pad + 14, s - pad - 14, s - pad - 14], outline=(146, 158, 174, 96), width=4)
    d.line([(pad, s // 2), (s - pad, s // 2)], fill=(18, 21, 26, 185), width=6)
    d.line([(s // 2, pad), (s // 2, s - pad)], fill=(18, 21, 26, 185), width=6)
    for bx, by in ((pad + 16, pad + 16), (s - pad - 30, pad + 16), (pad + 16, s - pad - 30), (s - pad - 30, s - pad - 30)):
        d.rectangle([bx, by, bx + 14, by + 14], fill=(116, 126, 140, 225), outline=(18, 20, 24, 235), width=2)
    return _finalize_tile(_commit_overlay(im, ov), seam_alpha=80)


def make_wood_shed_tile(arena: Image.Image) -> Image.Image:
    im = _crop_tile_patch(arena, 320, 520, 220, 220, desat=0.76, bright=0.74, tint=(1.04, 0.90, 0.78))
    ov, d = _new_overlay(im)
    s = im.size[0]
    for y in range(0, s, s // 4):
        d.line([(0, y), (s, y)], fill=(18, 13, 10, 185), width=6)
        d.line([(0, y + 6), (s, y + 6)], fill=(125, 98, 72, 54), width=3)
    for rx in (s // 4, (s * 3) // 4):
        d.rectangle([rx - 14, 0, rx + 14, s], fill=(42, 45, 50, 225), outline=(16, 17, 20, 240), width=4)
        for ry in (48, 144, 240, 336):
            d.ellipse([rx - 5, ry - 5, rx + 5, ry + 5], fill=(158, 166, 178, 230))
    return _finalize_tile(_commit_overlay(im, ov), seam_alpha=88)


def make_step_highground_tile(arena: Image.Image) -> Image.Image:
    im = _crop_tile_patch(arena, 720, 1260, 240, 240, desat=0.45, bright=0.78, tint=(0.90, 0.93, 1.00))
    ov, d = _new_overlay(im)
    s = im.size[0]
    h3 = s // 3
    d.rectangle([0, 0, s, h3], fill=(112, 118, 128, 74))
    d.rectangle([0, h3, s, h3 * 2], fill=(78, 84, 92, 62))
    d.rectangle([0, h3 * 2, s, s], fill=(44, 48, 55, 86))
    for sy in (h3, h3 * 2):
        d.line([(0, sy), (s, sy)], fill=(18, 20, 24, 205), width=8)
        d.line([(0, sy + 6), (s, sy + 6)], fill=(182, 190, 202, 82), width=4)
    d.line([(18, 18), (52, 18)], fill=(203, 213, 225, 175), width=5)
    d.line([(18, 18), (18, 52)], fill=(203, 213, 225, 175), width=5)
    return _finalize_tile(_commit_overlay(im, ov), seam_alpha=72)


def make_deep_sand_tile(arena: Image.Image) -> Image.Image:
    im = _crop_tile_patch(arena, 780, 560, 256, 256, desat=0.68, bright=0.50, tint=(0.88, 0.78, 0.64))
    ov, d = _new_overlay(im)
    s = im.size[0]
    d.ellipse([44, 62, s - 44, s - 52], fill=(28, 22, 16, 62))
    for k in range(3):
        inset = 46 + k * 36
        d.arc([inset, inset + 16, s - inset, s - inset + 16], start=18, end=162, fill=(32, 24, 16, 130), width=6)
        d.arc([inset, inset + 21, s - inset, s - inset + 21], start=200, end=340, fill=(138, 114, 84, 48), width=4)
    return _finalize_tile(_commit_overlay(im, ov), seam_alpha=48)


def make_wooden_stake_cover_tile(arena: Image.Image) -> Image.Image:
    im = _crop_tile_patch(arena, 1340, 560, 256, 256, desat=0.62, bright=0.60, tint=(0.94, 0.89, 0.82))
    ov, d = _new_overlay(im)
    s = im.size[0]
    cx, cy = s // 2, s // 2
    d.ellipse([60, 88, s - 52, s - 52], fill=(12, 10, 8, 125))
    d.line([(68, 72), (s - 68, s - 68)], fill=(28, 18, 12, 245), width=38)
    d.line([(68, 72), (s - 68, s - 68)], fill=(104, 72, 46, 245), width=26)
    d.line([(s - 68, 72), (68, s - 68)], fill=(28, 18, 12, 245), width=38)
    d.line([(s - 68, 72), (68, s - 68)], fill=(116, 82, 52, 245), width=26)
    d.ellipse([cx - 30, cy - 30, cx + 30, cy + 30], fill=(44, 49, 56, 250), outline=(16, 18, 22, 255), width=6)
    d.ellipse([cx - 11, cy - 11, cx + 11, cy + 11], fill=(164, 174, 186, 245))
    return _finalize_tile(_commit_overlay(im, ov), seam_alpha=46)


def make_exit_gate_tile(hall: Image.Image) -> Image.Image:
    im = _crop_tile_patch(hall, 1080, 1270, 256, 256, desat=0.66, bright=1.08, tint=(1.04, 0.98, 0.88))
    ov, d = _new_overlay(im)
    s = im.size[0]
    cy = s // 2
    # 深灰石板门槛 + 暗金黄铜镶边 + 柔和暖油灯光晕
    d.rectangle([18, 18, s - 18, s - 18], fill=(188, 146, 68, 34), outline=(182, 146, 72, 210), width=7)
    d.rectangle([34, 34, s - 34, s - 34], outline=(224, 188, 108, 115), width=3)
    d.ellipse([76, 76, s - 76, s - 76], fill=(214, 168, 86, 28))
    # 指向西门的小号石雕暗金门槛双尖符
    pts = [(112, cy), (168, cy - 42), (168, cy - 16), (254, cy - 16), (254, cy + 16), (168, cy + 16), (168, cy + 42)]
    d.polygon(pts, fill=(196, 162, 88, 195), outline=(38, 30, 18, 220), width=4)
    return _finalize_tile(_commit_overlay(im, ov), seam_alpha=64)


def make_simple_variant_tile(
    base_plate: Image.Image,
    rx: int,
    ry: int,
    tint: Tuple[float, float, float],
    bright: float = 0.85,
    accent: str = "",
) -> Image.Image:
    im = _crop_tile_patch(base_plate, rx, ry, 240, 240, desat=0.70, bright=bright, tint=tint)
    ov, d = _new_overlay(im)
    s = im.size[0]
    if accent == "puddle":
        d.ellipse([64, 90, s - 54, s - 70], fill=(32, 44, 58, 128), outline=(145, 168, 190, 72), width=4)
    elif accent == "door":
        d.rectangle([28, 28, s - 28, s - 28], fill=(78, 52, 34, 232), outline=(24, 18, 14, 245), width=8)
        d.line([(s // 2, 28), (s // 2, s - 28)], fill=(24, 18, 14, 245), width=6)
    elif accent == "crate":
        d.rectangle([48, 48, s - 48, s - 48], fill=(96, 70, 44, 240), outline=(22, 16, 12, 250), width=8)
        d.line([(48, 48), (s - 48, s - 48)], fill=(54, 38, 24, 220), width=14)
    elif accent == "acid":
        d.rectangle([20, 20, s - 20, s - 20], fill=(42, 68, 56, 175), outline=(128, 168, 138, 95), width=6)
    elif accent == "grate":
        for p in range(48, s, 64):
            d.line([(p, 0), (p, s)], fill=(24, 28, 34, 205), width=12)
            d.line([(0, p), (s, p)], fill=(24, 28, 34, 205), width=12)
    elif accent == "gate":
        for p in range(36, s, 76):
            d.line([(p, 16), (p, s - 16)], fill=(120, 128, 138, 225), width=14)
        d.line([(16, s // 2), (s - 16, s // 2)], fill=(150, 158, 168, 235), width=16)
    return _finalize_tile(_commit_overlay(im, ov), seam_alpha=58)


def main() -> int:
    arena = Image.open(ARENA_PLATE).convert("RGB")
    hall = Image.open(HALL_PLATE).convert("RGB")

    tiles_row0 = [
        make_sand_tile(arena),               # (0,0) '.'
        make_flagstone_tile(hall, False),    # (1,0) '='
        make_stone_wall_tile(arena),         # (2,0) '#'
        make_wood_shed_tile(arena),          # (3,0) 'W'
        make_step_highground_tile(arena),    # (4,0) '^'
        make_deep_sand_tile(arena),          # (5,0) '~'
        make_wooden_stake_cover_tile(arena), # (6,0) 'P'
        make_exit_gate_tile(hall),           # (7,0) 'E'
    ]
    tiles_row1 = [
        make_flagstone_tile(hall, True),                                                  # (0,1) 'S'
        make_simple_variant_tile(hall, 1080, 1270, (0.88, 0.96, 1.08), 0.90, "puddle"),   # (1,1) ','
        make_simple_variant_tile(arena, 320, 520, (1.02, 0.88, 0.72), 0.78, "door"),      # (2,1) 'D'
        make_simple_variant_tile(arena, 320, 520, (1.00, 0.90, 0.78), 0.85, "crate"),     # (3,1) 'C'
        make_simple_variant_tile(hall, 1080, 1270, (0.76, 1.12, 0.88), 0.88, "acid"),     # (4,1) 'L'
        make_simple_variant_tile(hall, 1080, 1270, (0.90, 0.94, 1.02), 0.84, "grate"),    # (5,1) 'B'
        make_simple_variant_tile(hall, 1080, 1270, (1.16, 1.00, 0.80), 1.10, ""),         # (6,1) 'F'
        make_simple_variant_tile(hall, 1080, 1270, (0.85, 0.90, 0.98), 0.80, "gate"),     # (7,1) 'G'
    ]

    atlas = Image.new("RGBA", (COLS * TILE_SIZE, ROWS * TILE_SIZE), (0, 0, 0, 255))
    for col, tile in enumerate(tiles_row0):
        atlas.paste(tile, (col * TILE_SIZE, 0))
    for col, tile in enumerate(tiles_row1):
        atlas.paste(tile, (col * TILE_SIZE, TILE_SIZE))

    os.makedirs(OUT_PATH.parent, exist_ok=True)
    atlas.save(OUT_PATH, format="PNG", optimize=True)
    print(f"[OK] 生成共享战棋图块集: {OUT_PATH} ({atlas.size}, {os.path.getsize(OUT_PATH) // 1024}KB)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
