package com.jackabee.cribbageclubserver.service

import com.jackabee.cribbageclubserver.entity.NotificationEntity
import com.jackabee.cribbageclubserver.entity.UserEntity
import com.jackabee.cribbageclubserver.repository.NotificationRepository
import com.jackabee.cribbageclubserver.repository.UserRepository
import com.jackabee.cribbageclubserver.websocket.AchievementSummary
import com.jackabee.cribbageclubserver.websocket.AchievementUnlockedNotification
import com.jackabee.cribbageclubserver.websocket.ChallengeCancelledNotification
import com.jackabee.cribbageclubserver.websocket.ChallengeNotification
import com.jackabee.cribbageclubserver.websocket.FriendRequestNotification
import com.jackabee.cribbageclubserver.websocket.GameFoundNotification
import com.jackabee.cribbageclubserver.websocket.NotificationWebSocketService
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import org.mockito.kotlin.any
import org.mockito.kotlin.argumentCaptor
import org.mockito.kotlin.doThrow
import org.mockito.kotlin.eq
import org.mockito.kotlin.never
import org.mockito.kotlin.verify
import org.mockito.kotlin.whenever
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.messaging.MessagingException
import org.springframework.test.context.bean.override.mockito.MockitoBean
import org.springframework.transaction.support.TransactionTemplate
import java.time.Instant
import java.time.temporal.ChronoUnit
import java.util.UUID
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Real queries against H2, with only the outbound channels mocked. */
@SpringBootTest
class UserNotificationServiceTest {

    @Autowired
    private lateinit var service: UserNotificationService

    @Autowired
    private lateinit var notificationRepository: NotificationRepository

    @Autowired
    private lateinit var userRepository: UserRepository

    @Autowired
    private lateinit var transactions: TransactionTemplate

    @MockitoBean
    private lateinit var webSocketService: NotificationWebSocketService

    @MockitoBean
    private lateinit var pushNotificationService: PushNotificationService

    // Fresh accounts per test: the database is shared with the other test classes.
    private lateinit var me: String
    private lateinit var mia: String

    @BeforeEach
    fun createUsers() {
        me = createUser("me")
        mia = createUser("mia", "Mia")
    }

    private fun createUser(name: String, displayName: String? = null): String {
        val id = UUID.randomUUID().toString()
        userRepository.save(UserEntity(id = id, username = "$name-$id", displayName = displayName))
        return id
    }

    private fun request(friendshipId: String = "f1") = FriendRequestNotification(
        friendshipId = friendshipId, fromUserId = mia, fromUsername = "mia-$mia", fromDisplayName = "Mia"
    )

    private fun challenge(lobbyId: String) =
        ChallengeNotification(lobbyId = lobbyId, fromUserId = mia, fromUsername = "mia-$mia")

    private fun saveRow(createdAt: Instant, id: String = UUID.randomUUID().toString(), readAt: Instant? = null) =
        notificationRepository.save(
            NotificationEntity(
                id = id, userId = me, type = "FRIEND_REQUEST", payload = "{}", createdAt = createdAt, readAt = readAt
            )
        )

    private fun feed() = service.list(me, limit = 100).items

    @Test
    fun `a stored type saves a row and sends its id`() {
        val id = service.notify(me, request())

        assertNotNull(id)
        val item = feed().single()
        assertEquals(id, item.id)
        assertEquals("f1", item.refId)
        assertNull(item.readAt)
        val sent = argumentCaptor<FriendRequestNotification>()
        verify(webSocketService).send(eq(me), sent.capture())
        assertEquals(id, sent.firstValue.id)
        assertEquals(item.createdAt.toEpochMilli(), sent.firstValue.timestamp)
        assertEquals("Mia", sent.firstValue.fromDisplayName)
    }

    @Test
    fun `feed payloads have the live message's fields`() {
        service.notify(me, request())
        service.notify(
            me,
            AchievementUnlockedNotification(
                achievements = listOf(AchievementSummary("SKUNK", "Skunk", "Win by 31", "SILVER"))
            )
        )

        val (achievement, friendRequest) = feed()
        assertEquals(
            mapOf(
                "friendshipId" to "f1", "fromUserId" to mia, "fromUsername" to "mia-$mia", "fromDisplayName" to "Mia"
            ),
            friendRequest.payload
        )
        assertEquals(
            listOf(mapOf("key" to "SKUNK", "name" to "Skunk", "description" to "Win by 31", "tier" to "SILVER")),
            achievement.payload["achievements"]
        )
    }

    @Test
    fun `names are looked up on read and never stored`() {
        val id = service.notify(me, request())!!
        assertFalse("mia" in notificationRepository.findById(id).get().payload.lowercase())

        val user = userRepository.findById(mia).get()
        user.username = "deleted_$mia"
        user.displayName = "Deleted Player"
        userRepository.save(user)

        val payload = feed().single().payload
        assertEquals("deleted_$mia", payload["fromUsername"])
        assertEquals("Deleted Player", payload["fromDisplayName"])
    }

