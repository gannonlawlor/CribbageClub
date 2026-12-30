# Cribbage Club — App Store & Google Play Listing

Voice follows `design/Design Language.md` §8: confident, understated, factual, specific, and zero exclamation points. Copy describes only features present in the current codebase (no mention of the in-progress tutorial, notification center, or account recovery, and no invented ratings, reviews, awards, player counts, or URLs).

---

## 1. Apple App Store (iOS / iPadOS)

### App Name (max 30 chars)
```text
Cribbage Club
```
- **Character count:** `13 / 30`

### Subtitle (max 30 chars)
```text
Rated Cribbage & Analysis
```
- **Character count:** `25 / 30`

### Promotional Text (max 170 chars)
```text
Play rated online cribbage, practice offline against three engine strengths, solve five daily discard puzzles, and inspect every discard across all 46 cut cards.
```
- **Character count:** `161 / 170`

### Keywords (max 100 chars, comma-separated, no spaces after commas)
```text
cribbage,card game,pegging,crib,multiplayer,puzzles,glicko,rating,analysis,offline,ai,board,classic
```
- **Character count:** `99 / 100`
- Notes: omits words already in the App Name and Subtitle (`club`, `rated`) so those characters aren't wasted.

### Categories
- **Primary:** Games → Card
- **Secondary:** Games → Board

### App Store Description (max 4000 chars)
```text
Cribbage Club is a quiet, competitive home for classic two-player cribbage. Play rated matches online, test your discards against a local engine offline, and study every hand after the final peg.

PLAY ONLINE OR OFFLINE
- Quick Match: jump into rated multiplayer games with Glicko-2 ratings and a global leaderboard.
- Play a Friend: create a private table with a shareable invite code, join by code, browse open public lobbies, or challenge someone directly from your friends list.
- Time Controls: choose from Blitz, Rapid, Casual, or Unlimited turn timers with per-player time banks.
- Offline AI: play anytime without a connection against Easy, Medium, or Hard engine opponents running locally on your device. Completed offline games sync to your account history when you sign in.

ANALYZE EVERY DISCARD
- Post-Game Analysis: review finished games hand by hand and compare your actual discard against all 15 possible four-card keeps evaluated across every remaining cut card.
- Full Replay Mode: step forward and back through deals, discards, cuts, pegging sequences, and hand counts on the same board you played on.

DAILY & PRACTICE PUZZLES
- Daily Challenge: solve a curated five-hand discard puzzle set each day and build your daily streak.
- Practice Mode: drill unlimited random six-card hands with instant ranked keep breakdowns, expected-point math, and plain-language explanations.
- Play your way: switch between choosing the two cards to discard or the four cards to keep.

TRACK YOUR RECORD
- Profiles & Stats: follow your Glicko-2 rating, win streaks, highest game score, head-to-head records, and separate win/loss splits against humans and the engine.
- 25 Achievements: unlock bronze, silver, and gold milestones spanning big hands, skunks, comebacks, pegging rounds, rating thresholds, and daily puzzles, mirrored to Game Center.
- Flexible Accounts: start playing right away as a guest, or create a username and password to keep your rating, friends, and game history across devices.

BUILT FOR READABILITY
- High-contrast corner-index cards designed to stay clear at a glance, a clean flat cribbage board with a gold-ringed 121 hole, and a prominent live pegging count.
- Dark and light themes, adjustable animation speed, sound and haptic controls, and optional auto-play settings for forced moves.
```
- **Character count:** `2,322 / 4,000`

### What's New (Version 1.0)
```text
Initial release of Cribbage Club.

- Rated online Quick Match, private invite-code lobbies, public lobby browser, and friend challenges
- Offline AI play across Easy, Medium, and Hard engine levels with automatic game-history sync
- Post-game discard analysis across all 15 keeps and full move-by-move replay mode
- Five-hand daily discard puzzles, unlimited practice puzzles, and keep breakdowns
- Player profiles, head-to-head records, leaderboard, 25 achievements with Game Center support, and dark or light themes
```
- **Character count:** `517 / 4,000`

