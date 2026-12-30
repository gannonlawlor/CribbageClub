#!/usr/bin/env python3
"""Verify dimensions, alpha channel rules, and file sizes for all launch assets.

Checks every asset currently present on disk against the specs in
plans/launch-assets.md, and explicitly reports any missing assets (for example
those blocked by image-generation quota).

Requires Pillow and NumPy:
  pip install pillow numpy
"""

from __future__ import annotations

import argparse
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import List, Optional, Tuple

import numpy as np
from PIL import Image

ACHIEVEMENT_KEYS = [
    "first_game",
    "first_win",
    "wins_10",
    "wins_50",
    "wins_100",
    "streak_5",
    "streak_10",
    "beat_ai_medium",
    "beat_ai_hard",
    "skunk",
    "double_skunk",
    "skunk_ai_hard",
    "comeback",
    "hand_20",
    "hand_24",
    "hand_29",
    "crib_12",
    "his_heels",
    "peg_31",
    "peg_12_round",
    "first_online_win",
    "rating_1600",
    "friend_added",
    "puzzle_first",
    "puzzle_optimal_10",
]


@dataclass(frozen=True)
class AssetSpec:
    path: str
    width: int
    height: int
    expect_alpha: bool  # True = must have alpha transparency; False = must be opaque
    max_kb: int
    white_silhouette: bool = False  # Android status bar small icon rule


def build_specs() -> List[AssetSpec]:
    specs: List[AssetSpec] = [
        # App icons & derived store/web icons
        AssetSpec("mobile/assets/icon/app_icon.png", 1024, 1024, False, 1024),
        AssetSpec("mobile/assets/icon/app_icon_foreground.png", 1024, 1024, True, 512),
        AssetSpec("mobile/assets/icon/app_icon_background.png", 1024, 1024, False, 512),
        AssetSpec("design/launch-assets/store/play_icon_512.png", 512, 512, False, 256),
        AssetSpec("design/launch-assets/store/play_feature_graphic_1024x500.png", 1024, 500, False, 512),
        # Store screenshot backdrops
        AssetSpec("design/launch-assets/store/backdrop_iphone_69_1320x2868.png", 1320, 2868, False, 800),
        AssetSpec("design/launch-assets/store/backdrop_iphone_65_1284x2778.png", 1284, 2778, False, 800),
        AssetSpec("design/launch-assets/store/backdrop_ipad_13_2064x2752.png", 2064, 2752, False, 1000),
        AssetSpec("design/launch-assets/store/backdrop_play_phone_1080x1920.png", 1080, 1920, False, 600),
        # Web
        AssetSpec("web/public/favicon.png", 512, 512, False, 256),
        AssetSpec("web/public/favicon-32x32.png", 32, 32, False, 16),
        AssetSpec("web/public/og-image.png", 1200, 630, False, 300),
        # Android notification small icons (white-on-transparent)
        AssetSpec("mobile/android/app/src/main/res/drawable-mdpi/ic_notification.png", 24, 24, True, 8, True),
        AssetSpec("mobile/android/app/src/main/res/drawable-hdpi/ic_notification.png", 36, 36, True, 8, True),
        AssetSpec("mobile/android/app/src/main/res/drawable-xhdpi/ic_notification.png", 48, 48, True, 12, True),
        AssetSpec("mobile/android/app/src/main/res/drawable-xxhdpi/ic_notification.png", 72, 72, True, 16, True),
        AssetSpec("mobile/android/app/src/main/res/drawable-xxxhdpi/ic_notification.png", 96, 96, True, 20, True),
    ]

    # 16 Avatars
    for i in range(16):
        specs.append(AssetSpec(f"mobile/assets/avatars/avatar_{i:02d}.png", 512, 512, False, 100))

    # 25 In-app achievement glyphs + 75 tier variants + 25 canonical store badges
    for key in ACHIEVEMENT_KEYS:
        specs.append(AssetSpec(f"mobile/assets/achievements/{key}.png", 128, 128, True, 24))
        specs.append(AssetSpec(f"design/launch-assets/achievements/store/{key}.png", 512, 512, False, 120))
        for tier in ("bronze", "silver", "gold"):
            specs.append(
                AssetSpec(
                    f"design/launch-assets/achievements/tiers/{tier}/{key}.png",
                    512,
                    512,
                    False,
                    120,
                )
            )

    return specs


