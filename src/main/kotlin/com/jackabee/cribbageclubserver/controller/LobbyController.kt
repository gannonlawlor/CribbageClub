package com.jackabee.cribbageclubserver.controller

import com.jackabee.cribbageclubserver.config.TimerProperties
import com.jackabee.cribbageclubserver.model.lobby.Lobby
import com.jackabee.cribbageclubserver.model.game.GameState
import com.jackabee.cribbageclubserver.model.game.TimeControl
import com.jackabee.cribbageclubserver.service.LobbyService
import io.swagger.v3.oas.annotations.Operation
import io.swagger.v3.oas.annotations.tags.Tag
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.*

@RestController
@RequestMapping("/api/lobbies")
@Tag(name = "Lobbies", description = "Lobby management and matchmaking")
class LobbyController(
    private val lobbyService: LobbyService,
    private val timerProperties: TimerProperties
) {

    @Operation(summary = "List all lobbies")
    @GetMapping
    fun getLobbies(): List<Lobby> {
        return lobbyService.listLobbies()
    }

    @Operation(summary = "List public lobbies waiting for players")
    @GetMapping("/waiting")
    fun getWaitingLobbies(
        @RequestAttribute("isGuest") isGuest: Boolean
    ): List<Lobby> {
        require(!isGuest) { "Guests cannot browse public lobbies" }
        return lobbyService.listWaitingLobbies()
    }

    @Operation(summary = "List public non-challenge lobbies waiting for players")
    @GetMapping("/public")
    fun getPublicLobbies(
        @RequestAttribute("isGuest") isGuest: Boolean
    ): List<Lobby> {
        require(!isGuest) { "Guests cannot browse public lobbies" }
        return lobbyService.listPublicWaitingLobbies()
    }

    @Operation(summary = "Quick-match: find or create a public lobby")
    @PostMapping("/quick-match")
    fun quickMatch(
        @RequestAttribute("userId") userId: String,
        @RequestAttribute("username") username: String,
        @RequestAttribute("isGuest") isGuest: Boolean,
        @RequestBody(required = false) request: QuickMatchRequest?
    ): LobbyService.JoinByCodeResult {
        require(!isGuest) { "Guests cannot use quick match" }
        return lobbyService.quickMatch(userId, username, parseTimeControl(request?.timeControl))
    }

    @Operation(summary = "Get the caller's current quick-match lobby, if any")
    @GetMapping("/quick-match/mine")
    fun getMyQuickMatch(@RequestAttribute("userId") userId: String): ResponseEntity<Lobby> {
        val lobby = lobbyService.findQuickMatchLobbyForUser(userId)
        return if (lobby != null) {
            ResponseEntity.ok(lobby)
        } else {
            ResponseEntity.notFound().build()
        }
    }

    @Operation(summary = "List the available time control presets")
    @GetMapping("/time-controls")
    fun getTimeControls(): List<TimeControlOption> {
        return TimeControl.entries.map { preset ->
            val settings = timerProperties.resolve(preset)
            TimeControlOption(
                name = preset.name,
                turnTimeLimitMs = settings.turnTimeLimitMs,
                timeBankMs = settings.timeBankMs,
                isTimed = settings.isTimed,
                isDefault = preset == timerProperties.defaultTimeControl
            )
        }
    }

    @Operation(summary = "Get a lobby by ID")
    @GetMapping("/{lobbyId}")
    fun getLobby(@PathVariable lobbyId: String): ResponseEntity<Lobby> {
        val lobby = lobbyService.getLobby(lobbyId)
        return if (lobby != null) {
            ResponseEntity.ok(lobby)
        } else {
            ResponseEntity.notFound().build()
        }
    }

    @Operation(summary = "Create a new lobby")
    @PostMapping
    fun createLobby(
        @RequestBody request: CreateLobbyRequest,
        @RequestAttribute("userId") userId: String,
        @RequestAttribute("username") username: String
    ): Lobby {
        return lobbyService.createLobby(
            name = request.name,
            creatorId = userId,
            creatorName = request.creatorName ?: username,
            isPrivate = request.isPrivate,
            timeControl = parseTimeControl(request.timeControl)
        )
    }

    @Operation(summary = "Join a lobby by ID (auto-starts if full)")
    @PostMapping("/{lobbyId}/join")
    fun joinLobby(
        @PathVariable lobbyId: String,
        @RequestAttribute("userId") userId: String,
        @RequestAttribute("username") username: String,
        @RequestAttribute("isGuest") isGuest: Boolean,
        @RequestBody(required = false) request: JoinLobbyRequest?
    ): LobbyService.JoinByCodeResult {
        if (isGuest) {
            val lobby = lobbyService.getLobby(lobbyId)
                ?: throw IllegalArgumentException("Lobby not found")
            require(lobby.isPrivate) { "Guests can only join private lobbies" }
        }
        return lobbyService.joinLobbyById(
            lobbyId = lobbyId,
            playerId = userId,
            playerName = request?.playerName ?: username
        )
    }

    @Operation(summary = "Join a private lobby by invite code")
    @PostMapping("/join-by-code")
    fun joinByCode(
        @RequestBody request: JoinByCodeRequest,
        @RequestAttribute("userId") userId: String,
        @RequestAttribute("username") username: String
    ): LobbyService.JoinByCodeResult {
        return lobbyService.joinLobbyByCode(
            inviteCode = request.inviteCode,
            playerId = userId,
            playerName = request.playerName ?: username
        )
    }

    @Operation(summary = "Leave a lobby")
    @PostMapping("/{lobbyId}/leave")
    fun leaveLobby(
        @PathVariable lobbyId: String,
        @RequestAttribute("userId") userId: String
    ): Lobby {
        return lobbyService.leaveLobby(
            lobbyId = lobbyId,
            playerId = userId
        )
    }

    @Operation(summary = "Start a game from a full lobby")
    @PostMapping("/{lobbyId}/start")
    fun startGame(@PathVariable lobbyId: String): GameState {
        return lobbyService.startGame(lobbyId)
    }
}

/**
 * Resolves a client-supplied preset name. Null means "use the server default";
 * an unrecognised name is rejected rather than silently downgraded.
 */
private fun parseTimeControl(value: String?): TimeControl? {
    if (value.isNullOrBlank()) return null
    return TimeControl.entries.firstOrNull { it.name.equals(value, ignoreCase = true) }
        ?: throw IllegalArgumentException(
            "Unknown time control: $value (expected one of ${TimeControl.entries.joinToString { it.name }})"
        )
}

// Request DTOs
data class CreateLobbyRequest(
    val name: String,
    val creatorName: String? = null,
    val isPrivate: Boolean = false,
    val timeControl: String? = null
)

data class QuickMatchRequest(
    val timeControl: String? = null
)

data class JoinLobbyRequest(
    val playerName: String? = null
)

data class TimeControlOption(
    val name: String,
    val turnTimeLimitMs: Long,
    val timeBankMs: Long,
    val isTimed: Boolean,
    val isDefault: Boolean
)

data class JoinByCodeRequest(
    val inviteCode: String,
    val playerName: String? = null
)
