"""Normalize raw scene, map, background, cutscene, and evidence card images.

Pure Pillow implementation using center-crop cover scaling (no distortion,
no letterbox bars) to exact target pixel dimensions.
"""

from __future__ import annotations

import argparse
from pathlib import Path
from typing import Dict, Tuple

from PIL import Image


# Target output mapping relative to the godot/ directory.
SCENE_SPECS: Dict[str, Tuple[str, int, int]] = {
    "soren_overwatch_map": ("assets/maps/soren_overwatch_map.png", 1920, 1080),
    "b1_01_arena_22x16": ("assets/maps/b1_01_arena_22x16.png", 1672, 896),
    "bg_audit_coal_hall": ("assets/backgrounds/bg_audit_coal_hall.png", 1920, 1080),
    "bg_mercy_morgue_lamp": ("assets/backgrounds/bg_mercy_morgue_lamp.png", 1920, 1080),
    "bg_bell_tower_rain_stall": ("assets/backgrounds/bg_bell_tower_rain_stall.png", 1920, 1080),
    "bg_east_wing_shed3": ("assets/backgrounds/bg_east_wing_shed3.png", 1920, 1080),
    "veo_s1_01_a": ("assets/cutscenes/veo_s1_01_a.png", 1920, 1080),
    "veo_b1_01_cleave": ("assets/cutscenes/veo_b1_01_cleave.png", 1920, 1080),
    "EV-V1-01": ("assets/cards/EV-V1-01.png", 512, 384),
    "EV-V1-02": ("assets/cards/EV-V1-02.png", 512, 384),
    "EV-V1-03": ("assets/cards/EV-V1-03.png", 512, 384),
    "EV-V1-04": ("assets/cards/EV-V1-04.png", 512, 384),
}


def get_resample_lanczos() -> int:
    """Return Pillow Lanczos resampling constant compatible across Pillow versions."""
    if hasattr(Image, "Resampling"):
        return Image.Resampling.LANCZOS
    return Image.LANCZOS


def detect_flat_border(img: Image.Image, max_scan: int = 32, tol: float = 4.0) -> Tuple[int, int, int, int]:
    """Detect uniform solid outer bars (e.g. accidental letterbox/pillarbox) up to max_scan px."""
    rgb = img.convert("RGB")
    w, h = rgb.size
    px = rgb.load()

    def row_is_flat(y: int) -> bool:
        r0, g0, b0 = px[0, y]
        # Only strip near-black or near-white scanner/letterbox bars
        is_black = max(r0, g0, b0) <= 12
        is_white = min(r0, g0, b0) >= 243
        if not (is_black or is_white):
            return False
        step = max(1, w // 64)
        for x in range(0, w, step):
            r, g, b = px[x, y]
            if abs(r - r0) > tol or abs(g - g0) > tol or abs(b - b0) > tol:
                return False
        return True

    def col_is_flat(x: int) -> bool:
        r0, g0, b0 = px[x, 0]
        is_black = max(r0, g0, b0) <= 12
        is_white = min(r0, g0, b0) >= 243
        if not (is_black or is_white):
            return False
        step = max(1, h // 64)
        for y in range(0, h, step):
            r, g, b = px[x, y]
            if abs(r - r0) > tol or abs(g - g0) > tol or abs(b - b0) > tol:
                return False
        return True

    top = 0
    while top < min(max_scan, h // 6) and row_is_flat(top):
        top += 1

    bottom = 0
    while bottom < min(max_scan, h // 6) and row_is_flat(h - 1 - bottom):
        bottom += 1

    left = 0
    while left < min(max_scan, w // 6) and col_is_flat(left):
        left += 1

    right = 0
    while right < min(max_scan, w // 6) and col_is_flat(w - 1 - right):
        right += 1

    return left, top, w - right, h - bottom


def center_crop_cover(img: Image.Image, target_w: int, target_h: int) -> Image.Image:
    """Scale and center-crop an image to completely fill (target_w, target_h)."""
    rgb = img.convert("RGB")
    crop_box = detect_flat_border(rgb)
    if crop_box[2] > crop_box[0] and crop_box[3] > crop_box[1]:
        rgb = rgb.crop(crop_box)

    src_w, src_h = rgb.size
    target_ratio = target_w / float(target_h)
    src_ratio = src_w / float(src_h)

    if src_ratio > target_ratio:
        # Source is wider: crop left/right equally
        new_w = max(1, int(round(src_h * target_ratio)))
        offset_x = (src_w - new_w) // 2
        cropped = rgb.crop((offset_x, 0, offset_x + new_w, src_h))
    elif src_ratio < target_ratio:
        # Source is taller: crop top/bottom equally
        new_h = max(1, int(round(src_w / target_ratio)))
        offset_y = (src_h - new_h) // 2
        cropped = rgb.crop((0, offset_y, src_w, offset_y + new_h))
    else:
        cropped = rgb

    return cropped.resize((target_w, target_h), get_resample_lanczos())


def normalize_all(raw_dir: Path, godot_dir: Path, keys: list[str] | None = None) -> int:
    """Process all configured raw scene assets into exact-size target PNGs."""
    selected = keys if keys else list(SCENE_SPECS.keys())
    missing = []
    processed = 0

    for key in selected:
        if key not in SCENE_SPECS:
            print(f"[ERROR] Unknown scene key: {key}")
            return 2
        rel_out, target_w, target_h = SCENE_SPECS[key]
        raw_path = raw_dir / f"{key}.png"
        if not raw_path.exists():
            missing.append(str(raw_path))
            continue

        out_path = godot_dir / rel_out
        out_path.parent.mkdir(parents=True, exist_ok=True)
        with Image.open(raw_path) as im:
            src_size = im.size
            result = center_crop_cover(im, target_w, target_h)
            result.save(out_path, format="PNG", optimize=True)
        processed += 1
        print(f"[OK] {key}: {src_size[0]}x{src_size[1]} -> {target_w}x{target_h} saved to {out_path}")

    if missing:
        print(f"[WARN] Missing {len(missing)} raw file(s):")
        for path in missing:
            print(f"  - {path}")
        return 1

    print(f"[DONE] Successfully normalized {processed} asset(s).")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Center-crop and resize Burn Silver Godot scene assets.")
    parser.add_argument(
        "--raw-dir",
        type=Path,
        default=Path(__file__).resolve().parent,
        help="Directory containing raw PNGs named <key>.png",
    )
    parser.add_argument(
        "--godot-dir",
        type=Path,
        default=Path(__file__).resolve().parents[3],
        help="Path to godot/ project root",
    )
    parser.add_argument(
        "--only",
        nargs="*",
        default=None,
        help="Optional subset of keys to process",
    )
    args = parser.parse_args()
    return normalize_all(args.raw_dir, args.godot_dir, args.only)


if __name__ == "__main__":
    raise SystemExit(main())
