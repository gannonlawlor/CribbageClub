package com.jackabee.cribbageclubserver.websocket

import org.slf4j.LoggerFactory
import org.springframework.messaging.simp.SimpMessagingTemplate
import org.springframework.stereotype.Service

const val FRIEND_REQUEST = "FRIEND_REQUEST"
const val FRIEND_ACCEPTED = "FRIEND_ACCEPTED"
const val CHALLENGE_RECEIVED = "CHALLENGE_RECEIVED"

/** A message for one user's notification queue. Send them through `UserNotificationService.notify`. */
sealed interface UserNotification {
    val type: String

    /** This message tied to its stored row, so clients can match the two up. Types that aren't stored ignore it. */
    fun withRow(id: String, timestamp: Long): UserNotification = this
}

// Notification DTOs
data class FriendRequestNotification(
    override val type: String = FRIEND_REQUEST,
    val friendshipId: String,
    val fromUserId: String,
    val fromUsername: String,
    val fromDisplayName: String?,
    val timestamp: Long = System.currentTimeMillis(),
    /** Id of the stored notification. */
    val id: String? = null
) : UserNotification {
    override fun withRow(id: String, timestamp: Long) = copy(id = id, timestamp = timestamp)
}

data class FriendAcceptedNotification(
    override val type: String = FRIEND_ACCEPTED,
    val friendshipId: String,
    val userId: String,
    val username: String,
    val displayName: String?,
    val timestamp: Long = System.currentTimeMillis(),
    /** Id of the stored notification. */
    val id: String? = null
) : UserNotification {
    override fun withRow(id: String, timestamp: Long) = copy(id = id, timestamp = timestamp)
}

data class ChallengeNotification(
    override val type: String = CHALLENGE_RECEIVED,
    val lobbyId: String,
    val fromUserId: String,
    val fromUsername: String,
    val timestamp: Long = System.currentTimeMillis(),
    /** Id of the stored notification. */
    val id: String? = null
) : UserNotification {
    override fun withRow(id: String, timestamp: Long) = copy(id = id, timestamp = timestamp)
}

data class ChallengeCancelledNotification(
    override val type: String = "CHALLENGE_CANCELLED",
    val lobbyId: String,
    val timestamp: Long = System.currentTimeMillis()
) : UserNotification

data class ChallengeDeclinedNotification(
    override val type: String = "CHALLENGE_DECLINED",
    val lobbyId: String,
    val byUserId: String,
    val byUsername: String,
    val timestamp: Long = System.currentTimeMillis()
) : UserNotification

data class GameFoundNotification(
    override val type: String = "GAME_FOUND",
    val gameId: String,
    val opponentName: String,
    /** Lobby the game started from, so a client can tell its own search from another lobby. */
    val lobbyId: String? = null,
    val timestamp: Long = System.currentTimeMillis()
) : UserNotification

data class AchievementSummary(
    val key: String,
    val name: String,
    val description: String,
    val tier: String
)

data class AchievementUnlockedNotification(
    override val type: String = "ACHIEVEMENT_UNLOCKED",
    val achievements: List<AchievementSummary>,
    val timestamp: Long = System.currentTimeMillis(),
    /** Id of the stored notification. */
    val id: String? = null
) : UserNotification {
    override fun withRow(id: String, timestamp: Long) = copy(id = id, timestamp = timestamp)
}

@Service
class NotificationWebSocketService(
    private val messagingTemplate: SimpMessagingTemplate
) {
    private val logger = LoggerFactory.getLogger(NotificationWebSocketService::class.java)

    fun send(toUserId: String, notification: UserNotification) {
        messagingTemplate.convertAndSendToUser(toUserId, "/queue/notifications", notification)
        logger.debug("Sent {} notification to {}", notification.type, toUserId)
    }
}