---

## 2. Google Play Store (Android)

### App Name (max 30 chars)
```text
Cribbage Club
```
- **Character count:** `13 / 30`

### Short Description (max 80 chars)
```text
Play rated cribbage online, practice offline AI, solve puzzles, analyze hands.
```
- **Character count:** `78 / 80`

### Full Description (max 4000 chars)
```text
Cribbage Club brings focused, competitive two-player cribbage to Android. Play rated matches against other players, practice offline against a built-in engine, solve daily discard puzzles, and analyze every hand once the game ends.

ONLINE MULTIPLAYER & FRIENDS
- Quick Match pairs you into rated games tracked by a Glicko-2 rating system and global leaderboard.
- Play a friend with a private invite code, join open public lobbies, or send direct challenges from your friends list.
- Selectable Blitz, Rapid, Casual, and Unlimited time controls keep games moving at your pace.
- Receive offline push notifications for incoming friend requests, challenges, matched games, and unlocked achievements.

OFFLINE ENGINE PLAY
- Play full games to 121 anywhere against Easy, Medium, or Hard AI opponents powered by a local Rust cribbage engine.
- Local games save automatically and sync to your account history when you sign in.

DISCARD ANALYSIS & REPLAY
- Inspect every discard from finished games ranked against all 15 possible keeps across every cut card.
- Step through completed games move by move in Replay Mode to review pegging decisions, cuts, and hand counts.

DAILY & PRACTICE PUZZLES
- Complete five daily discard puzzles and track your solving streak.
- Train with unlimited Practice Puzzles featuring expected-value rankings and clear scoring breakdowns.
- Configure puzzles to ask for either the two cards to throw or the four cards to keep.

STATS, ACHIEVEMENTS & CLEAN DESIGN
- Track your rating, win streaks, highest game score, head-to-head history, and separate records versus humans and the engine.
- Earn 25 bronze, silver, and gold achievements across gameplay, rating, and puzzle milestones, with Google Play Games support.
- Start immediately as a guest or register a username and password to carry your profile and history across devices.
- Designed for clarity with corner-index cards, a prominent live pegging count, dark and light themes, configurable animation speed, and sound and haptics toggles.
```
- **Character count:** `2,022 / 4,000`

### Category & Tags
- **Category:** Games → Card
- **Suggested Play Tags:** Card, Cribbage, Classic card, Multiplayer, Offline, Casual, Competitive

### Release Notes (max 500 chars)
```text
Initial launch of Cribbage Club:
- Rated Quick Match, private invite lobbies, public lobbies, and friend challenges
- Offline AI (Easy, Medium, Hard) powered by a local engine
- Post-game discard analysis across all 15 keeps and full replay mode
- Daily 5-hand puzzles and unlimited practice puzzles with breakdowns
- Profiles, head-to-head stats, leaderboard, 25 achievements, and dark/light themes
```
- **Character count:** `399 / 500`

---

## 3. Store Screenshots — Captions, Order & Framing Specification

> Final store screenshots must be captured from the real running app after the parallel feature branches merge — never AI-generated or mocked up. Use the prepared backdrop files in `design/launch-assets/store/` behind real device captures.

### Prepared Backdrop Files
| Target | Resolution | File |
| --- | --- | --- |
| App Store 6.9" iPhone | 1320×2868 | `design/launch-assets/store/backdrop_iphone_69_1320x2868.png` |
| App Store 6.5" iPhone | 1284×2778 | `design/launch-assets/store/backdrop_iphone_65_1284x2778.png` |
| App Store 13" iPad | 2064×2752 | `design/launch-assets/store/backdrop_ipad_13_2064x2752.png` |
| Google Play Phone | 1080×1920 | `design/launch-assets/store/backdrop_play_phone_1080x1920.png` |

