package com.jackabee.cribbageclubserver.service

import com.fasterxml.jackson.databind.ObjectMapper
import com.fasterxml.jackson.databind.node.ObjectNode
import com.jackabee.cribbageclubserver.config.UserAuthStateCache
import com.jackabee.cribbageclubserver.entity.GameEntity
import com.jackabee.cribbageclubserver.entity.UserEntity
import com.jackabee.cribbageclubserver.model.action.ForfeitReason
import com.jackabee.cribbageclubserver.repository.AccountDataRepository
import com.jackabee.cribbageclubserver.repository.GameRepository
import com.jackabee.cribbageclubserver.repository.UserRepository
import com.jackabee.cribbageclubserver.websocket.LiveWebSocketSessions
import org.slf4j.LoggerFactory
import org.springframework.context.ApplicationEventPublisher
import org.springframework.dao.DataAccessException
import org.springframework.security.crypto.password.PasswordEncoder
import org.springframework.stereotype.Service
import org.springframework.transaction.PlatformTransactionManager
import org.springframework.transaction.UnexpectedRollbackException
import org.springframework.transaction.support.TransactionTemplate
import java.time.Instant
import java.util.UUID

/** Shown wherever a deleted account's name used to be. */
const val DELETED_PLAYER_NAME = "Deleted Player"

/**
 * Deletes an account at its owner's request.
 *
 * Everything that belongs only to them is removed. The `users` row and games
 * against other people stay, stripped of names, because opponents' history,
 * replays and head-to-head records point at them.
 */
@Service
@Suppress("LongParameterList") // An account touches most of the app.
class AccountDeletionService(
    private val userRepository: UserRepository,
    private val gameRepository: GameRepository,
    private val accountData: AccountDataRepository,
    private val lobbyService: LobbyService,
    private val forfeitService: ForfeitService,
    private val userNotificationService: UserNotificationService,
    private val passwordEncoder: PasswordEncoder,
    private val objectMapper: ObjectMapper,
    private val userAuthStateCache: UserAuthStateCache,
    private val liveSessions: LiveWebSocketSessions,
    private val eventPublisher: ApplicationEventPublisher,
    transactionManager: PlatformTransactionManager
) {
    private val logger = LoggerFactory.getLogger(AccountDeletionService::class.java)
    private val transactions = TransactionTemplate(transactionManager)

    /**
     * All or nothing, and a no-op for an account that is already deleted.
     * Full accounts must give their [password]; guests have none.
     */
    fun deleteAccount(userId: String, password: String?) {
        repeat(MAX_ATTEMPTS) {
            if (tryDelete(userId, password)) return
        }
        error("Your account is busy right now. Nothing was deleted, please try again.")
    }

    /** False when it rolled back, usually because an opponent's move changed the same rows first. */
    private fun tryDelete(userId: String, password: String?): Boolean {
        try {
            transactions.executeWithoutResult {
                accountData.forgetLoadedEntities()
                val user = requireNotNull(userRepository.findByIdForUpdate(userId)) { "User not found" }
                if (user.deletedAt == null) {
                    requireOwner(user, password)
                    delete(user)
                }
            }
            return true
        } catch (e: DataAccessException) {
            // Not only lock conflicts: a forfeit swallows achievement failures, and
            // Postgres then rejects whatever the transaction does next.
            logger.warn("Deletion of account {} rolled back", userId, e)
        } catch (e: UnexpectedRollbackException) {
            logger.warn("Deletion of account {} rolled back", userId, e)
        }
        return false
    }

    private fun requireOwner(user: UserEntity, password: String?) {
        require(!user.isBot) { "This account cannot be deleted" }
        if (user.isGuest) return
        require(password != null && passwordEncoder.matches(password, user.passwordHash)) { "Incorrect password" }
    }

    private fun delete(user: UserEntity) {
        val userId = user.id!!
        // Lobbies first: once they're gone no new game can start from one, so the
        // games read next are all there will be.
        lobbyService.removeDeletedAccount(userId)
        closeGames(userId)
        // After the games, since resigning one can still unlock something.
        userNotificationService.removeDeletedAccount(userId)
        accountData.deleteAccountRows(userId)

        user.username = "deleted_" + UUID.randomUUID().toString().replace("-", "").take(USERNAME_SUFFIX_LENGTH)
        user.displayName = DELETED_PLAYER_NAME
        user.passwordHash = null
        user.avatarIndex = null
        user.email = null
        user.emailVerifiedAt = null
        user.deletedAt = Instant.now()
        user.tokenVersion++
        userAuthStateCache.invalidate(userId)
        runAfterCommit { liveSessions.closeAll(userId) }
        // Surface conflicts inside the transaction, where they roll back cleanly.
        userRepository.flush()
        logger.info("Deleted account {}", userId)
    }

    private fun closeGames(userId: String) {
        val (solo, shared) = gameRepository.findAllByPlayer(userId)
            .partition { it.isAIGame && it.aiPlayerId != userId }

        accountData.deleteSoloGames(solo.map { it.id })
        // Drops any engine still running the game.
        solo.forEach { eventPublisher.publishEvent(GameEndedEvent(it.id)) }

        // Rename before resigning, so the final state sent to opponents is clean too.
        shared.forEach { removeName(it, userId) }
        shared.filter { it.winnerId == null }
            .forEach { forfeitService.forfeitGame(it.id, userId, ForfeitReason.RESIGN) }
    }

    private fun removeName(game: GameEntity, userId: String) {
        if (game.player1Id == userId) game.player1Name = DELETED_PLAYER_NAME
        if (game.player2Id == userId) game.player2Name = DELETED_PLAYER_NAME
        // Edited as a tree so nothing else in an old game's JSON changes.
        val state = objectMapper.readTree(game.stateJson ?: return)
        state.path("players").filterIsInstance<ObjectNode>()
            .filter { it.path("id").asText() == userId }
            .forEach { it.put("name", DELETED_PLAYER_NAME) }
        game.stateJson = objectMapper.writeValueAsString(state)
    }

    companion object {
        private const val MAX_ATTEMPTS = 5
        private const val USERNAME_SUFFIX_LENGTH = 12
    }
}
