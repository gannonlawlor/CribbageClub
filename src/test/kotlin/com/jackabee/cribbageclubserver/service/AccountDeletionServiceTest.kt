package com.jackabee.cribbageclubserver.service

import com.jackabee.cribbageclubserver.config.UserAuthStateCache
import com.jackabee.cribbageclubserver.controller.ImportGameRequest
import com.jackabee.cribbageclubserver.controller.ProfileController
import com.jackabee.cribbageclubserver.entity.UserEntity
import com.jackabee.cribbageclubserver.model.action.ForfeitReason
import com.jackabee.cribbageclubserver.model.game.GameStage
import com.jackabee.cribbageclubserver.model.game.GameState
import com.jackabee.cribbageclubserver.model.player.Player
import com.jackabee.cribbageclubserver.repository.AccountTokenRepository
import com.jackabee.cribbageclubserver.repository.DeviceTokenRepository
import com.jackabee.cribbageclubserver.repository.GameRepository
import com.jackabee.cribbageclubserver.repository.LobbyRepository
import com.jackabee.cribbageclubserver.repository.UserRepository
import com.jackabee.cribbageclubserver.testutil.FakeEmailConfig
import com.jackabee.cribbageclubserver.testutil.FakeMailSenderHolder
import com.jackabee.cribbageclubserver.websocket.ChallengeNotification
import com.jackabee.cribbageclubserver.websocket.FriendAcceptedNotification
import com.fasterxml.jackson.databind.ObjectMapper
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.context.annotation.Import
import org.springframework.jdbc.core.JdbcTemplate
import java.util.UUID
import java.util.concurrent.Callable
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@SpringBootTest
@Import(FakeEmailConfig::class)
class AccountDeletionServiceTest {

    @Autowired private lateinit var deletion: AccountDeletionService
    @Autowired private lateinit var userService: UserService
    @Autowired private lateinit var recovery: AccountRecoveryService
    @Autowired private lateinit var gameService: GameService
    @Autowired private lateinit var forfeitService: ForfeitService
    @Autowired private lateinit var lobbyService: LobbyService
    @Autowired private lateinit var friendService: FriendService
    @Autowired private lateinit var notifications: UserNotificationService
    @Autowired private lateinit var deviceTokenService: DeviceTokenService
    @Autowired private lateinit var achievementService: AchievementService
    @Autowired private lateinit var statsService: PlayerStatsService
    @Autowired private lateinit var profiles: ProfileController
    @Autowired private lateinit var users: UserRepository
    @Autowired private lateinit var games: GameRepository
    @Autowired private lateinit var lobbies: LobbyRepository
    @Autowired private lateinit var accountTokens: AccountTokenRepository
    @Autowired private lateinit var deviceTokens: DeviceTokenRepository
    @Autowired private lateinit var authStates: UserAuthStateCache
    @Autowired private lateinit var mail: FakeMailSenderHolder
    @Autowired private lateinit var objectMapper: ObjectMapper
    @Autowired private lateinit var jdbc: JdbcTemplate

    private data class Account(val id: String, val name: String, val email: String)

    private val executor = Executors.newFixedThreadPool(THREADS)

    @AfterEach
    fun stopThreads() {
        executor.shutdownNow()
    }

    private fun register(): Account {
        val name = "u" + UUID.randomUUID().toString().take(12)
        val auth = userService.register(name, PASSWORD, "Display $name", "$name@example.com")
        return Account(auth.userId, name, "$name@example.com")
    }

    private fun user(id: String): UserEntity = users.findById(id).get()

    private fun play(a: Account, b: Account): GameState =
        gameService.createGame(listOf(Player(a.id, a.name), Player(b.id, b.name)))

    private fun finish(game: GameState, loser: Account) =
        forfeitService.forfeitGame(game.gameId, loser.id, ForfeitReason.RESIGN)

    private fun befriend(a: Account, b: Account) {
        friendService.acceptFriendRequest(friendService.sendFriendRequest(a.id, b.name).friendshipId, b.id)
    }

    /** Runs every action at the same moment and returns what each threw, if anything. */
    private fun race(vararg actions: () -> Unit): List<Throwable?> {
        val start = CountDownLatch(1)
        val running = actions.map { action ->
            executor.submit(Callable { start.await(); runCatching(action).exceptionOrNull() })
        }
        start.countDown()
        return running.map { it.get() }
    }