### Screenshot Order & Captions (6 frames)
All captions use Design Language v1.0 voice: concise, factual, zero exclamation points.

| Order | Screen to Capture (Real App) | Headline (44–56pt Bold, `#f0ede8`) | Subcaption (22–26pt Regular, `#b8b3ac`) |
| --- | --- | --- | --- |
| 1 | Live gameplay mid-pegging (dark theme, prominent count, active pegs, clean score popup) | `Play rated cribbage.` | `Real-time multiplayer with Glicko-2 ratings and clear scoring.` |
| 2 | Post-game discard analysis screen showing ranked keeps + expected points | `Analyze every discard.` | `Compare your throw against all 15 keeps across every cut card.` |
| 3 | Daily 5-hand puzzle result / keep breakdown screen | `Sharpen your game daily.` | `Five daily discard puzzles plus unlimited practice hands.` |
| 4 | Play tab / Home screen showing Quick Match, offline AI difficulty selector, and Play a Friend | `Online or offline.` | `Quick Match, private invite codes, and three local AI levels.` |
| 5 | Replay Mode mid-round showing step controls and full cribbage board | `Review every peg and count.` | `Step through finished games move by move on the live board.` |
| 6 | My Profile screen showing rating, win/loss splits, and achievement grid | `Track your progress.` | `Ratings, head-to-head stats, leaderboard, and 25 achievements.` |

### Framing Specification
- **Canvas:** Use the exact resolution backdrop PNG for each store slot. Keep the top ~26% uncluttered over `#262421` charcoal for captions; the subtle geometric cribbage track sits behind the lower device frame.
- **Typography:** System sans-serif (`SF Pro Display` / `Roboto` / `Helvetica Neue`), centered or left-aligned consistently across all 6 slides (recommended: centered, `max-width: 82%` of canvas width).
  - Headline: `#f0ede8`, weight 700, tracking `-0.02em`, top inset `~6.5%` of canvas height.
  - Accent rule (optional, 1st slide or all slides): `48px × 4px` pill in `#81b64c`, `14px` below headline.
  - Subcaption: `#b8b3ac`, weight 400, line-height `1.35`, `16px` below headline/rule.
- **Device frame:** Clean minimal bezel in `#1a1816` with `1px` outer hairline `rgba(255,255,255,0.12)` and subtle grounded shadow `0 24px 64px rgba(0,0,0,0.45)`. Device width `~78%` of portrait phone canvas (`~72%` on iPad), vertically anchored so the top bezel starts around `27%` of canvas height and extends cleanly to `~96%` (or crops cleanly at the bottom edge with `0` bottom gap for tall screens).
- **Capture checklist:** Clean status bar (`9:41`, full signal/battery, no debug banner), dark theme primary (optionally capture frame 4 or 6 in light theme if showcasing theme switching), realistic non-test usernames, no dev overlay.

---

## 4. Draft Privacy Labels (Grounded in Current Code)

Every answer below is derived directly from what `mobile/` and `src/` currently collect and store. The owner must review and confirm each answer in App Store Connect (App Privacy) and Google Play Console (Data Safety) before submission, especially if any third-party SDKs or endpoints change before release.

### Data Collected Today (with Source Citations)

