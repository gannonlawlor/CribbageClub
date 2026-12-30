# CLAUDE.md — Backend (Spring Boot)

## Overview

Spring Boot 3.4.13 server with Kotlin 1.9.25, JDK 21, PostgreSQL, and a Rust game engine via JNA.

## Build & Test

```bash
./gradlew build      # compile Rust engine + Kotlin, run tests
./gradlew test       # tests only
./gradlew bootRun    # run server (needs PostgreSQL on :5432)
```

Requires: JDK 21, Rust toolchain (cargo), PostgreSQL running on localhost:5432.

## Deploying to Staging

Staging deploys are **fully automatic**: pushing backend changes to `main`
triggers the CI `image` job (builds and pushes
`ghcr.io/gannonlawlor/cribbage:main` to GHCR — never build the image
locally), and a Watchtower container on titan polls GHCR every 2 minutes and
restarts `cribbage-staging-app` on the new image. Flyway applies new
migrations on boot. End to end: merge to main → live on staging in ~5-10
minutes.

Verify via `https://cribbage-staging.tail0b042f.ts.net/actuator/health` and
`docker logs cribbage-staging-app` (watchtower logs:
`docker logs cribbage-staging-watchtower`). To force an immediate deploy
instead of waiting for the poll:

```bash
ssh titan "cd /opt/cribbage-staging \
  && docker compose -f docker-compose.staging.yml pull app \
  && docker compose -f docker-compose.staging.yml up -d app"
```

## Project Structure

```
src/main/kotlin/com/jackabee/cribbageclubserver/
├── config/           # SecurityConfig, WebSocketConfig, JWT filter, rate limiter, CORS,
│                     # FcmConfig (push credentials, null when unconfigured)
├── controller/       # GameController, LobbyController, AuthController, StatsController,
│                     # FriendController, ChallengeController, PuzzleController,
│                     # ProfileController, DeviceTokenController
├── service/          # GameService, LobbyService, UserService, AnalysisService,
│                     # PlayerStatsService, FriendService, PuzzleService, CleanupService,
│                     # TurnTimerService, TimeoutCheckService, ForfeitService,
│                     # BotMatchmakingService, BotMoveService,
│                     # DeviceTokenService, PushNotificationService, JwtService
├── entity/           # JPA entities: User, Game, Lobby, PlayerStats, Puzzle, GameAnalysis,
│                     # Friendship, PuzzleSolve, DeviceToken
├── repository/       # Spring Data JPA repositories
├── model/            # Domain: GameState, GameAction (sealed), GameHistoryEvent (sealed),
│                     # Card/Rank/Suit, GameAnalysis, Player, Lobby, etc.
├── bridge/           # RustEngineAdapter (JNA FFI to Rust crate), RustEngineConfig
└── websocket/        # STOMP controllers, broadcast service, session registry
```

## Key Architecture Decisions