    /** Every text column of every table that still contains [text]. */
    private fun placesContaining(text: String): List<String> {
        val columns = jdbc.queryForList(
            """
            SELECT c.table_name AS t, c.column_name AS c FROM information_schema.columns c
            JOIN information_schema.tables b ON b.table_name = c.table_name AND b.table_schema = c.table_schema
            WHERE LOWER(c.table_schema) = 'public' AND b.table_type = 'BASE TABLE'
            AND LOWER(c.data_type) IN ('character varying', 'text', 'character large object')
            """
        )
        assertTrue(columns.size > 30, "expected the whole schema, got $columns")
        return columns.map { "${it["t"]}" to "${it["c"]}" }.filter { (table, column) ->
            jdbc.queryForObject(
                "SELECT COUNT(*) FROM $table WHERE $column LIKE ?", Long::class.java, "%$text%"
            )!! > 0
        }.map { (table, column) -> "$table.$column".lowercase() }
    }

    // ── What goes and what stays ────────────────────────────────────

    @Test
    fun `no name or email survives anywhere, and the id only where games need it`() {
        val me = register()
        val rival = register()
        recovery.requestEmailChange(me.id, PASSWORD, "next-${me.email}")
        befriend(me, rival)
        friendService.sendFriendRequest(register().id, me.name)
        deviceTokenService.registerToken(me.id, "device-${me.id}", "IOS")
        finish(play(me, rival), rival)
        play(rival, me)
        gameService.createGameWithAI(me.id, me.name)
        achievementService.evaluatePuzzleSolve(me.id, isOptimal = true)
        lobbyService.createLobby("${me.name}'s game", me.id, me.name)
        lobbyService.createChallenge(me.id, me.name, rival.id)
        lobbyService.createChallenge(rival.id, rival.name, me.id)
        val started = lobbyService.createChallenge(me.id, me.name, rival.id)
        lobbyService.joinLobbyById(started.id, rival.id, rival.name)

        deletion.deleteAccount(me.id, PASSWORD)

        // Covers the username, display name and both emails.
        assertEquals(emptyList(), placesContaining(me.name))
        assertEquals(
            setOf(
                "users.id", "games.player1_id", "games.player2_id", "games.winner_id",
                "games.current_player_id", "games.state_json", "lobbies.players_json",
                "notifications.actor_id"
            ),
            placesContaining(me.id).toSet() + "games.current_player_id"
        )
        val row = user(me.id)
        assertEquals(DELETED_PLAYER_NAME, row.displayName)
        assertTrue(row.username.startsWith("deleted_"))
        assertNull(row.passwordHash)
        assertNull(row.email)
        assertNull(row.emailVerifiedAt)
        assertNotNull(row.deletedAt)
        // The opponent lost nothing of their own.
        assertTrue(statsService.getStats(rival.id).gamesPlayed > 0)
        assertEquals(rival.name, user(rival.id).username)
    }

    @Test
    fun `opponents keep their finished games, replays and head-to-head`() {
        val me = register()
        val rival = register()
        val won = play(me, rival).also { finish(it, me) }
        val before = gameService.getGameState(won.gameId)
        val rowBefore = games.findById(won.gameId).get()

        deletion.deleteAccount(me.id, PASSWORD)

        val after = gameService.findCompletedGamesByPlayer(rival.id).single()
        assertEquals(DELETED_PLAYER_NAME, after.players.single { it.id == me.id }.name)
        assertEquals(rival.name, after.players.single { it.id == rival.id }.name)
        assertEquals(before.history, after.history)
        assertEquals(before.players.map { it.id to it.score }, after.players.map { it.id to it.score })
        val row = games.findById(won.gameId).get()
        assertEquals(rowBefore.updatedAt, row.updatedAt)
        assertEquals(rowBefore.player1RatingAfter, row.player1RatingAfter)

        val record = profiles.getHeadToHead(me.id, rival.id)
        assertEquals(1, record.viewerWins)
        val profile = profiles.getProfile(me.id, rival.id)
        assertEquals(DELETED_PLAYER_NAME, profile.displayName)
        assertNull(profile.relationshipStatus)
        assertEquals(0, profile.overallStats.gamesPlayed)
    }

    @Test
    fun `active games are resigned and games against the engine are removed`() {
        val me = register()
        val rival = register()
        val live = play(me, rival)
        val solo = gameService.createGameWithAI(me.id, me.name)

        deletion.deleteAccount(me.id, PASSWORD)

        val row = games.findById(live.gameId).get()
        assertEquals(rival.id, row.winnerId)
        assertEquals(ForfeitReason.RESIGN.name, row.forfeitReason)
        assertEquals(GameStage.GAME_OVER, gameService.getGameState(live.gameId).stage)
        assertEquals(1, statsService.getStats(rival.id).gamesWon)
        assertFalse(games.existsById(solo.gameId))
        assertThrows<IllegalArgumentException> { gameService.getGameState(solo.gameId) }
    }