| Data Type | What Is Collected | Linked to Identity? | Used for Tracking? | Purpose | Code Citations |
| --- | --- | --- | --- | --- | --- |
| **User ID / Account Identifiers** | Server-generated UUID `userId`, chosen `username`, optional `displayName`, guest flag | Yes | No | App Functionality (auth, multiplayer identity, profiles, leaderboards) | `src/main/kotlin/com/jackabee/cribbageclubserver/entity/UserEntity.kt`, `src/main/kotlin/com/jackabee/cribbageclubserver/controller/AuthController.kt`, `src/main/resources/db/migration/V1__initial_schema.sql`, `mobile/lib/core/auth/auth_service.dart` |
| **Account Credentials** | Password sent during register/login/upgrade and stored hashed (`passwordHash`) on server; JWT token cached locally in `SharedPreferences` | Yes | No | App Functionality (account authentication) | `mobile/lib/core/api/rest_client.dart` (`register`, `login`, `upgrade`), `src/main/kotlin/com/jackabee/cribbageclubserver/entity/UserEntity.kt`, `mobile/lib/core/auth/auth_service.dart` |
| **Email Address** | Email given at sign-up, guest upgrade or in Settings, plus when it was verified. One-time codes are stored hashed | Yes | No | App Functionality (password and username recovery) | `src/main/resources/db/migration/V15__account_recovery.sql`, `src/main/kotlin/com/jackabee/cribbageclubserver/service/AccountRecoveryService.kt`, `mobile/lib/features/settings/screens/email_settings_screen.dart` |
| **Device / Push Token** | Firebase Cloud Messaging (FCM) device token + platform (`IOS`/`ANDROID`), registered via `POST /api/device-tokens` and removed via `DELETE /api/device-tokens` on sign-out | Yes (`user_id` FK in `device_tokens`) | No | App Functionality (offline push notifications for friend requests, challenges, matched games, achievements) | `mobile/lib/core/services/push_notification_service.dart`, `src/main/kotlin/com/jackabee/cribbageclubserver/controller/DeviceTokenController.kt`, `src/main/kotlin/com/jackabee/cribbageclubserver/entity/DeviceTokenEntity.kt`, `src/main/resources/db/migration/V10__device_tokens.sql` |
| **Gameplay & Social Content** | Active/completed game moves and scores, uploaded local AI games, discard analysis cache, daily puzzle solves, ratings and stats, friendships, challenges, lobby titles, achievement unlocks/progress | Yes | No | App Functionality (gameplay, stats, history, social play, achievements) | `mobile/lib/core/services/game_upload_service.dart`, `mobile/lib/core/services/achievement_service.dart`, `src/main/resources/db/migration/V1__initial_schema.sql` through `V14__game_rating_history.sql` |
| **Platform Gaming Identity (Optional)** | Best-effort sign-in to Apple Game Center / Google Play Games via `games_services` to mirror achievement unlocks | Managed by Apple / Google | No | App Functionality (platform achievement mirroring) | `mobile/pubspec.yaml` (`games_services`), `mobile/lib/core/services/platform_achievements.dart` |

### Data Explicitly NOT Collected Today
- **No Other Contact Info:** No phone number, physical address or contacts list is requested or stored. Email is collected (see the table above).
- **No Analytics or Crash SDKs:** `mobile/pubspec.yaml` includes `firebase_core` and `firebase_messaging` only (guarded by `mobile/lib/core/services/firebase_availability.dart`). No Firebase Analytics, Crashlytics, Sentry, or ad SDKs are present.
- **No Cross-App Tracking or Ad IDs:** No IDFA/AAID collection, no ad networks, no `NSUserTrackingUsageDescription` in `mobile/ios/Runner/Info.plist`.
- **No Sensitive Device Permissions:** `mobile/ios/Runner/Info.plist` and `mobile/android/app/src/main/AndroidManifest.xml` request no location, camera, microphone, contacts, photos, or health data.
- **Encryption:** `mobile/ios/Runner/Info.plist` sets `ITSAppUsesNonExemptEncryption` to `false` (standard HTTPS/TLS transport encryption only).
- **Local-Only Preferences:** App settings (`mobile/lib/core/services/settings_service.dart`), pending offline games before login (`local_game_history_service.dart`), analysis cache (`analysis_cache_service.dart`), daily puzzle local state (`puzzle_persistence.dart`), and celebrated achievement keys (`achievement_service.dart`) stay on-device in `SharedPreferences`.