- **Database = source of truth**: `GameEntity.stateJson` stores full `GameState` as JSON. In-memory `ConcurrentHashMap` is a cache; on miss, `loadGame()` reconstructs from DB. Cleanup only *evicts* cache entries — it never deletes rows (completed games are user history).
- **Per-game locking**: Every engine touch for a game holds that game's monitor (`withGameLock`). Rust engine handles are raw pointers and not thread-safe, and concurrent actions on one game are routine (both players discard at once), so this prevents native data races and use-after-free on `close()`.
- **Action authorization**: `action.playerId` must equal the authenticated caller on both REST (`GameController`) and WebSocket (`GameWebSocketController`) — a participant must not act (or forfeit) as their opponent.
- **Rust via JNA**: `RustEngineAdapter` bridges to native `libcribbage_engine` for game simulation, AI, and analysis. Built by Gradle's `cargoReleaseBuild` task.
- **Auth**: JWT (jjwt 0.13), 90-day expiry, `JwtAuthenticationFilter` on REST, `StompAuthChannelInterceptor` on WebSocket. Guest accounts supported.
- **Token revocation**: JWTs carry the account's `token_version` (`tv` claim; missing means 0). `UserAuthStateCache` (60s TTL) checks it on every REST request and on STOMP CONNECT/SEND/SUBSCRIBE. To revoke a user's tokens, bump `UserEntity.tokenVersion` and call `UserAuthStateCache.invalidate(userId)` in the same transaction. A refused token gets 401 (clients sign out); no token gets 403.
- **Account recovery**: `AccountRecoveryService` issues hashed 6-digit codes (30 min reset / 24 h verify, 5 attempts, 60s cooldown, 10 per day per type; username reminders share the limits). A reset closes open sockets and removes the account's push tokens. Public endpoints must never reveal whether an email has an account. Only verified addresses are unique.
- **Account deletion**: `AccountDeletionService` (`DELETE /api/auth/me`) strips the `users` row and sets `deleted_at` instead of deleting it, since games refer to it by id. It removes rows that belong only to the account, and renames it to "Deleted Player" in games against others, including `state_json`. When you add a table, column or stored JSON that holds a user's id or name, handle it there (`AccountDataRepository` lists the tables). Wrap new writes that name or contact a user in `ActiveAccountGuard.whileActive`, so a request in flight can't put data back.
- **Email**: plain SMTP through `EmailConfig`/`EmailService`, off when `SMTP_HOST` is unset. Then sign-up works without an email and recovery endpoints answer 503. When it is on, sign-up requires an email.
- **Rate limiting**: Sliding-window `RateLimitFilter` (10 req/60s per IP; `X-Forwarded-For` counts only from a proxy on loopback, so a proxy on another host would need adding or every client shares one limit) on the `/api/auth/*` paths in its `LIMITED_PATHS` set, plus `DELETE /api/auth/me`. Add any new endpoint that checks a secret or sends email.
- **GameStateFilter**: Hides opponent hands, deck, and crib per player. Applied in all controllers before returning state.
- **Optimistic locking**: `@Version` on all mutable entities.
- **Flyway**: 17 migrations (V1–V17). `ddl-auto=validate` in production.
- **Turn timers & forfeit**: Named time controls (BLITZ/RAPID/CASUAL/UNLIMITED) chosen per lobby and frozen onto the game at creation (V11), so config changes never alter a live game. `TurnTimerService` runs a **per-player** clock — `DISCARDING_TO_CRIB` lets both players act concurrently, so a single shared clock charged the wrong player. `TimeoutCheckService` sweeps every 5s; `ForfeitService` handles timeouts and resignations and publishes `GameEndedEvent` so `GameService` drops its cached engine handle.
- **Push notifications**: FCM HTTP v1 via `PushNotificationService`; `FcmConfig` holds credentials (no-op when unconfigured). Sent only when `WebSocketSessionRegistry.isUserOnline()` is false. Events: friend request, challenge received, game found. Device tokens registered via `/api/device-tokens`.
- **Notifications**: send everything through `UserNotificationService.notify`, which stores the feed row (friend request, friend accepted, challenge received, achievement), then sends the socket message and optional push after the caller's transaction commits. Found games and declined or cancelled challenges are sent but not stored. Never put another player's name in a stored payload: `actor_id` holds who caused it and the name is looked up on read. `removeDeletedAccount` is the hook for account deletion. The feed keeps 200 rows per user, and a daily sweep deletes rows read over 90 days ago. `GET /api/friends/notifications/count` is separate: it counts requests and challenges awaiting an answer.
- **Bot fallback matchmaking**: after `cribbage.bots.wait-seconds` (default 60s) with no human match, `BotMatchmakingService` joins a human-looking pool bot (16 seeded users with `is_bot`, UUID ids, real `player_stats`) into the quick-match lobby via the normal `joinLobbyById` path. The waiter must be reachable: on a live socket, or registered for push with FCM configured (`PushNotificationService.canReach`). A client returning to the app finds its search or started game through `GET /api/lobbies/quick-match/mine`. `BotMoveService` then plays the bot with jittered per-stage delays (capped at half the turn limit in timed games) by calling `GameService.advanceBotGame` — one engine step per call. Bot games keep `isAIGame = false` so timers, Glicko-2 rating, and the timeout sweep treat the bot like a human; the hard invariant is that a bot id must never land in `CachedGame.aiPlayerId`, which is the legacy synchronous instant-move path. Bots are excluded from the leaderboard, friend search, and friend requests, but their profiles stay public.