    @Test
    fun `waiting lobbies and challenges in both directions are removed`() {
        val me = register()
        val friend = register()
        val mine = lobbyService.createLobby("Open", me.id, me.name, isQuickMatch = true)
        val sent = lobbyService.createChallenge(me.id, me.name, friend.id)
        val received = lobbyService.createChallenge(friend.id, friend.name, me.id)
        val unrelated = lobbyService.createLobby("Other", friend.id, friend.name)

        deletion.deleteAccount(me.id, PASSWORD)

        for (lobby in listOf(mine, sent, received)) assertFalse(lobbies.existsById(lobby.id))
        assertTrue(lobbies.existsById(unrelated.id))
        assertEquals(emptyList(), lobbyService.getPendingChallengesForUser(friend.id))
    }

    @Test
    fun `friends, search and leaderboard no longer show the account`() {
        val me = register()
        val friend = register()
        befriend(me, friend)
        finish(play(me, friend), friend)

        deletion.deleteAccount(me.id, PASSWORD)

        assertEquals(emptyList(), friendService.getFriends(friend.id))
        val newName = user(me.id).username
        assertEquals(emptyList(), friendService.searchUsers(newName, friend.id))
        assertThrows<IllegalArgumentException> { friendService.sendFriendRequest(friend.id, newName) }
        assertTrue(statsService.getLeaderboard().none { it.playerId == me.id })
    }

    // ── Who may delete, and access afterwards ───────────────────────

    @Test
    fun `its notifications go, and it is anonymous and settled in other feeds`() {
        val me = register()
        val friend = register()
        val stranger = register()
        befriend(friend, me)
        friendService.sendFriendRequest(me.id, stranger.name)
        val challenge = lobbyService.createChallenge(me.id, me.name, friend.id)
        notifications.notify(
            friend.id, ChallengeNotification(lobbyId = challenge.id, fromUserId = me.id, fromUsername = me.name)
        )
        assertTrue(notifications.list(me.id, limit = 10).items.isNotEmpty())
        assertEquals(1, notifications.unreadCount(stranger.id))

        deletion.deleteAccount(me.id, PASSWORD)

        assertEquals(emptyList(), notifications.list(me.id, limit = 10).items)
        assertEquals(0, notifications.unreadCount(stranger.id))
        // Making a friend also unlocks an achievement, which names nobody.
        val seen = listOf(friend, stranger).flatMap { notifications.list(it.id, limit = 10).items }
            .filter { it.type != "ACHIEVEMENT_UNLOCKED" }
        assertEquals(3, seen.size)
        for (item in seen) {
            assertEquals(DELETED_PLAYER_NAME, item.payload["fromDisplayName"] ?: item.payload["displayName"])
        }
        assertThrows<IllegalArgumentException> {
            notifications.notify(
                friend.id,
                FriendAcceptedNotification(friendshipId = "f", userId = me.id, username = me.name, displayName = null)
            )
        }
        assertEquals(emptyList(), placesContaining(me.name))
    }

    @Test
    fun `a full account needs its password and is untouched without it`() {
        val me = register()
        val lobby = lobbyService.createLobby("Open", me.id, me.name)

        for (wrong in listOf(null, "", "not-it")) {
            assertThrows<IllegalArgumentException> { deletion.deleteAccount(me.id, wrong) }
        }

        assertNull(user(me.id).deletedAt)
        assertTrue(lobbies.existsById(lobby.id))
        assertNotNull(userService.login(me.name, PASSWORD).token)
    }

    @Test
    fun `a guest needs no password`() {
        val guest = userService.createGuest()
        gameService.createGameWithAI(guest.userId, "Typed Name")

        deletion.deleteAccount(guest.userId, null)

        assertNotNull(user(guest.userId).deletedAt)
        assertEquals(emptyList(), games.findAllByPlayer(guest.userId))
        assertThrows<IllegalArgumentException> {
            userService.upgradeGuest(guest.userId, "u" + UUID.randomUUID(), PASSWORD, null, "a@example.com")
        }
    }

    @Test
    fun `bots cannot be deleted`() {
        val bot = users.save(
            UserEntity(id = "bot-${UUID.randomUUID()}", username = "b${UUID.randomUUID()}", isBot = true)
        )

        assertThrows<IllegalArgumentException> { deletion.deleteAccount(bot.id!!, null) }

        assertNull(user(bot.id!!).deletedAt)
    }