### Suggested Apple App Privacy Selections
- **Do you or your third-party partners collect data from this app?** Yes.
- **Data categories to declare (all under "Data Linked to You" → "App Functionality"; "Data Used to Track You" = None):**
  - **Contact Info → Email Address** (account recovery)
  - **Identifiers → User ID** (username, display name, server user ID)
  - **Identifiers → Device ID** (FCM push token linked to user ID for notifications; also review Apple's Firebase Messaging guidance)
  - **User Content → Gameplay Content** (game histories, stats, ratings, puzzles, achievements, friend graph)
  - *(Verify with Apple's current Firebase SDK privacy manifest guidance whether FCM installation/diagnostic data requires declaring "Product Interaction" or "Diagnostics → Other Diagnostic Data" as Not Linked to You.)*

### Suggested Google Play Data Safety Selections
- **Does your app collect or share any of the required user data types?** Collects: Yes. Shares with third parties: Review Firebase Cloud Messaging handling (FCM token transit to Google FCM for push delivery) and Game Center / Play Games mirroring.
- **Is all user data encrypted in transit?** Yes (verify production API & WebSocket run strictly over HTTPS/WSS before checking Yes).
- **Do you provide a way for users to request that their data be deleted?** Yes, in the app: Settings → Delete account (`DELETE /api/auth/me`). **Owner action required:** Google Play also needs a public web page for deletion requests, which does not exist yet. Games against other people are kept without the player's name; the privacy policy must say so, and must cover server logs and backups.
- **Data types:**
  - **Personal info → Email address** (Collected, Account management)
  - **Personal info → User IDs** (Collected, Account management & App functionality, Optional only if playing offline/guest without registering — mark Required if online features need a user ID)
  - **App activity → Other actions / In-game data** (Collected, App functionality: games, ratings, puzzles, achievements)
  - **Device or other IDs** (Collected, App functionality: FCM push token)

---

## 5. Owner Action Checklist (Must Supply Before Submission)

1. **Privacy Policy URL:** Required by both App Store Connect and Google Play Console (must match the final privacy label and cover email addresses, the email provider, server logs and backups).
2. **Support URL** (required by App Store Connect) and optional **Marketing URL**.
3. **Account & Data Deletion URL:** In-app deletion is built, which covers Apple. Google Play also needs a public deletion page.
4. **Age Rating Questionnaire Answers:** Complete Apple's Age Rating form and Google Play's IARC questionnaire. Based on current code: classic card game, no real-money gambling, no simulated casino/betting mechanics, no loot boxes/IAP, no free-text in-game chat (only usernames, friend requests, and lobby titles).
5. **Privacy Label Confirmation:** Confirm the draft Apple App Privacy and Google Play Data Safety answers above against the final merged release build (especially after the account-recovery branch merges and after verifying the exact Firebase SDK versions' privacy manifests).
6. **Production Web Origin:** Prepend the live `https://...` origin to `og:image` and `twitter:image` (and add `og:url`) in `web/index.html` once the production domain is finalized, because social crawlers require absolute URLs.
7. **Console Credentials & Signing:**
   - Android release keystore + signing config in `mobile/android/app/build.gradle.kts` (currently debug-signed placeholder).
   - Google Play Games Services Android achievement IDs in `mobile/lib/core/services/platform_achievements.dart` + `games-ids.xml`.
   - Apple App Store Connect Game Center achievement entries (`cc_first_game` … `cc_puzzle_optimal_10`) and `Runner.entitlements`.
8. **Remaining Launch Art (blocked by image-generation quota in this run):** Generate the Play feature graphic, remaining 8 avatars, and 25 achievement base glyphs using the finalized prompts in `design/launch-assets/PROMPTS.md`, then run `design/launch-assets/build_achievement_tiers.py` and `design/launch-assets/verify_assets.py --fail-on-missing`.
9. **Final Store Screenshots:** Capture the 6 screens listed in Section 3 from the real merged app on iPhone 6.9", iPhone 6.5", iPad 13" (if shipping iPad), and Android phone, and frame them on the prepared backdrops in `design/launch-assets/store/`.
