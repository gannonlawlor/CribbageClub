# Cribbage Club

[![CI](https://github.com/gannonlawlor/CribbageClub/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/gannonlawlor/CribbageClub/actions/workflows/ci.yml)
[![Secret scanning](https://github.com/gannonlawlor/CribbageClub/actions/workflows/secrets.yml/badge.svg?branch=main)](https://github.com/gannonlawlor/CribbageClub/actions/workflows/secrets.yml)

Modern Cribbage for iOS, Android, and the web. Play offline against an AI engine, compete online on the rated ladder, and analyze every discard.

![Cribbage Club gameplay showing pegging, cribbage board, and live game log](docs/screenshots/gameplay-web.png)

## Highlights

- **Offline AI** — Three difficulty levels powered by a local Rust engine.
- **Online multiplayer** — Quick-match rated games (Glicko-2), private invite lobbies, and friend challenges.
- **Engine-backed analysis** — Compare your discards against all 15 possible keeps across every cut card, and step through finished games in replay mode.
- **Daily & practice puzzles** — Five curated daily discard puzzles plus unlimited practice positions with instant breakdowns.
- **Cross-platform** — Native Flutter app for iOS and Android, plus a React web client sharing the same game engine.

## Screenshots

### Mobile (iOS &amp; Android)

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/mobile-home.png" alt="iPhone app home screen" width="260" /></td>
    <td align="center"><img src="docs/screenshots/mobile-daily-puzzle.png" alt="iPhone daily discard puzzle" width="260" /></td>
    <td align="center"><img src="docs/screenshots/mobile-puzzles.png" alt="iPhone puzzle mode ranked keep breakdown" width="260" /></td>
  </tr>
  <tr>
    <td align="center"><em>Home screen</em></td>
    <td align="center"><em>Daily discard puzzle</em></td>
    <td align="center"><em>Ranked keep analysis</em></td>
  </tr>
</table>

### Web

<table>
  <tr>
    <td><img src="docs/screenshots/play-dashboard-web.png" alt="Web play dashboard with matchmaking, AI, puzzles, and rating" /></td>
    <td><img src="docs/screenshots/puzzle-analysis-web.png" alt="Web practice puzzle showing ranked keeps and expected points" /></td>
  </tr>
  <tr>
    <td align="center"><em>Play dashboard &amp; rated profile</em></td>
    <td align="center"><em>Instant discard analysis (all 15 keeps ranked)</em></td>
  </tr>
</table>

## Architecture

One Rust engine powers rules, AI, and discard analysis everywhere — via native FFI on mobile, WebAssembly in the browser, and JNA on the server.

| Directory | Role | Stack |
| --- | --- | --- |
| [`mobile/`](mobile/) | iOS &amp; Android app (primary client) | Flutter, Riverpod |
| [`web/`](web/) | Browser client | React, TypeScript, Vite |
| [`src/`](src/) | Multiplayer, accounts, ratings &amp; API | Kotlin, Spring Boot, PostgreSQL |
| [`engine/`](engine/) | Shared game rules, AI &amp; analysis | Rust |

## Quick start

Start the backend and PostgreSQL locally with Docker and OpenSSL:

```bash
git clone https://github.com/gannonlawlor/CribbageClub.git
cd CribbageClub

# Generate local credentials once (never commit .env)
test -e .env || (
  umask 077
  printf 'DB_PASSWORD=%s\nJWT_SECRET=%s\n' \
    "$(openssl rand -hex 24)" "$(openssl rand -hex 32)" > .env
)

docker compose up --build -d
```

The API runs at `http://localhost:8080` (Swagger UI at `/swagger-ui.html`).

For running the mobile or web clients, developing natively without Docker, running tests, and setting up local pre-commit secret checks, see the [development guide](docs/development.md).

## Feedback &amp; License

Found a bug? Open an issue on [GitHub Issues](https://github.com/gannonlawlor/CribbageClub/issues) with your platform and steps to reproduce.

All rights reserved.