    @Test
    fun `tokens, login and recovery stop working, and the name and email are free again`() {
        val me = register()
        recovery.verifyEmail(me.id, mail.sender.lastCode(me.email))
        recovery.forgotPassword(me.email)
        val code = mail.sender.lastCode(me.email)
        assertTrue(authStates.isCurrent(me.id, 0))

        deletion.deleteAccount(me.id, PASSWORD)
        val sent = mail.sender.sent.size

        assertFalse(authStates.isCurrent(me.id, 0))
        for (name in listOf(me.name, user(me.id).username)) {
            val e = assertThrows<IllegalArgumentException> { userService.login(name, PASSWORD) }
            assertEquals("Invalid username or password", e.message)
        }
        assertThrows<InvalidCodeException> { recovery.resetPassword(me.email, code, "newpassword") }
        recovery.forgotPassword(me.email)
        recovery.forgotUsername(me.email)
        assertEquals(sent, mail.sender.sent.size)

        val again = userService.register(me.name, PASSWORD, null, me.email)
        recovery.verifyEmail(again.userId, mail.sender.lastCode(me.email))
        assertNull(user(me.id).email)
    }

    // ── Repeats and races ───────────────────────────────────────────

    @Test
    fun `deleting again changes nothing`() {
        val me = register()
        deletion.deleteAccount(me.id, PASSWORD)
        val first = user(me.id)

        deletion.deleteAccount(me.id, null)

        val second = user(me.id)
        assertEquals(first.username, second.username)
        assertEquals(first.deletedAt, second.deletedAt)
        assertEquals(1, second.tokenVersion)
    }

    @Test
    fun `both players deleting at once ends their game once`() {
        repeat(ROUNDS) {
            val a = register()
            val b = register()
            val live = play(a, b)
            val done = play(a, b).also { finish(it, a) }

            val errors = race(
                { deletion.deleteAccount(a.id, PASSWORD) },
                { deletion.deleteAccount(b.id, PASSWORD) },
                { deletion.deleteAccount(a.id, PASSWORD) }
            )

            assertEquals(listOf(null, null, null), errors)
            for (id in listOf(live.gameId, done.gameId)) {
                val row = games.findById(id).get()
                assertNotNull(row.winnerId)
                assertEquals(setOf(DELETED_PLAYER_NAME), setOf(row.player1Name, row.player2Name))
            }
            assertEquals(emptyList(), placesContaining(a.name) + placesContaining(b.name))
        }
    }

    @Test
    fun `requests in flight during a deletion leave nothing behind`() {
        repeat(ROUNDS) {
            val me = register()
            val other = register()
            val open = lobbyService.createLobby("Open", me.id, me.name)

            val errors = race(
                { deletion.deleteAccount(me.id, PASSWORD) },
                { lobbyService.joinLobbyById(open.id, other.id, other.name) },
                { lobbyService.createLobby("${me.name}'s game", me.id, me.name) },
                { friendService.sendFriendRequest(me.id, other.name) },
                { deviceTokenService.registerToken(me.id, "device-${me.id}", "IOS") },
                { gameService.createGameWithAI(me.id, me.name) }
            )

            assertNull(errors.first())
            assertEquals(emptyList(), placesContaining(me.name))
            assertEquals(emptyList(), games.findActiveGamesByPlayer(me.id))
            assertEquals(emptyList(), deviceTokens.findByUserId(me.id))
            assertEquals(emptyList(), friendService.getIncomingRequests(other.id))
            assertEquals(emptyList(), accountTokens.findByUserIdAndUsedAtIsNull(me.id))
        }
    }

    @Test
    fun `writes that arrive after the deletion are refused`() {
        val me = register()
        val other = register()
        val finished = gameService.createGameWithAI(me.id, me.name).copy(stage = GameStage.GAME_OVER)
        deletion.deleteAccount(me.id, PASSWORD)

        assertThrows<IllegalArgumentException> { lobbyService.quickMatch(me.id, me.name) }
        assertThrows<IllegalArgumentException> { lobbyService.createChallenge(other.id, other.name, me.id) }
        assertThrows<IllegalArgumentException> { friendService.sendFriendRequest(me.id, other.name) }
        assertThrows<IllegalArgumentException> { deviceTokenService.registerToken(me.id, "late", "IOS") }
        assertThrows<IllegalArgumentException> { gameService.createGameWithAI(me.id, me.name) }
        val import = ImportGameRequest("local_${me.id}", objectMapper.writeValueAsString(finished))
        assertEquals(1, gameService.importLocalGames(listOf(import), me.id, me.name).errors.size)
        assertEquals(emptyList(), placesContaining(me.name))
    }

    companion object {
        private const val PASSWORD = "password123"
        private const val THREADS = 6
        private const val ROUNDS = 10
    }
}
