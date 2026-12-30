# Cribbage Club — Launch Assets Inventory & Image-Generation Prompts

Source of truth for every launch visual asset, its target size, file path, post-processing pipeline, status, and final Gemini (`gemini-nano-banana-3`) prompt. Conforms to `design/Design Language.md` v1.0 and `plans/launch-assets.md`.

---

## Master Style Preamble

Prepend this preamble verbatim to every generated asset prompt (already expanded into each per-asset prompt below):

> Flat, geometric vector-style illustration for a serious competitive card-game app. Dark warm charcoal background #262421. Primary accent green #81b64c used sparingly and only for one focal element. Muted warm ivory #f0ede8 and #b8b3ac for secondary shapes. Gold #e3aa24 reserved strictly for trophy and skill motifs. No gradients except a subtle vertical darkening, no gloss, no bevels, no drop shadows, no photorealism, no wood textures, no text or letters. Clean geometry on an 8px grid, generous negative space, rounded corners around 8% radius, calm and understated mood — quiet confidence, not celebration.

**Category modifiers:**
- **Avatars (`avatar_00`–`avatar_15`):** omit gradients entirely; add *"Single centered subject on a plain solid flat #262421 background, subject fills ~65% of frame, circular-crop-safe with generous dark margin. No border ring, no frame, no text."*
- **Achievement base glyphs (`first_game`–`puzzle_optimal_10`):** omit gradients and rings; add *"Single centered tier-neutral glyph in warm ivory #f0ede8 and muted warm stone #b8b3ac on a plain solid flat #262421 background for clean background removal, subject fills ~70% of frame. Strictly no border ring, no badge frame, no circle outline around the subject, no text, no letters, no numbers."*
  - Tier recoloring (Bronze `#a97142`, Silver `#b8b3ac`, Gold `#e3aa24`) and distinct geometric tier rings are applied programmatically via `design/launch-assets/build_achievement_tiers.py`.

---

## Status Summary

| Category | Complete | Missing | Notes |
| --- | --- | --- | --- |
| App icon review + derived icons (Play 512, Favicon 512/32, Android `ic_notification`) | 9 / 9 | 0 | Derived deterministically from existing `app_icon.png` and `app_icon_foreground.png` (not AI-generated) |
| Store screenshot backdrops (4 sizes) | 4 / 4 | 0 | Generated via `image-generator` and post-processed to exact store dimensions |
| Web `og-image.png` (1200×630) | 1 / 1 | 0 | Base art generated via `image-generator`; typography composited cleanly in post |
| Google Play feature graphic (1024×500) | 0 / 1 | 1 | Blocked by `gemini-nano-banana-3` quota exhaustion (`HTTP 429 RESOURCE_EXHAUSTED`) |
| Avatars (`avatar_00`–`avatar_15`) | 8 / 16 | 8 | `avatar_02`–`avatar_09` generated, inspected, and integrated; `avatar_00`, `avatar_01`, `avatar_10`–`avatar_15` blocked by quota |
| Achievement glyphs (25 base → 75 tier + 25 store + 25 in-app) | 0 / 25 | 25 | Blocked by quota; `build_achievement_tiers.py` and in-app `AchievementGlyph` integration are committed and tested |
| Tutorial illustrations (2) | Deferred | — | Owned by the parallel `tutorial` branch; prompts recorded below for reference |

Verification script: `design/launch-assets/verify_assets.py` checks exact dimensions, alpha channel compliance, pure-white silhouette compliance for `ic_notification`, and file sizes.

---

## 1. App Icon & Derived Platform Marks (No AI Generation)

