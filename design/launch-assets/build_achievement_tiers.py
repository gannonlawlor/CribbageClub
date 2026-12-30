#!/usr/bin/env python3
"""Batch-generate Cribbage Club achievement tier variants and in-app glyphs.

Implements Phase 2 step 3 of plans/launch-assets.md:
  - Reads 25 tier-neutral ivory base glyphs (1024x1024 or >=512x512, either
    RGBA transparent or RGB on solid #262421 charcoal).
  - Removes solid dark background if RGB, centers and normalizes subject scale.
  - Produces 75 store-ready 512x512 RGB PNGs (25 glyphs x bronze/silver/gold)
    with distinct non-color-only geometric ring treatments so tier rank reads
    even in grayscale:
      * Bronze (#a97142): single clean ring
      * Silver (#b8b3ac): bold ring + inner hairline + 4 cardinal ticks
      * Gold   (#e3aa24): double concentric ring + 4 cardinal diamond pips
  - Copies each achievement's canonical tier variant (matching Achievement.kt)
    to design/launch-assets/achievements/store/<key>.png for Game Center and
    Google Play Games upload.
  - Exports trimmed 128x128 RGBA white-on-transparent glyphs to
    mobile/assets/achievements/<key>.png for in-app tinting across dark and
    light themes.

Requires Pillow and NumPy:
  pip install pillow numpy
"""

from __future__ import annotations

import argparse
import math
from pathlib import Path
from typing import Dict, Tuple

import numpy as np
from PIL import Image, ImageDraw

# Exact Design Language v1.0 & plans/launch-assets.md palette tokens.
BG_HEX = "#262421"
BG_RGB = (0x26, 0x24, 0x21)

TIER_COLORS: Dict[str, Tuple[int, int, int]] = {
    "bronze": (0xA9, 0x71, 0x42),  # #a97142
    "silver": (0xB8, 0xB3, 0xAC),  # #b8b3ac
    "gold": (0xE3, 0xAA, 0x24),    # #e3aa24
}

TIER_INNER_FILL: Dict[str, Tuple[int, int, int]] = {
    "bronze": (0x2B, 0x28, 0x25),
    "silver": (0x2D, 0x2A, 0x27),
    "gold": (0x31, 0x2C, 0x25),
}

# Canonical catalog matching
# src/main/kotlin/com/jackabee/cribbageclubserver/model/achievement/Achievement.kt
ACHIEVEMENT_TIERS: Dict[str, str] = {
    "first_game": "bronze",
    "first_win": "bronze",
    "wins_10": "bronze",
    "wins_50": "silver",
    "wins_100": "gold",
    "streak_5": "silver",
    "streak_10": "gold",
    "beat_ai_medium": "bronze",
    "beat_ai_hard": "silver",
    "skunk": "silver",
    "double_skunk": "gold",
    "skunk_ai_hard": "gold",
    "comeback": "gold",
    "hand_20": "silver",
    "hand_24": "gold",
    "hand_29": "gold",
    "crib_12": "silver",
    "his_heels": "bronze",
    "peg_31": "bronze",
    "peg_12_round": "gold",
    "first_online_win": "bronze",
    "rating_1600": "gold",
    "friend_added": "bronze",
    "puzzle_first": "bronze",
    "puzzle_optimal_10": "silver",
}


