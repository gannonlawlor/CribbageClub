# CLAUDE.md — Engine (Rust)

## Overview

Rust crate (`cribbage_engine`) implementing the complete cribbage game engine, three AI difficulty levels, and discard analysis. Consumed via:
- **Mobile (Flutter)**: flutter_rust_bridge (native FFI on iOS/Android)
- **Backend**: JNA (native shared library on JVM)
- **Web (React)**: wasm-bindgen WASM module (built with wasm-pack, output at `engine/pkg/`)

Cargo features select the FFI layer: `frb` (default, flutter_rust_bridge) and `wasm-web` (wasm-bindgen).

## Build & Test

```bash
cd engine
cargo build --release    # build native library (used by JVM backend)
cargo test               # run all tests

# WASM for web (or run `npm run build:wasm` from web/)
wasm-pack build --target web --release -- --no-default-features --features wasm-web
```

The backend's Gradle build automatically runs `cargo build --release` via the `cargoReleaseBuild` task.

## Project Structure

```
engine/src/
├── lib.rs                # Public modules
├── card.rs               # Card, Rank, Suit with serde + pegging values
├── deck.rs               # Deck with shuffle, deal, cut
├── scoring.rs            # Hand scoring (15s, pairs, runs, flushes, nobs)
├── score_breakdown.rs    # Detailed score breakdown
├── game_engine.rs        # Core game engine (stage transitions, validation)
├── game_state.rs         # GameState struct (players, scores, stage, history)
├── game_stage.rs         # GameStage enum (6 stages)
├── game_action.rs        # GameAction enum (5 action types)
├── game_history.rs       # GameHistoryEvent enum (8 event types)
├── player.rs             # Player struct
├── error.rs              # GameError enum
├── ai/
│   ├── mod.rs            # AiPlayer trait
│   ├── ai_utils.rs       # Shared utilities (combinations, run continuation)
│   ├── basic_ai.rs       # Easy: heuristic discard, simple pegging
│   ├── medium_ai.rs      # Medium: EV-based discard, tactical pegging
│   └── hard_ai.rs        # Hard: full EV analysis + sophisticated pegging evaluation
├── analysis/
│   ├── mod.rs
│   └── discard_analyzer.rs  # Exhaustive discard analysis (all 15 keeps)
├── api/
│   └── simple.rs         # flutter_rust_bridge FFI functions (13 public)
├── c_api.rs              # C-compatible FFI for JNA (backend)
├── wasm_api.rs           # wasm-bindgen FFI for web (feature: wasm-web)
└── frb_generated.rs      # flutter_rust_bridge auto-generated glue
```

Test fixtures at `engine/tests/fixtures/game_scenarios.json`.

## Key Components

### Game Engine (`game_engine.rs`)
- Full cribbage rules: dealing, discarding, cutting, pegging (to 31), counting, dealer rotation
- Every count ends in exactly one of 2 for 31, 1 for a Go (both players pass, scored by whoever laid the last card) or 1 for the last card of the hand (part of its `CardPlayed` event; not paid when that card makes 31)
- After a 31 both players still pass with a `Go` worth 0, so clients can show the 31 and stored games resume; a `Go` with a playable card is an error
- Stage-based state machine with validation
- History tracking of all game events
- `Game::new()`, `Game::apply_action()`, `Game::restore(state)`

### Scoring (`scoring.rs`)
- `calculate_hand_score(hand, cut, is_crib)` — complete cribbage scoring
- 15s (2 pts each), pairs (2 pts), runs (1 pt/card), flushes (4-5 pts), nobs (1 pt)
- Crib flush requires all 5 cards same suit

### AI Players (`ai/`)
Three difficulty levels implementing `AiPlayer` trait:
- **Basic**: Heuristic discard (keeps 15-combinations, avoids discarding aces/fives), simple pegging (targets 15/31, avoids leaving count at 5)
- **Medium**: Expected value-based discard (hand EV across all cuts), tactical pegging with pair/run awareness
- **Hard**: Full EV analysis (hand + simplified crib EV), sophisticated pegging with trap plays, defensive penalties, and multi-factor scoring

### Discard Analyzer (`analysis/discard_analyzer.rs`)
- Evaluates all 15 possible keeps from a 6-card hand
- For each keep: average hand score across all 46 cut cards
- Crib estimation: simplified scoring of discards + random cut cards
- Returns sorted list of `DiscardOption` (best first)
- Used for post-game analysis and daily puzzle evaluation

### FFI Layer

**flutter_rust_bridge (`api/simple.rs`)** — 13 public functions:
- `engine_new(p1, p2, difficulty)` — Create new game (returns JSON state)
- `engine_new_with_deck(..., deck_json)` — Create a game from a fixed 52-card order (guided tutorial hand)
- `engine_apply_action_json(state, action)` — Apply action (returns JSON state)
- `engine_process_ai_json(state, difficulty)` — Process AI turn (returns JSON state)
- `analyze_discards_json(hand, is_dealer)` — Analyze all 15 discards (returns JSON)
- `calculate_hand_score_json(hand, cut, is_crib)` — Score a hand
- Plus restore, state query, and utility functions

**C API (`c_api.rs`)** — C-compatible FFI for JNA:
- Same functionality as flutter_rust_bridge but with C calling convention
- String parameters/returns for JSON interchange
- Memory management via `engine_free_string()`

**WASM API (`wasm_api.rs`)** — wasm-bindgen exports for the web app (behind the `wasm-web` feature):
- JSON-string interchange like the other FFI layers
- Consumed by `web/src/engine/wasm-engine.ts` (Vite aliases `cribbage-engine` → `engine/pkg`)
- Used for client-side puzzle and discard analysis in the browser

## Dependencies

```toml
[features]
default = ["frb"]
frb = ["dep:flutter_rust_bridge"]
wasm-web = ["dep:wasm-bindgen"]

[dependencies]
serde = { version = "1", features = ["derive"] }
serde_json = "1"
rand = "0.8"
flutter_rust_bridge = { version = "=2.11.1", optional = true }
wasm-bindgen = { version = "0.2", optional = true }

[target.'cfg(target_arch = "wasm32")'.dependencies]
getrandom = { version = "0.2", features = ["js"] }  # WASM random support
```

## Conventions

- All public types derive `Serialize, Deserialize, Clone, Debug`
- Enums use serde `rename_all = "SCREAMING_SNAKE_CASE"` to match backend/frontend
- No unsafe code in game logic (only in auto-generated FFI glue)
- Exhaustive pattern matching on all enums
- `GameError` for all fallible operations (not panics)