## Database Schema (Flyway Migrations)

| Version | Table(s) | Purpose |
|---------|----------|---------|
| V1 | users, games, lobbies, player_stats | Initial schema |
| V2 | (alters users, lobbies) | Guest accounts, private lobbies, invite codes |
| V3 | friendships | Friend system |
| V4 | (alters player_stats) | Glicko-2 rating columns |
| V5 | puzzles, puzzle_solves | Daily puzzles |
| V6 | (alters games) | Local game import (original_local_game_id) |
| V7 | game_analyses | Analysis caching |
| V8 | (alters games) | Turn timers (time banks) and forfeit reason |
| V9 | (alters users, player_stats) | Avatar index, AI-vs-human split stats |
| V10 | device_tokens | Push notification device tokens |
| V11 | (alters games, lobbies) | Configurable time controls (preset + frozen turn limit) |
| V12 | player_achievements, achievement_progress | Achievements (unlocks + fresh-start counters) |
| V13 | (alters users, games, lobbies) | Bot fallback matchmaking (is_bot flag, bot game columns, quick-match discriminator, 16 seeded bot personas) |
| V14 | (alters games) | Per-game rating outcomes (each player's post-game rating + delta, frozen at game end for history) |
| V15 | account_tokens (alters users) | Account recovery (email, verified-at, token_version; hashed one-time codes) |
| V16 | (alters users) | Account deletion (deleted_at) |
| V17 | notifications | Notification center feed |

## Serialization

- Jackson with Kotlin module, `@JsonTypeInfo(property = "type")` on sealed classes
- Action type names: `DiscardToCrib`, `PlayCard`, `CutDeck`, `Go`, `CountHand`
- History event names: `RoundStarted`, `CardsDealt`, `DeckCut`, `CardPlayed`, `GoAnnounced`, `PeggingEnded`, `HandCounted`, `CribCounted`, `GameEnded`
- Enums: UPPER_SNAKE (`ACE`, `TWO`, `CLUBS`, `DEALING`, etc.)
- Dates: ISO 8601 format (not timestamps)

## Configuration

- `application.properties`: DB, JWT secret, CORS origins, rate limits — database password and JWT secret are required environment variables, including locally
- Email (all optional): `SMTP_HOST`, `SMTP_PORT` (587; 465 for implicit TLS), `SMTP_USERNAME`, `SMTP_PASSWORD`, `SMTP_FROM`. For local development, `EMAIL_LOG_MESSAGES=true` logs messages and codes instead of sending them (ignored in the prod profile)
- `application-prod.properties`: Strict — requires env vars, no defaults
- `application-alpha.properties`: Flyway-managed schema, Hibernate ddl-auto=none
- Docker: Multi-stage Dockerfile, non-root user, health check via actuator

## Testing

27 test files covering controllers, services, security, WebSocket, models. Uses JUnit 5, Mockito, H2 for integration tests.

`TurnTimerService` takes an injectable `java.time.Clock` so timer tests advance time instead of sleeping (see `testutil/MutableClock`); `GameServiceTest` drives it through an injected `TurnTimerService`.

## Conventions

- `require()` for precondition validation (throws `IllegalArgumentException` → 400)
- `IllegalStateException` for conflicts → 409
- `@Transactional` on multi-step service methods
- SLF4J logging (info for events, warn for rate limits, error for exceptions)
- `@Operation` annotations for Swagger/OpenAPI documentation