### App Icon 48px Review
- **Source:** `mobile/assets/icon/app_icon.png` (1024×1024 RGB), `app_icon_foreground.png` (1024×1024 RGBA), `app_icon_background.png` (1024×1024 RGB).
- **Review result:** Inspected at 48×48 and 96×96 against both light (`#f4f1ec`) and dark (`#262421`) launcher surfaces. The upright green peg (`#81b64c`) descending into the drilled charcoal hole reads clearly at 48px in both contexts with zero visual clutter. **Kept as-is (not regenerated).**
- **Fallback regeneration prompt (only if ever replaced later):**
  > [Master Style Preamble] App icon: a single upright cribbage peg descending into a drilled board hole, centered, bold silhouette readable at 48 pixels, green peg #81b64c, hole suggested by a dark inset circle.

### Derived Assets (All Complete)
| Asset | Path | Size | Format / Alpha | Source |
| --- | --- | --- | --- | --- |
| Google Play hi-res icon | `design/launch-assets/store/play_icon_512.png` | 512×512 | PNG, opaque | LANCZOS downscale of `mobile/assets/icon/app_icon.png` |
| Web favicon (hi-res) | `web/public/favicon.png` | 512×512 | PNG, opaque | LANCZOS downscale of `mobile/assets/icon/app_icon.png` |
| Web favicon (32px) | `web/public/favicon-32x32.png` | 32×32 | PNG, opaque | LANCZOS downscale of `mobile/assets/icon/app_icon.png` |
| Android notification icon (mdpi) | `mobile/android/app/src/main/res/drawable-mdpi/ic_notification.png` | 24×24 | PNG, RGBA white silhouette | Pure `#FFFFFF` silhouette derived from `app_icon_foreground.png` green peg + separated hole ring |
| Android notification icon (hdpi) | `mobile/android/app/src/main/res/drawable-hdpi/ic_notification.png` | 36×36 | PNG, RGBA white silhouette | Same |
| Android notification icon (xhdpi) | `mobile/android/app/src/main/res/drawable-xhdpi/ic_notification.png` | 48×48 | PNG, RGBA white silhouette | Same |
| Android notification icon (xxhdpi) | `mobile/android/app/src/main/res/drawable-xxhdpi/ic_notification.png` | 72×72 | PNG, RGBA white silhouette | Same |
| Android notification icon (xxxhdpi) | `mobile/android/app/src/main/res/drawable-xxxhdpi/ic_notification.png` | 96×96 | PNG, RGBA white silhouette | Same |

---

## 2. Store Listing & Web Marketing Assets

### 2.1 Google Play Feature Graphic (`MISSING — quota exhausted`)
- **Target path:** `design/launch-assets/store/play_feature_graphic_1024x500.png`
- **Target size:** 1024×500 PNG, opaque (generate at 16:9 landscape, cover-crop to 1024×500, snap left charcoal to `#262421`)
- **Prompt:**
  > Flat, geometric vector-style illustration for a serious competitive card-game app. Dark warm charcoal background #262421. Primary accent green #81b64c used sparingly and only for one focal element. Muted warm ivory #f0ede8 and #b8b3ac for secondary shapes. Gold #e3aa24 reserved strictly for trophy and skill motifs. No gradients except a subtle vertical darkening, no gloss, no bevels, no drop shadows, no photorealism, no wood textures, no text or letters. Clean geometry on an 8px grid, generous negative space, rounded corners around 8% radius, calm and understated mood — quiet confidence, not celebration. Wide banner: cribbage board hole grid in deep charcoal #211f1d receding subtly into charcoal across the right side, one upright green cribbage peg #81b64c mid-jump above a drilled hole as the single focal point on the right half, left 45% kept as calm empty dark charcoal space for logo overlay. Strictly no text, no letters, no numbers.

### 2.2 Store Screenshot Backdrop (`COMPLETE`)
- **Exported paths:**
  - `design/launch-assets/store/backdrop_iphone_69_1320x2868.png` (1320×2868 PNG, opaque)
  - `design/launch-assets/store/backdrop_iphone_65_1284x2778.png` (1284×2778 PNG, opaque)
  - `design/launch-assets/store/backdrop_ipad_13_2064x2752.png` (2064×2752 PNG, opaque)
  - `design/launch-assets/store/backdrop_play_phone_1080x1920.png` (1080×1920 PNG, opaque)
