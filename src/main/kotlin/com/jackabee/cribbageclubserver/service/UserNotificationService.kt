package com.jackabee.cribbageclubserver.service

import com.fasterxml.jackson.databind.ObjectMapper
import com.fasterxml.jackson.module.kotlin.readValue
import com.jackabee.cribbageclubserver.entity.NotificationEntity
import com.jackabee.cribbageclubserver.entity.UserEntity
import com.jackabee.cribbageclubserver.repository.NotificationRepository
import com.jackabee.cribbageclubserver.repository.UserRepository
import com.jackabee.cribbageclubserver.websocket.AchievementUnlockedNotification
import com.jackabee.cribbageclubserver.websocket.CHALLENGE_RECEIVED
import com.jackabee.cribbageclubserver.websocket.ChallengeCancelledNotification
import com.jackabee.cribbageclubserver.websocket.ChallengeDeclinedNotification
import com.jackabee.cribbageclubserver.websocket.ChallengeNotification
import com.jackabee.cribbageclubserver.websocket.FRIEND_ACCEPTED
import com.jackabee.cribbageclubserver.websocket.FRIEND_REQUEST
import com.jackabee.cribbageclubserver.websocket.FriendAcceptedNotification
import com.jackabee.cribbageclubserver.websocket.FriendRequestNotification
import com.jackabee.cribbageclubserver.websocket.GameFoundNotification
import com.jackabee.cribbageclubserver.websocket.NotificationWebSocketService
import com.jackabee.cribbageclubserver.websocket.UserNotification
import org.slf4j.LoggerFactory
import org.springframework.data.domain.Limit
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.time.Instant
import java.time.temporal.ChronoUnit
import java.util.UUID

/** The push to send if the user has no live socket. */
data class PushSpec(val title: String, val body: String, val data: Map<String, String> = emptyMap())

/** A feed entry as clients see it. [payload] has the same fields as the live message. */
data class NotificationView(
    val id: String,
    val type: String,
    val payload: Map<String, Any?>,
    val refId: String?,
    val createdAt: Instant,
    val readAt: Instant?
)

data class NotificationPage(val items: List<NotificationView>, val hasMore: Boolean)

/**
 * The one way to tell a user something: keeps the stored feed, the live socket
 * and push in step.
 *
 * Friend requests, acceptances, received challenges and achievements are stored.
 * A found game, or a challenge declined or cancelled, only matters in the moment,
 * so those are sent live and never stored.
 */