def extract_glyph_rgba(src_path: Path) -> Image.Image:
    """Return RGBA image with solid dark background removed cleanly."""
    im = Image.open(src_path)
    if im.mode == "RGBA":
        arr = np.array(im)
        # If alpha actually has transparency, trust it directly.
        if int(arr[:, :, 3].min()) < 245:
            return im

    rgb = im.convert("RGB")
    arr = np.array(rgb, dtype=np.float32)
    h, w, _ = arr.shape
    patch = max(8, min(h, w) // 40)
    corners = np.concatenate(
        [
            arr[:patch, :patch].reshape(-1, 3),
            arr[:patch, -patch:].reshape(-1, 3),
            arr[-patch:, :patch].reshape(-1, 3),
            arr[-patch:, -patch:].reshape(-1, 3),
        ],
        axis=0,
    )
    bg = np.median(corners, axis=0)
    dist = np.sqrt(np.sum((arr - bg) ** 2, axis=2))

    # Smooth antialiased alpha transition from background (dist <= 16) to foreground (dist >= 42).
    alpha = np.clip((dist - 16.0) / 26.0, 0.0, 1.0)
    # Boost strong foreground opacity cleanly.
    alpha = np.where(alpha > 0.85, 1.0, alpha)
    alpha_u8 = np.round(alpha * 255.0).astype(np.uint8)

    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[:, :, :3] = np.clip(arr, 0, 255).astype(np.uint8)
    rgba[:, :, 3] = alpha_u8
    return Image.fromarray(rgba)


def normalize_glyph(rgba: Image.Image, canvas_size: int, fill_ratio: float) -> Image.Image:
    """Crop tight to non-transparent subject, center and scale to fill_ratio."""
    arr = np.array(rgba)
    ys, xs = np.where(arr[:, :, 3] > 24)
    if len(xs) == 0:
        raise ValueError("Extracted glyph has no visible foreground pixels")

    pad = 4
    x0 = max(0, int(xs.min()) - pad)
    y0 = max(0, int(ys.min()) - pad)
    x1 = min(rgba.width - 1, int(xs.max()) + pad)
    y1 = min(rgba.height - 1, int(ys.max()) + pad)

    crop = rgba.crop((x0, y0, x1 + 1, y1 + 1))
    cw, ch = crop.size
    scale = (canvas_size * fill_ratio) / max(cw, ch)
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    resized = crop.resize((nw, nh), Image.Resampling.LANCZOS)

    out = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    out.paste(resized, ((canvas_size - nw) // 2, (canvas_size - nh) // 2), resized)
    return out


def recolor_glyph_for_tier(glyph_rgba: Image.Image, tier: str) -> Image.Image:
    """Recolor neutral ivory glyph pixels to the tier's metal tone while keeping shading."""
    target = np.array(TIER_COLORS[tier], dtype=np.float32)
    arr = np.array(glyph_rgba, dtype=np.float32)
    r, g, b, a = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2], arr[:, :, 3]

    # Perceived luminance normalized around warm ivory #f0ede8 (~238).
    lum = (0.299 * r + 0.587 * g + 0.114 * b) / 238.0
    shade = np.clip(0.55 + 0.45 * lum, 0.45, 1.08)

    # Detect deliberate chromatic accents (e.g. ember orange #e2833f or green #81b64c)
    # with high saturation so they can stay crisp instead of washing out.
    cmax = np.maximum(np.maximum(r, g), b)
    cmin = np.minimum(np.minimum(r, g), b)
    sat = np.where(cmax > 1.0, (cmax - cmin) / np.maximum(cmax, 1.0), 0.0)
    is_accent = (sat > 0.35) & (cmax > 90.0)

    out = np.zeros_like(arr)
    for ch in range(3):
        tinted = np.clip(target[ch] * shade, 0, 255)
        out[:, :, ch] = np.where(is_accent, arr[:, :, ch], tinted)
    out[:, :, 3] = a
    return Image.fromarray(out.astype(np.uint8))


def draw_tier_badge_base(tier: str, size: int = 512) -> Image.Image:
    """Draw the opaque 512x512 badge backdrop with tier-distinct geometric ring."""
    # Supersample 2x for crisp antialiased rings and pips.
    ss = size * 2
    cx = cy = ss // 2
    canvas = Image.new("RGBA", (ss, ss), (*BG_RGB, 255))
    draw = ImageDraw.Draw(canvas)
    ring_col = (*TIER_COLORS[tier], 255)
    inner_fill = (*TIER_INNER_FILL[tier], 255)
    subtle_col = (*TIER_COLORS[tier], 115)

    def circle_bbox(radius: float) -> list[float]:
        return [cx - radius, cy - radius, cx + radius, cy + radius]

    if tier == "bronze":
        # Single clean geometric ring.
        r_outer = ss * 0.42
        draw.ellipse(circle_bbox(r_outer), fill=inner_fill)
        draw.ellipse(circle_bbox(r_outer), outline=ring_col, width=int(ss * 0.022))

    elif tier == "silver":
        # Bold outer ring + subtle inner hairline + 4 cardinal tick marks.
        r_outer = ss * 0.425
        r_inner = ss * 0.378
        draw.ellipse(circle_bbox(r_outer), fill=inner_fill)
        draw.ellipse(circle_bbox(r_outer), outline=ring_col, width=int(ss * 0.028))
        draw.ellipse(circle_bbox(r_inner), outline=subtle_col, width=int(ss * 0.008))
        tick_len = ss * 0.036
        tick_w = int(ss * 0.016)
        for angle_deg in (0, 90, 180, 270):
            rad = math.radians(angle_deg)
            x1 = cx + math.cos(rad) * (r_inner - tick_len * 0.45)
            y1 = cy + math.sin(rad) * (r_inner - tick_len * 0.45)
            x2 = cx + math.cos(rad) * (r_outer + tick_len * 0.35)
            y2 = cy + math.sin(rad) * (r_outer + tick_len * 0.35)
            draw.line([(x1, y1), (x2, y2)], fill=ring_col, width=tick_w)

    elif tier == "gold":
        # Double concentric rings + 4 bold cardinal diamond pips (unmistakably highest rank).
        r_outer = ss * 0.435
        r_inner = ss * 0.382
        draw.ellipse(circle_bbox(r_outer), fill=inner_fill)
        draw.ellipse(circle_bbox(r_outer), outline=ring_col, width=int(ss * 0.028))
        draw.ellipse(circle_bbox(r_inner), outline=ring_col, width=int(ss * 0.012))
        pip_r = ss * 0.028
        pip_dist = (r_outer + r_inner) / 2.0 + ss * 0.022
        for angle_deg in (0, 90, 180, 270):
            rad = math.radians(angle_deg)
            px = cx + math.cos(rad) * pip_dist
            py = cy + math.sin(rad) * pip_dist
            diamond = [
                (px, py - pip_r),
                (px + pip_r, py),
                (px, py + pip_r),
                (px - pip_r, py),
            ]
            draw.polygon(diamond, fill=ring_col)
    else:
        raise ValueError(f"Unknown tier: {tier}")

    return canvas.resize((size, size), Image.Resampling.LANCZOS)


def export_in_app_glyph(glyph_rgba: Image.Image, out_path: Path, size: int = 128) -> None:
    """Export trimmed 128x128 white-on-transparent PNG for Flutter BlendMode.srcIn tinting."""
    norm = normalize_glyph(glyph_rgba, canvas_size=size, fill_ratio=0.76)
    arr = np.array(norm)
    # Preserve relative luminance as white silhouette + crisp alpha for theme-adaptive tinting.
    lum = (
        0.299 * arr[:, :, 0].astype(np.float32)
        + 0.587 * arr[:, :, 1].astype(np.float32)
        + 0.114 * arr[:, :, 2].astype(np.float32)
    ) / 255.0
    alpha = arr[:, :, 3].astype(np.float32)
    out = np.zeros_like(arr)
    out[:, :, 0] = 255
    out[:, :, 1] = 255
    out[:, :, 2] = 255
    # Slight luminance weighting keeps layered ivory/muted-stone contrast visible after tinting.
    out[:, :, 3] = np.clip(alpha * (0.55 + 0.45 * np.clip(lum / 0.92, 0.0, 1.0)), 0, 255).astype(np.uint8)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(out).save(out_path, optimize=True)


def render_store_badge(glyph_rgba: Image.Image, tier: str, out_path: Path, size: int = 512) -> None:
    """Compose a 512x512 RGB PNG badge for Game Center / Play Games."""
    badge = draw_tier_badge_base(tier, size=size)
    norm = normalize_glyph(glyph_rgba, canvas_size=size, fill_ratio=0.52)
    tinted = recolor_glyph_for_tier(norm, tier)
    badge.alpha_composite(tinted)
    rgb = badge.convert("RGB")
    # Adaptive 64-color palette keeps flat vector badges crisp and compact (~10-25 KB).
    pal = rgb.quantize(colors=64, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    pal.save(out_path, optimize=True)


def find_base_file(base_dir: Path, key: str) -> Path | None:
    for ext in (".png", ".jpg", ".jpeg", ".webp"):
        candidate = base_dir / f"{key}{ext}"
        if candidate.exists():
            return candidate
    return None


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--base-dir",
        type=Path,
        default=Path("design/launch-assets/achievements/base"),
        help="Directory containing tier-neutral base glyphs (<key>.png or <key>.jpg)",
    )
    parser.add_argument(
        "--out-dir",
        type=Path,
        default=Path("design/launch-assets/achievements"),
        help="Output root for tiers/{bronze,silver,gold}/ and store/",
    )
    parser.add_argument(
        "--mobile-dir",
        type=Path,
        default=Path("mobile/assets/achievements"),
        help="Output directory for 128x128 RGBA in-app glyphs",
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help="Exit non-zero if any of the 25 catalog glyphs is missing from --base-dir",
    )
    args = parser.parse_args()

    processed = 0
    missing = []

    for key, canonical_tier in ACHIEVEMENT_TIERS.items():
        src = find_base_file(args.base_dir, key)
        if src is None:
            missing.append(key)
            continue

        glyph = extract_glyph_rgba(src)
        for tier in ("bronze", "silver", "gold"):
            tier_out = args.out_dir / "tiers" / tier / f"{key}.png"
            render_store_badge(glyph, tier, tier_out, size=512)
            if tier == canonical_tier:
                store_out = args.out_dir / "store" / f"{key}.png"
                render_store_badge(glyph, tier, store_out, size=512)

        export_in_app_glyph(glyph, args.mobile_dir / f"{key}.png", size=128)
        processed += 1

    print(
        f"Processed {processed}/{len(ACHIEVEMENT_TIERS)} base glyphs "
        f"({processed * 3} tier variants, {processed} store uploads, {processed} in-app glyphs)."
    )
    if missing:
        print(f"Missing base glyphs ({len(missing)}): {', '.join(missing)}")
        if args.strict:
            return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