- **Post-processing:** Color-aligned upper charcoal to `#262421`, denoised JPEG grain, aspect-fitted per target size preserving upper caption space, palette-quantized (24 colors) for compact git storage.
- **Final chosen prompt:**
  > Flat, geometric vector-style illustration for a serious competitive card-game app. Dark warm charcoal background #262421. Primary accent green #81b64c used sparingly and only for one focal element. Muted warm ivory #f0ede8 and #b8b3ac for secondary shapes. Gold #e3aa24 reserved strictly for trophy and skill motifs. No gradients except a subtle vertical darkening, no gloss, no bevels, no drop shadows, no photorealism, no wood textures, no text or letters. Clean geometry on an 8px grid, generous negative space, rounded corners around 8% radius, calm and understated mood — quiet confidence, not celebration. Abstract minimal portrait backdrop for app store screenshot framing: dark warm charcoal #262421 with a subtle vertical darkening toward the bottom, overlaid with a very faint, orderly geometric cribbage board-hole dot grid in #211f1d and subtle #2e2b28 rim lines, leaving calm open space at the top for captions. No pegs, no cards, no borders, no text, no letters.

### 2.3 Web Social Card / OG Image (`COMPLETE`)
- **Exported path:** `web/public/og-image.png` (1200×630 PNG, opaque, 33.8 KB)
- **Post-processing:** Background snapped to `#262421`, cropped to exact 1200×630, typography composited in post (never AI-generated): uppercase kicker `COMPETITIVE ONLINE CRIBBAGE` (`#9c968e`), headline `Cribbage Club` (`#f0ede8`), `#81b64c` accent rule, and two-line subtitle `Play rated games, practice offline AI, / solve daily puzzles, and analyze every discard.` (`#b8b3ac`).
- **Final chosen base prompt:**
  > Flat, geometric vector-style illustration for a serious competitive card-game app. Dark warm charcoal background #262421. Primary accent green #81b64c used sparingly and only for one focal element. Muted warm ivory #f0ede8 and #b8b3ac for secondary shapes. Gold #e3aa24 reserved strictly for trophy and skill motifs. No gradients except a subtle vertical darkening, no gloss, no bevels, no drop shadows, no photorealism, no wood textures, no text or letters. Clean geometry on an 8px grid, generous negative space, rounded corners around 8% radius, calm and understated mood — quiet confidence, not celebration. Wide social card: on the left third, a clean upright green cribbage peg #81b64c standing in a dark drilled board hole #211f1d (minimalist geometric peg-in-hole emblem) set over a faint geometric cribbage board-hole dot grid; the right 60% is calm, empty warm charcoal #262421 negative space reserved for a headline added later. Strictly no text, no letters, no numbers, no logos.

---

## 3. Avatars — 16 Profile Marks (`avatar_00`–`avatar_15`)

- **Target path:** `mobile/assets/avatars/avatar_XX.png`
- **Target size:** 512×512 PNG, opaque `#262421` background, subject centered at ~70% of frame (circular-crop-safe inside center 80%), 64-color adaptive PNG quantization (~12–44 KB each).
- **Shared prefix for all 16 avatar prompts:**
  > Flat, geometric vector-style illustration for a serious competitive card-game app. Dark warm charcoal background #262421. Primary accent green #81b64c used sparingly and only for one focal element. Muted warm ivory #f0ede8 and #b8b3ac for secondary shapes. No gradients, no gloss, no bevels, no drop shadows, no photorealism, no wood textures, no text or letters. Clean geometry on an 8px grid, generous negative space, rounded corners around 8% radius, calm and understated mood — quiet confidence, not celebration. Single centered subject on a plain solid flat #262421 background, subject fills ~65% of frame, circular-crop-safe with generous dark margin.