@Service
// Sending, settling and reading the feed all live here so they stay in step.
@Suppress("TooManyFunctions", "LongParameterList")
class UserNotificationService(
    private val notificationRepository: NotificationRepository,
    private val userRepository: UserRepository,
    private val webSocketService: NotificationWebSocketService,
    private val pushNotificationService: PushNotificationService,
    private val objectMapper: ObjectMapper,
    private val accountGuard: ActiveAccountGuard
) {
    private val logger = LoggerFactory.getLogger(UserNotificationService::class.java)

    /**
     * Stores [notification] if its type is kept, in the caller's transaction if
     * there is one, then delivers it once that commits, so a client reacting to
     * the message always finds the rows behind it.
     *
     * @return the stored notification's id, or null if it isn't stored
     */
    fun notify(userId: String, notification: UserNotification, push: PushSpec? = null): String? {
        val row = store(userId, notification)
        val message = if (row == null) notification else notification.withRow(row.id, row.createdAt.toEpochMilli())
        runAfterCommit { deliver(userId, message, push) }
        return row?.id
    }

    private fun store(userId: String, notification: UserNotification): NotificationEntity? {
        val content = contentToStore(notification) ?: return null
        val entity = NotificationEntity(
            id = UUID.randomUUID().toString(),
            userId = userId,
            type = notification.type,
            payload = objectMapper.writeValueAsString(content.payload),
            refId = content.refId,
            actorId = content.actorId,
            // Postgres keeps microseconds, and this value is also the paging cursor.
            createdAt = Instant.now().truncatedTo(ChronoUnit.MICROS)
        )
        val row = accountGuard.whileActive(listOfNotNull(userId, content.actorId)) {
            notificationRepository.save(entity)
        }
        notificationRepository.trimToNewest(userId, MAX_PER_USER)
        return row
    }

    private class Content(
        val payload: Map<String, Any?>,
        val refId: String? = null,
        val actorId: String? = null
    )

    /** What to store, leaving out the actor's name. Null for types that aren't stored. */
    private fun contentToStore(notification: UserNotification): Content? = when (notification) {
        is FriendRequestNotification -> Content(
            mapOf("friendshipId" to notification.friendshipId), notification.friendshipId, notification.fromUserId
        )
        is FriendAcceptedNotification -> Content(
            mapOf("friendshipId" to notification.friendshipId), notification.friendshipId, notification.userId
        )
        is ChallengeNotification -> Content(
            mapOf("lobbyId" to notification.lobbyId), notification.lobbyId, notification.fromUserId
        )
        is AchievementUnlockedNotification -> Content(mapOf("achievements" to notification.achievements))
        is GameFoundNotification, is ChallengeDeclinedNotification, is ChallengeCancelledNotification -> null
    }

    @Suppress("TooGenericExceptionCaught") // What it reports has already happened, so failing to say so can't undo it.
    private fun deliver(userId: String, message: UserNotification, push: PushSpec?) {
        try {
            webSocketService.send(userId, message)
        } catch (e: Exception) {
            logger.warn("Failed to send {} to {}", message.type, userId, e)
        }
        if (push == null) return
        try {
            pushNotificationService.sendIfOffline(userId, push.title, push.body, push.data)
        } catch (e: Exception) {
            logger.warn("Failed to push {} to {}", message.type, userId, e)
        }
    }

    /** A challenge that was accepted, declined or cancelled no longer needs attention. */
    fun retractChallenge(userId: String, lobbyId: String) {
        notificationRepository.markRefRead(userId, lobbyId, CHALLENGE_RECEIVED, Instant.now())
    }

    /** A friend request that was accepted, declined or withdrawn no longer needs attention. */
    fun markFriendRequestHandled(userId: String, friendshipId: String) {
        notificationRepository.markRefRead(userId, friendshipId, FRIEND_REQUEST, Instant.now())
    }

    /** A page of the feed, newest first, starting after the row created at [before] with id [beforeId]. */
    fun list(userId: String, before: Instant? = null, beforeId: String? = null, limit: Int): NotificationPage {
        val size = limit.coerceIn(1, MAX_PAGE_SIZE)
        // One extra row tells us whether there is another page.
        val rows = if (before == null) {
            notificationRepository.findByUserIdOrderByCreatedAtDescIdDesc(userId, Limit.of(size + 1))
        } else {
            notificationRepository.findPageBefore(userId, before, beforeId.orEmpty(), Limit.of(size + 1))
        }
        return NotificationPage(toViews(rows.take(size)), hasMore = rows.size > size)
    }

    private fun toViews(rows: List<NotificationEntity>): List<NotificationView> {
        val actors = userRepository.findAllById(rows.mapNotNull { it.actorId }.toSet()).associateBy { it.id }
        return rows.map { row ->
            val payload: Map<String, Any?> = objectMapper.readValue(row.payload)
            NotificationView(
                id = row.id,
                type = row.type,
                payload = payload + actorFields(row, actors[row.actorId]),
                refId = row.refId,
                createdAt = row.createdAt,
                readAt = row.readAt
            )
        }
    }

    /** The actor under the field names the live message uses. */
    private fun actorFields(row: NotificationEntity, actor: UserEntity?): Map<String, Any?> {
        val username = actor?.username ?: "Unknown"
        return when {
            row.actorId == null -> emptyMap()
            row.type == FRIEND_ACCEPTED ->
                mapOf("userId" to row.actorId, "username" to username, "displayName" to actor?.displayName)
            else ->
                mapOf("fromUserId" to row.actorId, "fromUsername" to username, "fromDisplayName" to actor?.displayName)
        }
    }

    fun unreadCount(userId: String): Long = notificationRepository.countByUserIdAndReadAtIsNull(userId)

    @Transactional
    fun markRead(id: String, userId: String) {
        val row = notificationRepository.findById(id).orElse(null)
        // Same answer either way, so ids can't be probed.
        require(row != null && row.userId == userId) { "Notification not found" }
        if (row.readAt == null) {
            row.readAt = Instant.now()
            notificationRepository.save(row)
        }
    }

    fun markAllRead(userId: String) {
        notificationRepository.markAllRead(userId, Instant.now())
    }

    /** Deletes notifications read before [cutoff]. Returns how many. */
    fun purgeRead(cutoff: Instant): Int = notificationRepository.deleteReadBefore(cutoff)

    /**
     * Cleans up for an account being deleted: its own feed goes, and its open
     * requests and challenges stop counting as unread for whoever got them.
     * Everything else it caused stays, showing whatever name the `users` row has.
     */
    @Transactional
    fun removeDeletedAccount(userId: String) {
        notificationRepository.deleteAllForUser(userId)
        notificationRepository.markActorRead(userId, listOf(FRIEND_REQUEST, CHALLENGE_RECEIVED), Instant.now())
    }

    companion object {
        const val MAX_PER_USER = 200
        const val MAX_PAGE_SIZE = 100
    }
}