    @Test
    fun `transient types are sent but not stored`() {
        assertNull(service.notify(me, GameFoundNotification(gameId = "g1", opponentName = "Mia")))
        assertNull(service.notify(me, ChallengeCancelledNotification(lobbyId = "l1")))

        assertTrue(feed().isEmpty())
        verify(webSocketService).send(eq(me), any<GameFoundNotification>())
        verify(webSocketService).send(eq(me), any<ChallengeCancelledNotification>())
    }

    @Test
    fun `the push is forwarded, and only when there is one`() {
        service.notify(me, request())
        verify(pushNotificationService, never()).sendIfOffline(any(), any(), any(), any())

        service.notify(me, request(), PushSpec("Title", "Body", mapOf("type" to "FRIEND_REQUEST")))
        verify(pushNotificationService).sendIfOffline(me, "Title", "Body", mapOf("type" to "FRIEND_REQUEST"))
    }

    @Test
    fun `a dead socket channel does not stop the push`() {
        whenever(webSocketService.send(any(), any())).doThrow(MessagingException("down"))

        service.notify(me, request(), PushSpec("Title", "Body"))

        verify(pushNotificationService).sendIfOffline(me, "Title", "Body", emptyMap())
    }

    @Test
    fun `delivery waits for the caller's transaction and is dropped if it rolls back`() {
        transactions.executeWithoutResult {
            service.notify(me, request())
            verify(webSocketService, never()).send(any(), any())
        }
        verify(webSocketService).send(eq(me), any())

        transactions.executeWithoutResult {
            service.notify(me, request("f2"))
            it.setRollbackOnly()
        }
        assertEquals("f1", feed().single().refId)
    }

    @Test
    fun `keeps the newest 200`() {
        val start = Instant.now().minus(1, ChronoUnit.DAYS).truncatedTo(ChronoUnit.MICROS)
        val rows = (0 until 200).map { saveRow(start.plusSeconds(it.toLong())) }

        val newest = service.notify(me, request())!!

        assertEquals(200, notificationRepository.findAll().count { it.userId == me })
        assertFalse(notificationRepository.existsById(rows[0].id))
        assertTrue(notificationRepository.existsById(rows[1].id))
        assertTrue(notificationRepository.existsById(newest))
    }

    @Test
    fun `retractChallenge marks only that challenge read`() {
        service.notify(me, challenge("l1"))
        service.notify(me, challenge("l2"))
        service.notify(me, request("l1"))
        service.notify(mia, challenge("l1"))

        service.retractChallenge(me, "l1")

        val (read, unread) = feed().partition { it.readAt != null }
        assertEquals(listOf("CHALLENGE_RECEIVED" to "l1"), read.map { it.type to it.refId })
        assertEquals(2, unread.size)
        assertEquals(1, service.unreadCount(mia))
    }

    @Test
    fun `markRead refuses someone else's notification`() {
        val id = service.notify(me, request())!!

        assertThrows<IllegalArgumentException> { service.markRead(id, mia) }
        assertEquals(1, service.unreadCount(me))

        service.markRead(id, me)
        assertEquals(0, service.unreadCount(me))
    }

    @Test
    fun `pages do not lose rows created at the same instant`() {
        val at = Instant.now().truncatedTo(ChronoUnit.MICROS)
        val ids = (1..5).map { saveRow(at).id }

        val first = service.list(me, limit = 2)
        val cursor = first.items.last()
        val rest = service.list(me, cursor.createdAt, cursor.id, 10)

        assertTrue(first.hasMore)
        assertFalse(rest.hasMore)
        assertEquals(ids.sortedDescending(), (first.items + rest.items).map { it.id })
    }

    @Test
    fun `purge removes only notifications read before the cutoff`() {
        val now = Instant.now().truncatedTo(ChronoUnit.MICROS)
        val old = now.minus(100, ChronoUnit.DAYS)
        val readLongAgo = saveRow(old, readAt = old)
        val readRecently = saveRow(old, readAt = now)
        val neverRead = saveRow(old)

        service.purgeRead(now.minus(90, ChronoUnit.DAYS))

        assertFalse(notificationRepository.existsById(readLongAgo.id))
        assertTrue(notificationRepository.existsById(readRecently.id))
        assertTrue(notificationRepository.existsById(neverRead.id))
    }

    @Test
    fun `removing a deleted account clears its feed and settles its open requests`() {
        service.notify(mia, request())
        service.notify(me, request())
        service.notify(me, challenge("l1"))

        service.removeDeletedAccount(mia)

        assertTrue(service.list(mia, limit = 10).items.isEmpty())
        assertEquals(2, feed().size)
        assertEquals(0, service.unreadCount(me))
    }
}