| Index | File | Family | Status | Subject Prompt (appended to Shared Prefix) |
| --- | --- | --- | --- | --- |
| 0 | `avatar_00.png` | Suits | `MISSING (quota)` | Circular profile avatar mark: bold minimalist geometric club playing-card suit symbol in warm ivory #f0ede8 with one crisp horizontal accent green #81b64c line across the base stem. No border ring, no frame, no text. |
| 1 | `avatar_01.png` | Suits | `MISSING (quota)` | Circular profile avatar mark: bold minimalist geometric spade playing-card suit symbol in warm ivory #f0ede8 with one crisp vertical accent green #81b64c line through the lower stem. No border ring, no frame, no text. |
| 2 | `avatar_02.png` | Suits | `COMPLETE` | *(Uses muted card-red #c0392b for the heart shape)* Circular profile avatar mark: bold minimalist geometric heart playing-card suit symbol in muted card-red #c0392b with one crisp diagonal accent green #81b64c line cutting cleanly across the lower right edge. No border ring, no frame, no text. |
| 3 | `avatar_03.png` | Suits | `COMPLETE` | *(Uses muted card-red #c0392b for the diamond shape)* Circular profile avatar mark: bold minimalist geometric diamond playing-card suit symbol in muted card-red #c0392b with one crisp accent green #81b64c line parallel to its lower-right facet. No border ring, no frame, no text. |
| 4 | `avatar_04.png` | Pegs & Board | `COMPLETE` | Circular profile avatar mark: a single upright minimalist geometric cribbage peg in accent green #81b64c standing cleanly above a flat warm ivory #b8b3ac elliptical hole outline. No border ring, no frame, no text. |
| 5 | `avatar_05.png` | Pegs & Board | `COMPLETE` | Circular profile avatar mark: two minimalist geometric cribbage pegs crossed cleanly in an X, one in warm ivory #f0ede8 and the front one in accent green #81b64c. No border ring, no frame, no text. |
| 6 | `avatar_06.png` | Pegs & Board | `COMPLETE` | Circular profile avatar mark: a crisp equilateral triangle formed by ten circular cribbage board holes (four rows: 1, 2, 3, 4 dots) rendered as muted warm ivory #b8b3ac rings, with the single top apex hole filled solid accent green #81b64c. No border ring, no frame, no text. |
| 7 | `avatar_07.png` | Pegs & Board | `COMPLETE` | *(Includes gold #e3aa24 for the 121 skill finish hole)* Circular profile avatar mark: the final cribbage finish hole — a bold dark hole circle ringed in crisp gold #e3aa24 with a smaller green #81b64c peg dot centered inside and two short parallel arcs of muted warm ivory #b8b3ac board holes leading toward it. Strictly no numbers, no text, no letters. |
| 8 | `avatar_08.png` | Card Figures | `COMPLETE` | Circular profile avatar mark: abstract geometric Jack court-card bust silhouette built purely from clean rectangles, semicircles, and a minimalist page cap with a small accent green #81b64c feather plume in warm ivory #f0ede8 and #b8b3ac. Strictly no face, no eyes, no mouth, no letters, no text, no border ring. |
| 9 | `avatar_09.png` | Card Figures | `COMPLETE` | Circular profile avatar mark: abstract geometric Queen court-card bust silhouette built purely from clean rounded rectangles, a smooth circle head, and a minimalist curved coronet with one accent green #81b64c diamond jewel in warm ivory #f0ede8 and #b8b3ac. Strictly no face, no eyes, no mouth, no letters, no text, no border ring. |
| 10 | `avatar_10.png` | Card Figures | `MISSING (quota)` | Circular profile avatar mark: abstract geometric King court-card bust silhouette built purely from clean rectangles, a smooth circle head, and a minimalist three-point flat crown with one horizontal accent green #81b64c band in warm ivory #f0ede8 and #b8b3ac. Strictly no face, no eyes, no mouth, no letters, no text, no border ring. |
| 11 | `avatar_11.png` | Card Figures | `MISSING (quota)` | Circular profile avatar mark: abstract geometric Joker court-card bust silhouette built purely from clean triangles, semicircles, and a minimalist three-tip jester cap with one accent green #81b64c tip circle in warm ivory #f0ede8 and #b8b3ac. Strictly no face, no eyes, no mouth, no letters, no text, no border ring. |
| 12 | `avatar_12.png` | Quiet Objects | `MISSING (quota)` | Circular profile avatar mark: minimalist flat geometric anchor silhouette in warm ivory #f0ede8 and #b8b3ac with the top ring highlighted in accent green #81b64c. No border ring, no frame, no text. |
| 13 | `avatar_13.png` | Quiet Objects | `MISSING (quota)` | Circular profile avatar mark: minimalist flat geometric compass dial in warm ivory #f0ede8 and #b8b3ac with the north pointer triangle in accent green #81b64c. No border ring, no frame, no text, no N/E/S/W letters. |
| 14 | `avatar_14.png` | Quiet Objects | `MISSING (quota)` | Circular profile avatar mark: minimalist flat geometric architectural lantern silhouette in warm ivory #f0ede8 and #b8b3ac with a single calm geometric diamond flame in accent green #81b64c at its center. No border ring, no frame, no text. |
| 15 | `avatar_15.png` | Quiet Objects | `MISSING (quota)` | Circular profile avatar mark: minimalist flat geometric eight-point north star in warm ivory #f0ede8 and #b8b3ac with a small accent green #81b64c diamond at its center. No border ring, no frame, no text. |

---

## 4. Achievement Glyphs — 25 Base Generations (`MISSING — quota exhausted`)

- **Base input directory:** `design/launch-assets/achievements/base/<key_lower>.png` (or `.jpg`), 1024×1024 square, tier-neutral ivory on solid `#262421`.
- **Automated build pipeline:** Run `python3 design/launch-assets/build_achievement_tiers.py --strict` once all 25 base glyphs are saved. This generates:
  - 75 store tier variants: `design/launch-assets/achievements/tiers/{bronze,silver,gold}/<key_lower>.png` (512×512 PNG, opaque `#262421`, with distinct non-color-only geometric rings: single ring for Bronze `#a97142`, bold ring + hairline + 4 cardinal ticks for Silver `#b8b3ac`, double concentric ring + 4 cardinal diamond pips for Gold `#e3aa24`).
  - 25 canonical store uploads matching each achievement's assigned tier in `Achievement.kt`: `design/launch-assets/achievements/store/<key_lower>.png` (512×512 PNG).
  - 25 trimmed in-app transparent glyphs: `mobile/assets/achievements/<key_lower>.png` (128×128 RGBA white-on-transparent for theme-adaptive `BlendMode.srcIn` tinting). Remember to add `- assets/achievements/` under `flutter: assets:` in `mobile/pubspec.yaml` when the directory is populated.
- **Shared prefix for all 25 achievement base prompts:**
  > Flat, geometric vector-style illustration for a serious competitive card-game app. Dark warm charcoal background #262421. Muted warm ivory #f0ede8 and #b8b3ac for shapes. No gradients, no gloss, no bevels, no drop shadows, no photorealism, no wood textures, no text or letters. Clean geometry on an 8px grid, generous negative space, rounded corners around 8% radius, calm and understated mood — quiet confidence, not celebration. Single centered subject on a plain solid flat #262421 background for clean background removal, subject fills ~70% of frame. Strictly no outer badge ring, no frame, no border circle, no letters, no numbers. Badge glyph:

| # | Key | Display Name | Canonical Tier | Status | Subject Prompt (appended to Shared Prefix) |
| --- | --- | --- | --- | --- | --- |
| 1 | `FIRST_GAME` | Welcome to the Club | BRONZE | `MISSING (quota)` | an open club door formed from a minimalist geometric playing-card club symbol with a crisp doorway cutout in warm ivory #f0ede8 and #b8b3ac. |
| 2 | `FIRST_WIN` | On the Board | BRONZE | `MISSING (quota)` | a single upright geometric cribbage peg standing in the first hole of a short minimalist horizontal board track in warm ivory #f0ede8 and #b8b3ac. |
| 3 | `WINS_10` | Regular | BRONZE | `MISSING (quota)` | ten identical minimalist flat geometric cribbage pegs neatly arranged in two tidy parallel rows of five in warm ivory #f0ede8 and #b8b3ac. |
| 4 | `WINS_50` | Club Veteran | SILVER | `MISSING (quota)` | a bold minimalist playing-card club suit symbol framed symmetrically by two clean geometric laurel branches in warm ivory #f0ede8 and #b8b3ac. |
| 5 | `WINS_100` | Centurion | GOLD | `MISSING (quota)` | a clean crescent arc shaped like an open C formed entirely out of evenly spaced circular cribbage board holes in warm ivory #f0ede8 and #b8b3ac. |
| 6 | `STREAK_5` | Hot Streak | SILVER | `MISSING (quota)` | five geometric cribbage pegs aligned horizontally with a subtle crisp geometric ember-orange #e2833f speed trail line behind them, pegs in warm ivory #f0ede8. |
| 7 | `STREAK_10` | Unstoppable | GOLD | `MISSING (quota)` | an unbroken diagonal line of crisp geometric cribbage pegs ascending steadily from lower-left to upper-right in warm ivory #f0ede8 and #b8b3ac. |
| 8 | `BEAT_AI_MEDIUM` | Worthy Opponent | BRONZE | `MISSING (quota)` | a minimalist geometric handshake emblem formed from two overlapping angled playing-card shapes meeting cleanly at the center in warm ivory #f0ede8 and #b8b3ac. |
| 9 | `BEAT_AI_HARD` | Machine Breaker | SILVER | `MISSING (quota)` | a minimalist geometric playing card patterned with clean circuit-trace lines split neatly into two halves by a sharp diagonal crack in warm ivory #f0ede8 and #b8b3ac. |
| 10 | `SKUNK` | Skunked! | SILVER | `MISSING (quota)` | a calm minimalist geometric side-profile skunk silhouette built from clean arcs and rectangles in muted stone #b8b3ac with one bold bright warm ivory #f0ede8 stripe along its back and tail. |
| 11 | `DOUBLE_SKUNK` | Double Skunk | GOLD | `MISSING (quota)` | a calm minimalist geometric side-profile skunk silhouette built from clean arcs and rectangles in muted stone #b8b3ac with two parallel bold warm ivory #f0ede8 stripes along its back and tail. |
| 12 | `SKUNK_AI_HARD` | Humbled the Machine | GOLD | `MISSING (quota)` | a minimalist geometric side-profile skunk silhouette in warm ivory #f0ede8 centered cleanly over a subtle geometric circuit-node grid in muted stone #b8b3ac. |
| 13 | `COMEBACK` | The Comeback | GOLD | `MISSING (quota)` | a clean geometric pegging path line dipping low on the left then rising steeply in a smooth arc to a bold highlighted final board hole on the upper right in warm ivory #f0ede8 and #b8b3ac. |
| 14 | `HAND_20` | Twenty Club | SILVER | `MISSING (quota)` | a clean geometric fan of four minimalist blank playing cards with a neat 4x5 grid cluster of twenty small score pip dots below in warm ivory #f0ede8 and #b8b3ac. Strictly no numbers or text. |
| 15 | `HAND_24` | Twenty-Four Karat | GOLD | `MISSING (quota)` | a clean geometric fan of four minimalist blank playing cards accented by a crisp geometric gold #e3aa24 trapezoid ingot bar at the lower corner, cards in warm ivory #f0ede8 and #b8b3ac. |
| 16 | `HAND_29` | The Perfect Hand | GOLD | `MISSING (quota)` | four minimalist geometric playing cards fanned symmetrically around a centered fifth card, marked purely with abstract five-dot die-pip patterns and a minimal crown pip on one card in warm ivory #f0ede8 and #b8b3ac. Strictly no numbers or letters. |
| 17 | `CRIB_12` | Golden Crib | SILVER | `MISSING (quota)` | a neat pair of overlapping face-down minimalist geometric playing cards resting above a crisp horizontal gold #e3aa24 accent bar in warm ivory #f0ede8 and #b8b3ac. |
| 18 | `HIS_HEELS` | His Heels | BRONZE | `MISSING (quota)` | a single upright minimalist geometric court card silhouette crowned at top with a clean geometric boot-heel silhouette tucked neatly at its lower base in warm ivory #f0ede8 and #b8b3ac. Strictly no letters or numbers. |
| 19 | `PEG_31` | Thirty-One | BRONZE | `MISSING (quota)` | a bold minimalist semi-circular counting gauge arc made of clean geometric segments terminating at a crisp circular endpoint dot in warm ivory #f0ede8 and #b8b3ac. Strictly no numbers. |
| 20 | `PEG_12_ROUND` | Pegging Machine | GOLD | `MISSING (quota)` | a clean minimalist mechanical gear wheel whose outer teeth are stylized geometric cribbage peg heads arranged radially in warm ivory #f0ede8 and #b8b3ac. |
| 21 | `FIRST_ONLINE_WIN` | People Person | BRONZE | `MISSING (quota)` | two clean minimalist circular player tokens on opposite sides linked smoothly by a curved dotted cribbage board track in warm ivory #f0ede8 and #b8b3ac. |
| 22 | `RATING_1600` | Sixteen Hundred | GOLD | `MISSING (quota)` | a clean upward geometric rating chart line breaking decisively upward through a crisp horizontal gold #e3aa24 threshold line, line in warm ivory #f0ede8. Strictly no numbers or axis labels. |
| 23 | `FRIEND_ADDED` | Making Friends | BRONZE | `MISSING (quota)` | two overlapping minimalist rounded-square avatar tiles side by side, one in warm ivory #f0ede8 and one in muted stone #b8b3ac, joined by clean negative-space overlap. |
| 24 | `PUZZLE_FIRST` | Daily Habit | BRONZE | `MISSING (quota)` | a single minimalist geometric playing card whose silhouette incorporates one clean interlocking jigsaw puzzle tab on its right edge in warm ivory #f0ede8 and #b8b3ac. |
| 25 | `PUZZLE_OPTIMAL_10` | Optimizer | SILVER | `MISSING (quota)` | a crisp minimalist concentric target reticle with a bold geometric playing-card diamond symbol centered precisely at the bullseye in warm ivory #f0ede8 and #b8b3ac. |

---

## 5. Deferred In-App Illustrations (Owned by Parallel Branches)

Recorded for completeness from `plans/launch-assets.md` §5; not generated in this branch because the tutorial is being built in a separate checkout.

- **Tutorial board illustration (Lesson 1):**
  > [Master Style Preamble] A full cribbage board seen from above as flat geometry: three lanes of drilled holes, start and finish marked without text, one green #81b64c and one warm ivory #f0ede8 peg mid-race, the 121 hole ringed in gold #e3aa24.
- **Tutorial completion artwork:**
  > [Master Style Preamble] A finished cribbage board seen from above as flat geometry with the green #81b64c peg seated in the final gold-ringed #e3aa24 finish hole, understated and calm.
- **Empty states:** Keep the existing quiet `CcMessage` text-only treatment per `plans/launch-assets.md` recommendation.