def check_spec(root: Path, spec: AssetSpec) -> Tuple[str, Optional[str]]:
    full = root / spec.path
    if not full.exists():
        return ("MISSING", None)

    size_bytes = full.stat().st_size
    size_kb = size_bytes / 1024.0
    errors: List[str] = []

    with Image.open(full) as im:
        w, h = im.size
        if (w, h) != (spec.width, spec.height):
            errors.append(f"size {w}x{h} != {spec.width}x{spec.height}")

        has_alpha_band = "A" in im.getbands() or (
            im.mode == "P" and "transparency" in im.info
        )
        if spec.expect_alpha:
            if not has_alpha_band:
                errors.append(f"expected alpha channel, got mode={im.mode}")
            else:
                rgba = np.array(im.convert("RGBA"))
                min_a = int(rgba[:, :, 3].min())
                max_a = int(rgba[:, :, 3].max())
                if min_a >= 250:
                    errors.append(f"alpha channel has no transparency (min_alpha={min_a})")
                if max_a <= 5:
                    errors.append(f"alpha channel is completely blank (max_alpha={max_a})")
                if spec.white_silhouette:
                    visible = rgba[:, :, 3] > 0
                    if np.any(visible):
                        rgb = rgba[visible][:, :3]
                        if int(rgb.min()) < 255:
                            errors.append(
                                f"notification icon must be pure white RGB(255,255,255), got min={int(rgb.min())}"
                            )
        else:
            if has_alpha_band:
                rgba = np.array(im.convert("RGBA"))
                min_a = int(rgba[:, :, 3].min())
                if min_a < 255:
                    errors.append(f"expected opaque image, found min_alpha={min_a}")

        if size_kb > spec.max_kb:
            errors.append(f"file size {size_kb:.1f} KB > {spec.max_kb} KB")

    if errors:
        return ("FAIL", "; ".join(errors))
    return ("OK", f"{spec.width}x{spec.height}, alpha={'yes' if spec.expect_alpha else 'no'}, {size_kb:.1f} KB")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        type=Path,
        default=Path("."),
        help="Repository root directory",
    )
    parser.add_argument(
        "--fail-on-missing",
        action="store_true",
        help="Exit non-zero if any planned asset is missing",
    )
    args = parser.parse_args()

    ok_count = 0
    fail_count = 0
    missing_paths: List[str] = []

    for spec in build_specs():
        status, detail = check_spec(args.root, spec)
        if status == "OK":
            ok_count += 1
            print(f"[OK]      {spec.path} ({detail})")
        elif status == "FAIL":
            fail_count += 1
            print(f"[FAIL]    {spec.path}: {detail}")
        else:
            missing_paths.append(spec.path)

    print("")
    print(f"Summary: {ok_count} passed, {fail_count} failed, {len(missing_paths)} missing.")
    if missing_paths:
        print("Missing assets (grouped):")
        groups = {
            "Store feature graphic": [p for p in missing_paths if "play_feature_graphic" in p],
            "Avatars": [p for p in missing_paths if "mobile/assets/avatars/" in p],
            "In-app achievement glyphs": [p for p in missing_paths if "mobile/assets/achievements/" in p],
            "Achievement store uploads": [p for p in missing_paths if "achievements/store/" in p],
            "Achievement tier variants": [p for p in missing_paths if "achievements/tiers/" in p],
        }
        for name, items in groups.items():
            if items:
                sample = ", ".join(Path(p).name for p in items[:6])
                more = f" (+{len(items) - 6} more)" if len(items) > 6 else ""
                print(f"  - {name} ({len(items)}): {sample}{more}")

    if fail_count > 0:
        return 1
    if args.fail_on_missing and missing_paths:
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
